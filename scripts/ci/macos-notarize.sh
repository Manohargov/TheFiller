#!/bin/bash
# Submits a signed build to the Apple notary service, waits for the verdict and
# staples the ticket, so Gatekeeper accepts the file offline.
#
#   ./scripts/ci/macos-notarize.sh releases/macos/The-Filler-2.0.1-macOS-arm64.dmg
#
# Required env: APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD (app-specific)
set -euo pipefail

: "${APPLE_ID:?APPLE_ID is required}"
: "${APPLE_TEAM_ID:?APPLE_TEAM_ID is required}"
: "${APPLE_APP_PASSWORD:?APPLE_APP_PASSWORD (app specific password) is required}"

target="${1:?usage: macos-notarize.sh <file-to-notarize>}"
if [ ! -f "$target" ]; then
  echo "::error::No such file to notarize: $target"
  exit 1
fi

echo "Submitting $target to the Apple notary service..."
xcrun notarytool submit "$target" \
  --apple-id "$APPLE_ID" \
  --team-id "$APPLE_TEAM_ID" \
  --password "$APPLE_APP_PASSWORD" \
  --wait

xcrun stapler staple "$target"
xcrun stapler validate "$target"
spctl --assess --type open --context context:primary-signature -vv "$target"

echo "Notarized, stapled and assessed: $target"
