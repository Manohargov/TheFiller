#!/bin/bash
# Imports the Developer ID certificate into a throwaway keychain so the release
# build can sign the app. Only runs when the Apple signing secrets exist;
# otherwise the build falls back to ad-hoc signing.
#
# Required env: APPLE_CERTIFICATE (base64 .p12), APPLE_CERTIFICATE_PASSWORD
set -euo pipefail

: "${APPLE_CERTIFICATE:?APPLE_CERTIFICATE (base64 encoded .p12) is required}"
: "${APPLE_CERTIFICATE_PASSWORD:?APPLE_CERTIFICATE_PASSWORD is required}"
: "${RUNNER_TEMP:?RUNNER_TEMP is required}"

keychain="$RUNNER_TEMP/the-filler-signing.keychain-db"
password="$(uuidgen)"
certificate="$RUNNER_TEMP/the-filler-certificate.p12"

printf '%s' "$APPLE_CERTIFICATE" | python3 -c \
  'import base64, sys; open(sys.argv[1], "wb").write(base64.b64decode(sys.stdin.read()))' \
  "$certificate"

security delete-keychain "$keychain" > /dev/null 2>&1 || true
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$certificate" -k "$keychain" -P "$APPLE_CERTIFICATE_PASSWORD" \
  -T /usr/bin/codesign -T /usr/bin/security
# Let codesign use the key without an interactive prompt.
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" > /dev/null
security list-keychain -d user -s "$keychain"
rm -f "$certificate"

echo "Signing keychain is ready."
