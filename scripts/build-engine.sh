#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$DIR/src/hypr-darkwindow"
OUT="$DIR/src/hypr-darkwindow/out/hypr-darkwindow.so"

die() { echo "ERROR: $*" >&2; exit 1; }

[ -d "$SRC" ] || die "engine source missing: $SRC"
command -v make >/dev/null || die "make required"
command -v g++ >/dev/null || die "g++ required"
command -v pkg-config >/dev/null || die "pkg-config required"
pkg-config --exists hyprland || die "hyprland headers (pkg-config hyprland) required"

HEADERS_VER="$(pkg-config --modversion hyprland 2>/dev/null || true)"
HYPR_TAG="$(hyprctl version 2>/dev/null | grep -oP 'Tag: v\K[0-9.]+' | head -1 || true)"
HYPR_VER="${HEADERS_VER:-$HYPR_TAG}"

# Compatibility hint (no automatic checkout): if hyprpm.toml declares versions, warn when not listed.
if [ -n "$HYPR_VER" ] && [ -f "$SRC/hyprpm.toml" ]; then
  if ! grep -Fq "# v${HYPR_VER}" "$SRC/hyprpm.toml"; then
    echo "WARN: Vendored Hypr-DarkWindow source does not declare Hyprland v${HYPR_VER} in hyprpm.toml; attempting build against installed headers (${HEADERS_VER:-unknown})." >&2
    echo "      No automatic git checkout is performed; if build fails, use a plugin/engine version matching Hyprland v${HYPR_VER}." >&2
  fi
fi

cd "$SRC"

# Local packaging compatibility only (no source fetch/checkout): some Hyprland 0.56.x header packages
# omit WindowPresentation.hpp while the vendored source still includes it.
if [ ! -e /usr/include/hyprland/src/desktop/view/window/WindowPresentation.hpp ] \
  && grep -q 'WindowPresentation.hpp' src/State.h 2>/dev/null; then
  sed -i.bak '/WindowPresentation\.hpp/d' src/State.h
  trap 'mv -f src/State.h.bak src/State.h 2>/dev/null || true' EXIT
fi

make clean >/dev/null 2>&1 || true
if ! make -j"$(nproc 2>/dev/null || echo 2)"; then
  cat >&2 <<EOF

ERROR: Hypr-DarkWindow engine build failed (Hyprland header/API mismatch likely).
Installed hyprland headers: ${HEADERS_VER:-unknown}
Running Hyprland: ${HYPR_TAG:-unknown}

The vendored engine source was built as-is (no automatic git checkout).
Ensure hyprland headers match your running Hyprland version, and use a vendored engine version compatible with Hyprland v${HYPR_VER:-unknown}.
EOF
  exit 1
fi

[ -f "$OUT" ] || die "build completed but output missing: $OUT"
echo "$OUT"
