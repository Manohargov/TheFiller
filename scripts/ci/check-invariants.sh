#!/bin/bash
# Static guards for The Filler's hard project invariants.
#
#   1. No personal data, secrets or binaries are tracked in Git.
#   2. The public profile template ships blank and never auto-submits.
#   3. Shipped code never submits a form, and never ticks a consent box.
#   4. The Windows dashboard stays bound to 127.0.0.1.
#
# Every problem is reported with a GitHub Actions ::error:: annotation and the
# script exits non-zero if anything failed.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
fail() { printf '::error::%s\n' "$*"; failures=$((failures + 1)); }
ok() { printf '  ok: %s\n' "$*"; }

# ---------------------------------------------------------------- 1. tracked files
while IFS= read -r file; do
  case "$file" in
    # Explicitly allowed: the blank template and the synthetic test profile.
    config/profile.example.json | tests/fixtures/profile.json) ;;
    local/* | dist/* | work/* | build/*) fail "tracked build or private directory: $file" ;;
    releases/macos/*.dmg | releases/windows/*.exe) fail "tracked installer: $file" ;;
    *.pdf | *.pem | *.p12 | *.key | *.dmg | *.exe | *.zip | *.app/* | *.spec)
      fail "tracked binary or secret: $file" ;;
    profile.json | profile.*.json | profile-before-import.json)
      fail "tracked profile: $file" ;;
    .env) fail "tracked environment file: $file" ;;
    .env.*) [ "$file" = ".env.example" ] || fail "tracked environment file: $file" ;;
  esac
done < <(git ls-files)
ok "no personal data, secrets or binaries tracked in Git"

# The ignore rules themselves must stay in place, otherwise a later commit can
# quietly start tracking a CV or an installer.
for pattern in 'local/' 'profile.json' '*.pdf' '*.pem' '*.p12' '*.dmg' '*.exe' '.env'; do
  grep -qF "$pattern" .gitignore || fail ".gitignore no longer blocks '$pattern'"
done
ok ".gitignore still blocks profiles, resumes, keys and installers"

# ------------------------------------------------------- 2. blank public template
python3 - config/profile.example.json <<'PY' || failures=$((failures + 1))
import json
import sys

path = sys.argv[1]
errors = []
with open(path, encoding="utf-8") as handle:
    template = json.load(handle)

for key, value in (template.get("personal") or {}).items():
    if value not in ("", [], None):
        errors.append("config/profile.example.json personal.%s must stay blank, found %r" % (key, value))

if template.get("apply_on_fill") is not False:
    errors.append("config/profile.example.json apply_on_fill must be false: The Filler never submits")

if template.get("resume_path"):
    errors.append("config/profile.example.json resume_path must stay blank: public builds never ship a CV")

if template.get("cover_letter_path"):
    errors.append("config/profile.example.json cover_letter_path must stay blank: public builds never ship a cover letter")

if errors:
    for error in errors:
        print("::error::" + error)
    sys.exit(1)
print("  ok: public profile template is blank and never auto-submits")
PY

# ------------------------------------------------------- 3. never submit, never consent
if grep -rnE 'requestSubmit|\.submit\(|SubmitEvent' native/fill.js app \
  --include='*.js' --include='*.py' --include='*.html'; then
  fail "shipped code contains a form-submission call - The Filler must never submit"
else
  ok "no form-submission API anywhere in shipped code"
fi

grep -qF "'checkbox'" native/fill.js \
  || fail "native/fill.js must keep skipping checkbox inputs so consent boxes stay unticked"
grep -qF "target.type !== 'button'" native/fill.js \
  || fail "native/fill.js must keep the guard that refuses to click a button which could submit the form"
grep -qF 'window.submitted' tests/native-fill.cjs \
  || fail "tests/native-fill.cjs must keep asserting that nothing was submitted"
grep -qF 'isChecked(),false' tests/native-fill.cjs \
  || fail "tests/native-fill.cjs must keep asserting that consent boxes stay unticked"
ok "no-submit and consent guards are present in code and tests"

# ------------------------------------------------------- 4. dashboard binds locally
grep -qF 'host="127.0.0.1"' app/main.py \
  || fail 'app/main.py must keep binding the dashboard to 127.0.0.1'
if grep -rnI '0\.0\.0\.0' app --include='*.py' --include='*.js' --include='*.html'; then
  fail "the dashboard must never bind to 0.0.0.0"
else
  ok "dashboard binds to 127.0.0.1 only"
fi

# ---------------------------------------------------------------------------
if [ "$failures" -gt 0 ]; then
  echo "$failures invariant check(s) failed." >&2
  exit 1
fi
echo "All repository invariants hold."
