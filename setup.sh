#!/usr/bin/env bash
set -euo pipefail

# Window Inverter setup
# Usage:
#   ./setup.sh            # install/sync to ~/.config/omarchy/plugins/dev.window-inverter and enable
#   ./setup.sh uninstall  # restore windows, remove plugin, remove binding/autostart

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ID="dev.window-inverter"
DEST="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/$ID"

die(){ echo "ERROR: $*" >&2; exit 1; }
note(){ echo "==> $*"; }

case "${1:-install}" in
  install|"")
    [ "$(id -u)" -ne 0 ] || die "Run as regular user."
    [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || die "Run inside a Hyprland session (Omarchy)."
    for b in hyprctl jq omarchy omarchy-shell pkg-config make g++; do command -v "$b" >/dev/null || die "Missing dependency: $b"; done
    pkg-config --exists hyprland || die "Missing Hyprland headers (package: hyprland)."

    note "Syncing plugin source to $DEST"
    mkdir -p "$DEST"
    # copy repo contents to plugin dir (preserve user-created files; exclude git/build junk)
    rsync -a \
      --exclude '.git/' \
      --exclude 'out/' \
      --exclude '**/out/' \
      --exclude 'engine.json' \
      "$SRC/" "$DEST/"
    chmod +x "$DEST/setup.sh" "$DEST/scripts/"*.sh

    note "Running installer (build engine, register binding, enable plugin)"
    bash "$DEST/scripts/install.sh"
    ;;
  uninstall|remove)
    if [ -x "$DEST/scripts/uninstall.sh" ]; then
      bash "$DEST/scripts/uninstall.sh"
    else
      die "Plugin not installed at $DEST"
    fi
    ;;
  *)
    echo "Usage: $0 [install|uninstall]" >&2
    exit 1
    ;;
esac
