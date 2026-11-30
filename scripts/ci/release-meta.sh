#!/bin/bash
# Resolves the metadata the Release workflow needs: the version from
# package.json, the tag to publish, and whether a release should be created.
#
# A tag push publishes only when the tag matches package.json (v1.2.0 <- 1.2.0),
# which stops a mistagged build from shipping installers under the wrong name.
# A manual run publishes only when explicitly asked.
#
# Reads: GITHUB_REF_TYPE, GITHUB_REF_NAME, INPUT_PUBLISH, INPUT_TAG, GITHUB_OUTPUT
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

version="$(sed -n 's/^[[:space:]]*"version": *"\([^"]*\)".*/\1/p' package.json | head -n 1)"
if [ -z "$version" ]; then
  echo "::error::package.json has no readable version field"
  exit 1
fi

tag="v${version}"
publish=false

if [ "${GITHUB_REF_TYPE:-}" = "tag" ]; then
  tag="${GITHUB_REF_NAME}"
  publish=true
  if [ "$tag" != "v${version}" ]; then
    echo "::error::Tag '$tag' does not match package.json version $version. Bump package.json, package-lock.json, scripts/windows-installer.iss and README.md, then re-tag."
    exit 1
  fi
elif [ "${INPUT_PUBLISH:-false}" = "true" ]; then
  tag="${INPUT_TAG:-v${version}}"
  publish=true
fi

if [ "$publish" = "true" ]; then
  ./scripts/ci/check-version.sh "$tag"
fi

echo "version=$version"
echo "tag=$tag"
echo "publish=$publish"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "version=$version"
    echo "tag=$tag"
    echo "publish=$publish"
  } >> "$GITHUB_OUTPUT"
fi
