#!/usr/bin/env bash
# Draws the App Store product page header.
# Usage: header.sh <out_png>
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:?output path}"

if ! command -v rsvg-convert >/dev/null; then
  echo "rsvg-convert not found; install it with: brew install librsvg" >&2
  exit 1
fi

mkdir -p "$(dirname "$out")"
rsvg-convert --width 3840 --height 1646 "$root/design/store/header.svg" --output "$out"
if [[ "$(sips -g hasAlpha "$out" | awk '/hasAlpha/ { print $2 }')" != "no" ]]; then
  echo "$out has an alpha channel; give header.svg an opaque background" >&2
  exit 1
fi
echo "$out"
