#!/usr/bin/env bash
set -euo pipefail
CFG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config.json"
TAG="omarchy_invert"
if [ -f "$CFG" ]; then TAG="$(jq -r '.tag // "omarchy_invert"' "$CFG" 2>/dev/null || echo omarchy_invert)"; fi
n=0
while IFS= read -r a; do
  [ -n "$a" ] || continue
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"-$TAG\", window = \"address:$a\" })" >/dev/null 2>&1 || true
  n=$((n+1))
done < <(hyprctl -j clients 2>/dev/null | jq -r --arg t "$TAG" '.[]|select((.tags//[])|index($t))|.address')
echo "restored:$n"
