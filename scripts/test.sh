#!/usr/bin/env bash
set -uo pipefail
ID="dev.window-inverter"
TAG="omarchy_invert"
IPC(){ omarchy-shell window-inverter "$@" 2>/dev/null; }
TOGGLE(){ bash "$HOME/.config/omarchy/plugins/dev.window-inverter/scripts/toggle.sh" --quiet 2>/dev/null; }
PASS=0; FAIL=0; SKIP=0
ok(){ echo "PASS  $1"; PASS=$((PASS+1)); }
bad(){ echo "FAIL  $1"; FAIL=$((FAIL+1)); }
skip(){ echo "SKIP  $1 ($2)"; SKIP=$((SKIP+1)); }
has_tag(){ hyprctl clients -j | jq -e --arg a "$1" --arg t "$TAG" '.[]|select(.address==$a)|(.tags//[])|index($t)' >/dev/null 2>&1; }
n_tagged(){ hyprctl clients -j | jq --arg t "$TAG" '[.[]|select((.tags//[])|index($t))]|length'; }

echo "== dev.window-inverter tests =="
echo "env: $(hyprctl version | head -1)"
echo "gpu: $(lspci | grep -i 'vga\|3d\|display' | head -1 | sed 's/.*: //')"

# 1 discovery/enabled
omarchy plugin list --json | jq -e --arg id "$ID" '.[]|select(.id==$id and .enabled==true)' >/dev/null && ok "plugin discovery+enabled" || bad "plugin discovery+enabled"

# 2 service loading / IPC
[ "$(IPC ping)" = "pong" ] && ok "service IPC ping" || bad "service IPC ping"

# 3 config/capabilities files exist
[ -f "$HOME/.config/omarchy/plugins/$ID/config.json" ] && ok "config file present" || bad "config file present"
[ -f "$HOME/.config/omarchy/plugins/$ID/capabilities.json" ] && ok "capabilities file present" || bad "capabilities file present"

# 4 focused-window detection
A="$(hyprctl activewindow -j | jq -r '.address // ""')"
IPC refresh >/dev/null; sleep 0.4
F="$(IPC focused)"
if [ -n "$A" ] && [ "$A" != "null" ] && [ "$F" = "$A" ]; then ok "focused window detection ($A)"; else bad "focused window detection (active=$A ipc=$F)"; fi

# 5 keyboard shortcut registration (Hyprland bind exists)
hyprctl binds -j | jq -e '.[]|select(.modmask==64 and ((.key|ascii_downcase)=="n") and ((.description//"")|test("Window Inverter")))' >/dev/null \
  && ok "SUPER+N binding registered (Hyprland)" || bad "SUPER+N binding registered (Hyprland)"

# 6 unsupported guard (no global inversion)
N0="$(n_tagged)"
IPC debugForceUnsupported true >/dev/null
R="$(IPC toggle)"
N1="$(n_tagged)"
if [ "$N1" = "$N0" ] && echo "$R" | grep -q unsupported; then ok "unsupported mode refuses (no global inversion)"; else bad "unsupported mode changed state ($R n0=$N0 n1=$N1)"; fi
IPC debugForceUnsupported false >/dev/null

# need a focused window for real toggle tests
if [ -z "$A" ] || [ "$A" = "null" ]; then
  skip "toggle/restore/multi-window" "no focused window"
  echo "RESULT PASS=$PASS FAIL=$FAIL SKIP=$SKIP"; exit $FAIL
fi

# 7 real toggle invert
IPC restoreAll >/dev/null; sleep 0.3
TOGGLE >/dev/null; sleep 0.5
has_tag "$A" && ok "toggle focused -> inverted (tag present)" || bad "toggle focused -> inverted (tag missing)"

# 8 real toggle restore
TOGGLE >/dev/null; sleep 0.5
has_tag "$A" && bad "toggle focused -> restored (tag still present)" || ok "toggle focused -> restored"

# 9 independent per-window state
mapfile -t WINS < <(hyprctl clients -j | jq -r '.[] | select(.mapped==true and .workspace.id != -1) | .address' | head -2)
if [ "${#WINS[@]}" -lt 2 ]; then
  skip "multi-window independence" "need >=2 mapped windows"
