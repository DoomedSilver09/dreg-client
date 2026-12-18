#!/usr/bin/env bash
# Publish a new release:   scripts/release.sh 1.2.0
#
# Bumps the version in pubspec.yaml (and the build number), dates the
# "Unreleased" section in CHANGELOG.md, commits, tags v1.2.0 and pushes.
# GitHub Actions then builds Windows, Android, .deb and .rpm and attaches
# them to the GitHub Release. Works in Linux shells and Git Bash on Windows.
set -euo pipefail
cd "$(dirname "$0")/.."

NEW=${1:-}
if [[ ! $NEW =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: scripts/release.sh <version>   e.g. scripts/release.sh 1.2.0" >&2
  exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
  echo "You have uncommitted changes. Commit or stash them first." >&2
  exit 1
fi
if git rev-parse -q --verify "refs/tags/v$NEW" >/dev/null; then
  echo "Tag v$NEW already exists." >&2
  exit 1
fi

CUR=$(sed -nE 's/^version: *//p' pubspec.yaml)
BUILD=$(( ${CUR#*+} + 1 ))
sed -i.bak -E "s/^version: .*/version: $NEW+$BUILD/" pubspec.yaml && rm pubspec.yaml.bak
sed -i.bak -E "s/^## Unreleased$/## Unreleased\n\n## $NEW ($(date +%F))/" CHANGELOG.md && rm CHANGELOG.md.bak

git commit -am "Release v$NEW"
git tag -a "v$NEW" -m "v$NEW"
git push origin HEAD "v$NEW"

echo
echo "Released v$NEW (build $BUILD). Follow the build under the repo's Actions tab;"
echo "the files appear on the Releases page in about 15 minutes."
