#!/bin/bash
# Installs a pinned XcodeGen release on a macOS runner and checks its SHA-256
# before unpacking it. Usage: install-xcodegen.sh <install-dir>
set -euo pipefail

version="2.49.0"
sha256="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53"
dest="${1:?Usage: install-xcodegen.sh <install-dir>}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
curl --fail --silent --show-error --location \
  --output "$work/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/${version}/xcodegen.zip"
echo "${sha256}  $work/xcodegen.zip" | shasum -a 256 --check
mkdir -p "$dest"
unzip -q "$work/xcodegen.zip" -d "$dest"
"$dest/xcodegen/bin/xcodegen" --version
