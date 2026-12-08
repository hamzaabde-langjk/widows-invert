#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$DIR/src/hypr-darkwindow"
OUT="$DIR/src/hypr-darkwindow/out/hypr-darkwindow.so"
if [ ! -d "$SRC" ]; then echo "engine source missing: $SRC" >&2; exit 1; fi
command -v make >/dev/null || { echo "make required" >&2; exit 1; }
command -v g++ >/dev/null || { echo "g++ required" >&2; exit 1; }
pkg-config --exists hyprland || { echo "hyprland headers (pkg-config hyprland) required" >&2; exit 1; }
cd "$SRC"
# pin to matching commit for this Hyprland version when on a tagged release
HYPR_VER="$(hyprctl version 2>/dev/null | grep -oP 'Tag: v\K[0-9.]+' | head -1 || true)"
if [ -n "$HYPR_VER" ] && git rev-parse --git-dir >/dev/null 2>&1; then
  PIN="$(git log --all --grep "v$HYPR_VER" --format='%H' -1 2>/dev/null || true)"
  # prefer hyprpm.toml mapping
  PIN2="$(grep -oP "\\[\"[^\"]+\", \"\\K[^\"]+(?=\"\\], # v${HYPR_VER//./\\.}$)" hyprpm.toml 2>/dev/null | tail -1 || true)"
  [ -n "$PIN2" ] && PIN="$PIN2"
  if [ -n "$PIN" ]; then git checkout "$PIN" -q 2>/dev/null || true; fi
fi
# small compat: remove WindowPresentation include if headers don't have it (0.56.x packaging quirk)
if [ ! -e /usr/include/hyprland/src/desktop/view/window/WindowPresentation.hpp ]; then
  sed -i '/WindowPresentation/d' src/State.h 2>/dev/null || true
fi
make clean >/dev/null 2>&1 || true
make -j"$(nproc 2>/dev/null || echo 2)"
echo "$OUT"
