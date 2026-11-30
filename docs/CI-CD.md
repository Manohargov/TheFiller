# CI / CD

The Filler ships two desktop installers built entirely on GitHub Actions. There
is no hosted backend, so the pipeline only **builds, checks and attaches
artifacts** — it never deploys anything to users.

## Workflows

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | every pull request, every push to `main` | Lint + repository invariants + the full test matrix |
| `tests.yml` | called by the other two | Reusable test matrix (Chromium, WebKit, Python, Swift) |
| `release.yml` | push of a `v*` tag, or manual dispatch | Rebuild both installers and attach them to a **draft** release |
| `dependabot.yml` | weekly | Keeps Actions and npm dependencies current |

```text
Pull request / push to main ──▶ CI
    ├── Lint            actionlint · shellcheck · bash -n · node --check
    ├── Invariants      scripts/ci/check-invariants.sh
    └── Tests           scripts/ci/check-version.sh  +  tests.yml
                          ├── Playwright · chromium
                          ├── Playwright · webkit
                          ├── Python byte-compile, imports
                          └── Swift profile import (macOS)

Push tag v1.1.0 ──▶ Release
    ├── meta            scripts/ci/release-meta.sh  (tag must equal v<package.json>)
    ├── Tests           tests.yml
    ├── macOS DMG       ad-hoc signed, or Developer ID + notarized when secrets exist
    ├── Windows setup   unsigned, or code-signed when secrets exist
    └── publish         draft GitHub release + SHA256SUMS.txt
```

## What CI refuses to merge

These are hard project invariants, enforced by `scripts/ci/check-invariants.sh`:

- **No personal data in Git** — no `local/`, profiles, resumes, keys, `.env` files
  or installer binaries may be tracked, and `.gitignore` must keep blocking them.
- **The public template stays blank** — `config/profile.example.json` must have an
  empty `personal` block, `apply_on_fill: false` and no `resume_path` /
  `cover_letter_path`.
- **Never submit** — no `requestSubmit` / `.submit()` / `SubmitEvent` anywhere in
  `native/` or `app/`, `native/fill.js` must keep skipping checkboxes and refusing
  to click buttons that could submit, and `tests/native-fill.cjs` must keep
  asserting `window.submitted === false` and `#terms` unticked.
- **Local only** — `app/main.py` must keep binding the dashboard to `127.0.0.1`.

`scripts/ci/check-version.sh` additionally fails when `package.json`,
`package-lock.json`, `scripts/windows-installer.iss`, the artifact names in the
README and the release tag disagree.

Run both checks locally before opening a PR:

```bash
./scripts/ci/check-invariants.sh
./scripts/ci/check-version.sh        # append a tag to check a release: … v1.2.0
```

## Cutting a release

1. Bump the version in **`package.json`**, then run
   `npm install --package-lock-only` to refresh the lock file.
2. Update `AppVersion=` and `OutputBaseFilename=` in
   `scripts/windows-installer.iss` and every `The-Filler-x.y.z-…` reference in
   `README.md`. `./scripts/ci/check-version.sh` lists anything you missed.
3. Open a pull request — CI must be green — and merge.
4. Tag and push: `git tag v1.2.0 && git push origin v1.2.0`.
5. The **Release** workflow rebuilds everything and creates a **draft** release
   with `The-Filler-1.2.0-macOS-arm64.dmg`, `The-Filler-1.2.0-Windows-Setup.exe`
   and `SHA256SUMS.txt`.
6. Download both artifacts, test them on their target OS
   (see [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md)), then publish the draft.

A manual run from **Actions → Release → Run workflow** rebuilds the installers
without publishing; tick *publish* to create or refresh the draft for an
existing tag.

## Signing (optional hooks)

Both hooks are skipped with a notice until their secrets are configured, so the
pipeline works out of the box with ad-hoc/unsigned builds.

### macOS — Developer ID + notarization

| Secret | Value |
| --- | --- |
| `APPLE_CERTIFICATE` | base64 of the Developer ID Application `.p12` (`base64 -i cert.p12`) |
| `APPLE_CERTIFICATE_PASSWORD` | password used when exporting the `.p12` |
| `APPLE_SIGNING_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Apple ID used for notarization |
| `APPLE_TEAM_ID` | developer team id |
| `APPLE_APP_PASSWORD` | app-specific password from appleid.apple.com |

With these set, `scripts/ci/macos-setup-signing.sh` imports the certificate into
a throwaway keychain, the app is signed with the hardened runtime and a secure
timestamp, and `scripts/ci/macos-notarize.sh` submits the DMG to the notary
service, staples the ticket and asserts it passes `spctl`.

### Windows — code signing

| Secret | Value |
| --- | --- |
| `WINDOWS_CERTIFICATE` | base64 of the code-signing `.pfx` |
| `WINDOWS_CERTIFICATE_PASSWORD` | password for the `.pfx` |

`scripts/ci/windows-sign.ps1` signs with `signtool` (SHA-256 + DigiCert
timestamp). `scripts/build-windows.ps1` signs the app executable *before* it is
packed into the installer, and the release workflow signs the setup `.exe`
afterwards.

## Design notes

- **Artifacts, not Git history** — installers are uploaded with
  `actions/upload-artifact` (30-day retention) and attached to a draft release;
  `releases/` stays git-ignored.
- **Draft by default** — a green build only proves the installers *exist*.
  Publishing is a deliberate human step after on-target testing.
- **Concurrency** — CI cancels superseded pull-request runs; release runs for
  the same ref queue instead of cancelling.
- **Least privilege** — every workflow defaults to `contents: read`; only the
  `publish` job is granted `contents: write`.
