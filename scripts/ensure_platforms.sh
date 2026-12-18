#!/usr/bin/env bash
# Creates missing platform folders (android/, windows/, linux/).
# Existing files (lib/, pubspec.yaml, test/, README.md) are never overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."
missing=()
for p in android windows linux; do [ -d "$p" ] || missing+=("$p"); done
if [ ${#missing[@]} -gt 0 ]; then
  platforms=$(IFS=,; echo "${missing[*]}")
  echo "Creating platform folders: $platforms"
  flutter create --org it.dreg --project-name dreg_client --platforms="$platforms" .
fi
