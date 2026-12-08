#!/usr/bin/env bash
set -euo pipefail
CFG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config.json"
TAG="omarchy_invert"
if [ -f "$CFG" ]; then TAG="$(jq -r '.tag // "omarchy_invert"' "$CFG" 2>/dev/null || echo omarchy_invert)"; fi
ADDR="${1:-}"
[ -n "$ADDR" ] || exit 0
hyprctl dispatch "hl.dsp.window.tag({ tag = \"-$TAG\", window = \"address:$ADDR\" })" >/dev/null 2>&1 || true
