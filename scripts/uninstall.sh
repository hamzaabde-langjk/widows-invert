#!/usr/bin/env bash
set -uo pipefail
ID="dev.window-inverter"
CFGHOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DEST="$CFGHOME/omarchy/plugins/$ID"
BIND="$CFGHOME/hypr/bindings.lua"
MB="-- >>> dev.window-inverter >>>"
ME="-- <<< dev.window-inverter <<<"
note(){ echo "==> $*"; }

# restore windows first (best effort)
omarchy-shell window-inverter restoreAll >/dev/null 2>&1 || true
sleep 0.2

# unload engine if we know its path
ENGINE=""
[ -f "$DEST/engine.json" ] && ENGINE="$(jq -r '.engine // ""' "$DEST/engine.json" 2>/dev/null || true)"
if [ -n "$ENGINE" ] && [ -f "$ENGINE" ]; then
  hyprctl plugin unload "$ENGINE" >/dev/null 2>&1 || true
fi

# remove binding block
if [ -f "$BIND" ] && grep -qF -- "$MB" "$BIND"; then
  cp -a "$BIND" "$BIND.bak.window-inverter-uninstall.$(date +%s)"
  awk -v s="$MB" -v e="$ME" '$0==s{skip=1;next} $0==e{skip=0;next} !skip{print}' "$BIND" > "$BIND.tmp" && mv "$BIND.tmp" "$BIND"
fi

# remove autostart block
AUTO="$CFGHOME/hypr/autostart.conf"
if [ -f "$AUTO" ] && grep -qF "# >>> dev.window-inverter >>>" "$AUTO"; then
  cp -a "$AUTO" "$AUTO.bak.window-inverter-uninstall.$(date +%s)"
  awk '$0=="# >>> dev.window-inverter >>>"{skip=1;next} $0=="# <<< dev.window-inverter <<<"{skip=0;next} !skip{print}' "$AUTO" > "$AUTO.tmp" && mv "$AUTO.tmp" "$AUTO"
fi

hyprctl reload >/dev/null 2>&1 || true
omarchy plugin disable "$ID" >/dev/null 2>&1 || true
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true

cd "$HOME" 2>/dev/null || true
rm -rf "$DEST"
echo "Uninstalled $ID (plugin files removed, binding removed, windows restored best-effort)."
