#!/bin/bash
# Fails when the version is out of sync between package.json, the lock file,
# the installer scripts, the README and (optionally) the release tag.
#
#   ./scripts/ci/check-version.sh            # check the working tree
#   ./scripts/ci/check-version.sh v1.2.0     # also require this tag
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
fail() { printf '::error::%s\n' "$*"; failures=$((failures + 1)); }

version="$(sed -n 's/^[[:space:]]*"version": *"\([^"]*\)".*/\1/p' package.json | head -n 1)"
if [ -z "$version" ]; then
  echo "::error::package.json has no readable version field"
  exit 1
fi

printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.-]+)?$' \
  || fail "package.json version '$version' is not MAJOR.MINOR.PATCH"

# package-lock.json must match, otherwise 'npm ci' refuses to install.
lock_version="$(sed -n 's/^  "version": *"\([^"]*\)".*/\1/p' package-lock.json | head -n 1)"
if [ "$lock_version" != "$version" ]; then
  fail "package-lock.json version '$lock_version' != package.json '$version' (run: npm install --package-lock-only)"
fi

# The Windows installer records its own version.
iss_version="$(sed -n 's/^AppVersion=//p' scripts/windows-installer.iss | head -n 1)"
if [ "$iss_version" != "$version" ]; then
  fail "scripts/windows-installer.iss AppVersion='$iss_version' != '$version'"
fi

# Both build scripts must read the version from package.json instead of
# hardcoding it, so an installer can never ship under the wrong name.
for script in native/build.sh scripts/build-macos-dmg.sh; do
  grep -q 'package.json' "$script" \
    || fail "$script must derive its version from package.json (found a hardcoded version)"
done

# Every artifact name mentioned in the docs must carry the current version.
while IFS= read -r name; do
  [ -n "$name" ] || continue
  found="$(printf '%s' "$name" | sed -E 's/^The-Filler-([0-9]+\.[0-9]+\.[0-9]+).*/\1/')"
  if [ "$found" != "$version" ]; then
    fail "stale artifact name '$name' - expected The-Filler-$version-..."
  fi
done < <(grep -rhoE 'The-Filler-[0-9]+\.[0-9]+\.[0-9]+' README.md scripts/ 2>/dev/null | sort -u)

# The README badge advertises the version too.
grep -qF "version-${version}-" README.md \
  || fail "README badge does not advertise version $version"

# A release tag must point at the version it claims to release.
if [ -n "${1:-}" ]; then
  tag="$1"
  case "$tag" in
    v*) ;;
    *) fail "release tag '$tag' must start with 'v'" ;;
  esac
  if [ "$tag" != "v${version}" ]; then
    fail "tag '$tag' does not match package.json version $version - bump package.json, package-lock.json, scripts/windows-installer.iss and README.md together"
  fi
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures version check(s) failed." >&2
  exit 1
fi
echo "Version $version is consistent across package.json, installers and README."
