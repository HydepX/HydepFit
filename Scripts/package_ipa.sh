#!/usr/bin/env bash
set -euo pipefail
app="${1:?Specify the iphoneos HYDEPFitness.app path}"
output="${2:?Specify the destination IPA}"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/Payload"
ditto "$app" "$work/Payload/HYDEPFitness.app"
(
  cd "$work"
  zip -q -r "$work/HYDEPFitness.ipa" Payload
)
python3 "$(dirname "$0")/validate_ipa.py" "$work/HYDEPFitness.ipa"
mv "$work/HYDEPFitness.ipa" "$output"