else
  A1="${WINS[0]}"; A2="${WINS[1]}"
  IPC restoreAll >/dev/null; sleep 0.2
  omarchy-shell window-inverter restoreOne "$A1" >/dev/null 2>&1
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"+$TAG\", window = \"address:$A1\" })" >/dev/null 2>&1; sleep 0.2
  has_tag "$A1" && ! has_tag "$A2" && ok "independent state: only A1 tagged" || bad "independent state setup"
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"+$TAG\", window = \"address:$A2\" })" >/dev/null 2>&1; sleep 0.2
  has_tag "$A1" && has_tag "$A2" && ok "independent state: both tagged" || bad "independent state both"
  hyprctl dispatch "hl.dsp.window.tag({ tag = \"-$TAG\", window = \"address:$A1\" })" >/dev/null 2>&1; sleep 0.2
  ! has_tag "$A1" && has_tag "$A2" && ok "independent state: A1 restored, A2 still tagged" || bad "independent restore"
  IPC restoreAll >/dev/null; sleep 0.2
  [ "$(n_tagged)" = "0" ] && ok "restoreAll clears all tags" || bad "restoreAll left tags"
fi

# 10 photometric proof (actual rendered pixels changed & invert-like)
if command -v grim >/dev/null && command -v magick >/dev/null; then
  IPC restoreAll >/dev/null; sleep 0.2
  G="$(hyprctl clients -j | jq -r --arg a "$A" '.[]|select(.address==$a)|"\(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"')"
  read -r WX WY WW WH <<< "$G"
  if [ "${WW:-0}" -ge 80 ] && [ "${WH:-0}" -ge 80 ]; then
    CX=$((WX+WW/2-32)); CY=$((WY+WH/2-32))
    T="$(mktemp -d)"
    grim -g "${CX},${CY} 64x64" "$T/before.png" 2>/dev/null
    TOGGLE >/dev/null; sleep 0.8
    grim -g "${CX},${CY} 64x64" "$T/after.png" 2>/dev/null
    TOGGLE >/dev/null; sleep 0.3
    if [ ! -s "$T/before.png" ] || [ ! -s "$T/after.png" ]; then
      skip "photometric proof" "grim capture failed"
    else
      MB="$(magick "$T/before.png" -format "%[fx:mean]" info:)"
      MA="$(magick "$T/after.png" -format "%[fx:mean]" info:)"
      DIFF="$(magick "$T/before.png" "$T/after.png" -compose difference -composite -format "%[fx:mean]" info:)"
      echo "    photometric: mean_before=$MB mean_after=$MA diff=$DIFF"
      awk -v d="$DIFF" 'BEGIN{exit(d>0.01)?0:1}' && ok "pixels changed on toggle (diff=$DIFF)" || bad "pixels did not change (diff=$DIFF) - engine may not be shading"
      awk -v b="$MB" -v a="$MA" 'BEGIN{d=a-(1-b); if(d<0)d=-d; exit(d<0.25)?0:1}' && ok "inversion-like mean shift (before=$MB after=$MA)" || bad "mean shift not inversion-like (before=$MB after=$MA)"
    fi
    rm -rf "$T"
  else
    skip "photometric proof" "active window too small"
  fi
else
  skip "photometric proof" "needs grim + imagemagick (magick)"
fi

# 11 no global inversion indicator
if command -v grim >/dev/null && command -v magick >/dev/null; then
  mapfile -t WINS < <(hyprctl clients -j | jq -r --arg a "$A" '.[] | select(.mapped==true and .workspace.id != -1 and .address!=$a) | .address' | head -1)
  B="${WINS[0]:-}"
  if [ -n "$B" ]; then
    G="$(hyprctl clients -j | jq -r --arg a "$B" '.[]|select(.address==$a)|"\(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"')"
    read -r WX WY WW WH <<< "$G"
    if [ "${WW:-0}" -ge 80 ] && [ "${WH:-0}" -ge 80 ]; then
      CX=$((WX+WW/2-16)); CY=$((WY+WH/2-16))
      T="$(mktemp -d)"
      grim -g "${CX},${CY} 32x32" "$T/b.png" 2>/dev/null
      TOGGLE >/dev/null; sleep 0.6
      grim -g "${CX},${CY} 32x32" "$T/a.png" 2>/dev/null
      TOGGLE >/dev/null; sleep 0.2
      if [ ! -s "$T/b.png" ] || [ ! -s "$T/a.png" ]; then
        skip "other-window isolation" "grim capture failed"
      else
        D="$(magick "$T/b.png" "$T/a.png" -compose difference -composite -format "%[fx:mean]" info:)"
        echo "    other-window diff while A inverted: $D"
        awk -v d="$D" 'BEGIN{exit(d<0.03)?0:1}' && ok "other window unaffected (diff=$D)" || bad "other window changed while A inverted (diff=$D)"
      fi
      rm -rf "$T"
    else skip "other-window isolation" "other window too small"; fi
  else skip "other-window isolation" "only one window"; fi
fi

echo "== RESULT PASS=$PASS FAIL=$FAIL SKIP=$SKIP =="
[ "$FAIL" -eq 0 ]
