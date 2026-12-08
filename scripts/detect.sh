#!/usr/bin/env bash
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v jq >/dev/null || { echo "jq required"; exit 1; }
. /etc/os-release 2>/dev/null || true
DISTRO="${PRETTY_NAME:-unknown}"; ARCH="$(uname -m)"
HYPR_VER="$(hyprctl version 2>/dev/null | head -1)"
PLUGINS="$(hyprctl plugin list 2>/dev/null)"
HAS_LUA=false; [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua" ] && HAS_LUA=true
HAS_DARK=false; echo "$PLUGINS" | grep -qi darkwindow && HAS_DARK=true
BACKEND=none; $HAS_DARK && $HAS_LUA && BACKEND=darkwindow-tag
jq -n --arg distro "$DISTRO" --arg arch "$ARCH" --arg hypr "$HYPR_VER" --arg backend "$BACKEND" \
  --argjson lua "$HAS_LUA" --argjson dark "$HAS_DARK" \
  '{distro:$distro,arch:$arch,hyprland_version:$hypr,backend:$backend,has_lua:$lua,has_darkwindow:$dark}' > "$DIR/capabilities.json"
echo "Hyprland: $HYPR_VER  Lua=$HAS_LUA  DarkWindow=$HAS_DARK  Backend=$BACKEND"
if [ "$BACKEND" = none ]; then
  echo "⚠ Engine missing. Install it, then re-run install.sh:"
  echo "   hyprpm add https://github.com/micha4w/Hypr-DarkWindow && hyprpm enable Hypr-DarkWindow && hyprpm reload"
fi
