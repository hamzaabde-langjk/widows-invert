#!/usr/bin/env bash
set -euo pipefail
ID="dev.window-inverter"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFGHOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DEST="$CFGHOME/omarchy/plugins/$ID"
HYPR="$CFGHOME/hypr"
STATE="$CFGHOME/omarchy/hypr/window-inverter-state.lua"
SHORTCUT="${WI_SHORTCUT:-SUPER + N}"
PANEL_SHORTCUT="${WI_PANEL_SHORTCUT:-SUPER + ALT + N}"
MB="-- >>> dev.window-inverter >>>"
ME="-- <<< dev.window-inverter <<<"
die() { echo "ERROR: $*" >&2; exit 1; }
note() { echo "==> $*"; }

[ "$(id -u)" -eq 0 ] && die "Run as regular user (not root)."
[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || die "Run inside a Hyprland session."
for b in hyprctl jq omarchy omarchy-shell pkg-config make g++; do command -v "$b" >/dev/null || die "Missing dependency: $b"; done
pkg-config --exists hyprland || die "Missing hyprland headers (package: hyprland, provides pkg-config 'hyprland')."

note "Detecting environment"
bash "$SRC/scripts/detect.sh"

# install/copy to canonical location (idempotent)
if [ "$SRC" != "$DEST" ]; then
  mkdir -p "$DEST"
  cp -a "$SRC/." "$DEST/"
fi
cd "$DEST"
chmod +x scripts/*.sh

note "Building Hypr-DarkWindow engine for this Hyprland version"
ENGINE_SO="$(bash scripts/build-engine.sh | tail -1)"
[ -f "$ENGINE_SO" ] || die "Engine build did not produce: $ENGINE_SO"

note "Validating plugin manifest"
omarchy plugin validate "$DEST" >/dev/null || die "omarchy plugin validate failed."

# shortcut conflict check (ignore our own lua entries by description/arg)
parse_bind() {
  P_KEY="$(echo "$1" | awk -F'+' '{gsub(/[[:space:]]/,"",$NF); print $NF}')"
  P_MODS="$(echo "$1" | awk -F'+' '{for(i=1;i<NF;i++){gsub(/[[:space:]]/,"",$i); printf "%s ",$i}}')"
  P_MASK=0
  for t in $P_MODS; do
    case "$t" in SUPER|MOD4) P_MASK=$((P_MASK|64));; SHIFT) P_MASK=$((P_MASK|1));; CTRL|CONTROL) P_MASK=$((P_MASK|4));; ALT|MOD1) P_MASK=$((P_MASK|8));; esac
  done
}
conflict() {
  hyprctl binds -j | jq --argjson m "$1" --arg k "$2" --arg id "$ID" \
    '[.[] | select(.modmask==$m and ((.key|ascii_downcase)==($k|ascii_downcase)) and (((.arg//"")|test($id))|not) and (((.dispatcher//"")|test("window-inverter"))|not) and (((.description//"")|test("Window Inverter"))|not))] | length'
}
parse_bind "$SHORTCUT"
if [ "$(conflict "$P_MASK" "$P_KEY")" != "0" ]; then
  echo "Conflicting binding for $SHORTCUT:" >&2
  hyprctl binds -j | jq --argjson m "$P_MASK" --arg k "$P_KEY" '.[] | select(.modmask==$m and ((.key|ascii_downcase)==($k|ascii_downcase)))' >&2
  die "Shortcut conflict. Re-run with WI_SHORTCUT='SUPER + CTRL + I' (example)."
fi

# write generated hyprland lua (binding + shader rule; engine loaded via hyprctl plugin load)
mkdir -p "$DEST/hyprland"
LUA="$DEST/hyprland/window-inverter.lua"
{
  echo "-- dev.window-inverter (generated)"
  echo "o.bind(\"$SHORTCUT\", \"Window Inverter: toggle focused window\", \"bash $DEST/scripts/toggle.sh\")"
  parse_bind "$PANEL_SHORTCUT"
  if [ "$(conflict "$P_MASK" "$P_KEY")" = "0" ]; then
    echo "o.bind(\"$PANEL_SHORTCUT\", \"Window Inverter: open panel\", \"omarchy-shell shell summon dev.window-inverter '{}'\")"
  else
    echo "-- panel shortcut $PANEL_SHORTCUT skipped (conflict)"
  fi
  cat <<LUAEOF
-- shader + per-window rule (engine provides hl.plugin.darkwindow when loaded)
if hl.plugin.darkwindow ~= nil then
  hl.plugin.darkwindow.load_shader("wi-invert", {
    source = [[
void windowShader(inout vec4 color) {
    color.rgb = vec3(color.a) - color.rgb;
}
]],
  })
  hl.window_rule({
    name = "dev-window-inverter",
    match = { tag = "omarchy_invert" },
    ["darkwindow:shade"] = "wi-invert",
  })
end
LUAEOF
} > "$LUA"

# ensure state file exists (not used yet, reserved for future)
mkdir -p "$(dirname "$STATE")"
[ -f "$STATE" ] || printf '%s\n' '-- window-inverter state' > "$STATE"

# autostart engine load on Hyprland start (idempotent, marked block)
AUTO="$HYPR/autostart.conf"
[ -f "$AUTO" ] || touch "$AUTO"
AM=" # >>> dev.window-inverter >>>"
AE=" # <<< dev.window-inverter <<<"
if ! grep -qF "dev.window-inverter engine autoload" "$AUTO"; then
  cp -a "$AUTO" "$AUTO.bak.window-inverter.$(date +%s)"
  printf '\n# >>> dev.window-inverter >>>\n# dev.window-inverter engine autoload\nexec-once = hyprctl plugin load "%s"\n# <<< dev.window-inverter <<<\n' "$ENGINE_SO" >> "$AUTO"
else
  # update path if changed
  python3 - "$AUTO" "$ENGINE_SO" <<'PY2'
import sys,re,pathlib
p=pathlib.Path(sys.argv[1]); so=sys.argv[2]; s=p.read_text()
s2=re.sub(r'(?ms)^# >>> dev.window-inverter >>>\n.*?^# <<< dev.window-inverter <<<\n?',
          f'# >>> dev.window-inverter >>>\n# dev.window-inverter engine autoload\nexec-once = hyprctl plugin load "{so}"\n# <<< dev.window-inverter <<<\n', s)
if s2!=s: p.write_text(s2)
PY2
fi

# inject into user bindings.lua (backed up once)
BIND="$HYPR/bindings.lua"
[ -f "$BIND" ] || touch "$BIND"
if ! grep -qF -- "$MB" "$BIND"; then
  cp -a "$BIND" "$BIND.bak.window-inverter.$(date +%s)"
  printf '\n%s\ndofile("%s")\n%s\n' "$MB" "$LUA" "$ME" >> "$BIND"
fi

note "Loading engine plugin into Hyprland"
# unload previous instance of this exact path (ignore errors), then load
hyprctl plugin unload "$ENGINE_SO" >/dev/null 2>&1 || true
hyprctl plugin load "$ENGINE_SO" >/dev/null

note "Reloading Hyprland config (hyprctl reload)"
hyprctl reload >/dev/null

note "Registering/enabling plugin with Omarchy shell"
# shell may be restarting; best-effort with short waits
for i in 1 2 3 4 5; do
  if omarchy-shell -q shell ping >/dev/null 2>&1; then break; fi
  sleep 1
done
omarchy-shell -q shell rescanPlugins >/dev/null 2>&1 || true
if ! omarchy plugin enable "$ID" >/dev/null 2>&1; then
  echo "WARN: could not enable via omarchy plugin enable (shell may be restarting)."
  echo "      Plugin files are installed; run: omarchy plugin enable $ID"
fi

# persist engine path for uninstall/upgrade
jq -n --arg p "$ENGINE_SO" '{engine:$p}' > "$DEST/engine.json"

# refresh capability record
bash "$DEST/scripts/detect.sh" >/dev/null || true

echo
echo "Installed $ID"
echo "  Toggle focused window: $SHORTCUT"
echo "  Panel: $PANEL_SHORTCUT"
echo "  Engine: $ENGINE_SO"
echo "  Backend: $(jq -r .backend "$DEST/capabilities.json" 2>/dev/null || echo unknown)"
echo
echo "Try: focus a window and press $SHORTCUT (or: omarchy-shell window-inverter toggle)"
echo "Uninstall: bash \"$DEST/scripts/uninstall.sh\""
