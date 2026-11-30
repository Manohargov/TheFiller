# Release checklist

## Before tagging

- [ ] Bump `version` in `package.json`, then run `npm install --package-lock-only`.
- [ ] Update `AppVersion=` and `OutputBaseFilename=` in `scripts/windows-installer.iss`.
- [ ] Update the README badge and every `The-Filler-x.y.z-…` reference.
- [ ] `./scripts/ci/check-invariants.sh` and `./scripts/ci/check-version.sh` pass locally.
- [ ] Open a pull request and wait for **CI** (lint, invariants, Chromium + WebKit, Python, Swift) to be green.

## Building

- [ ] Tag and push: `git tag vX.Y.Z && git push origin vX.Y.Z`.
- [ ] The **Release** workflow builds `The-Filler-x.y.z-macOS-arm64.dmg` and `The-Filler-x.y.z-Windows-Setup.exe` and attaches both, plus `SHA256SUMS.txt`, to a **draft** release.
- [ ] Confirm the run used ad-hoc/unsigned builds, or that the Apple and Windows signing hooks reported a signed + notarized result.

## Validate on the target OS (required)

- [ ] Run all Chromium and WebKit regression tests with synthetic data.
- [ ] Verify the blank config and staged files contain no personal profile, CV, secrets, or local paths.
- [ ] macOS: build and verify the DMG; test drag-to-Applications and existing-profile preservation; confirm Gatekeeper accepts it.
- [ ] Windows: install the setup EXE, launch it, verify browser selection, preview, filling, and uninstall.
- [ ] Check browser permissions and review/no-submit behavior.
- [ ] Sign/notarize the macOS release and sign the Windows installer before public distribution.

## Publishing

- [ ] Compare the downloaded files against `SHA256SUMS.txt`.
- [ ] Publish the draft release — it stays a draft until you press publish.
- [ ] Never commit binary installers: `releases/` is git-ignored for a reason.
