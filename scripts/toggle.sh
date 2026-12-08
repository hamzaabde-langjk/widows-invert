#!/usr/bin/env bash
set -euo pipefail
CFG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config.json"
TAG="omarchy_invert"
NOTIFY=1
QUIET=0
for a in "$@"; do [ "$a" = "--quiet" ] && QUIET=1; done
if [ -f "$CFG" ]; then
  TAG="$(jq -r '.tag // "omarchy_invert"' "$CFG" 2>/dev/null || echo omarchy_invert)"
  NOTIFY="$(jq -r 'if .notify==false then 0 else 1 end' "$CFG" 2>/dev/null || echo 1)"
fi
[ "$QUIET" = 1 ] && NOTIFY=0
ADDR="$(hyprctl activewindow -j 2>/dev/null | jq -r '.address // ""')"
[ -n "$ADDR" ] && [ "$ADDR" != "null" ] || { [ "$NOTIFY" = 1 ] && notify-send -a "Window Inverter" -t 1200 "No focused window." || true; echo "no-window"; exit 0; }
HAS="$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$ADDR" --arg t "$TAG" '.[]|select(.address==$a)|(.tags//[])|index($t)!=null' | head -1)"
if [ "$HAS" = "true" ]; then
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"-$TAG\" })" >/dev/null 2>&1
  [ "$NOTIFY" = 1 ] && notify-send -a "Window Inverter" -t 1200 "Restored window." || true
  echo restored
else
  # refuse when engine missing (no global fallback). Try loading built engine once.
  if ! hyprctl plugin list 2>/dev/null | grep -qi darkwindow; then
    DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    ENGINE=""
    if [ -f "$DIR/engine.json" ]; then
      ENGINE="$(jq -r '.engine // ""' "$DIR/engine.json" 2>/dev/null || true)"
    fi
    [ -n "$ENGINE" ] && [ -f "$ENGINE" ] || ENGINE="$DIR/src/hypr-darkwindow/out/hypr-darkwindow.so"
    if [ -f "$ENGINE" ]; then
      hyprctl plugin load "$ENGINE" >/dev/null 2>&1 || true
    fi
  fi
  if ! hyprctl plugin list 2>/dev/null | grep -qi darkwindow; then
    [ "$NOTIFY" = 1 ] && notify-send -a "Window Inverter" -t 1600 "No per-window engine - install Hypr-DarkWindow (no global fallback)." || true
    echo unsupported
    exit 0
  fi
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"+$TAG\" })" >/dev/null 2>&1
  [ "$NOTIFY" = 1 ] && notify-send -a "Window Inverter" -t 1200 "Inverted window." || true
  echo inverted
fi
