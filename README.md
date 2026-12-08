# Window Inverter (`dev.window-inverter`)

Omarchy Quickshell plugin for **Linux Mint-style per-window color inversion** on Hyprland.

- `SUPER + N` — invert focused window
- `SUPER + N` again — restore that window
- Per-window only (never global screen inversion)
- Multiple windows can be inverted independently
- Alpha preserved

## What it is

Primary architecture is an **Omarchy Quickshell plugin** (`Service.qml` + `Panel.qml`) that manages state, IPC, config, and UI.

Actual per-window rendering is done by a small Hyprland compositor shader plugin (**Hypr-DarkWindow**, vendored in `src/hypr-darkwindow/`, built locally) because a Quickshell/QML overlay cannot change another app's rendered Wayland surface.

Shader:

```glsl
void windowShader(inout vec4 color) {
    color.rgb = vec3(color.a) - color.rgb; // alpha preserved
}
```

Windows are targeted by Hyprland tag `omarchy_invert` (per-window rule). No `screen_shader` / no desktop-wide invert.
## description 
https://github.com/user-attachments/assets/fc3a511d-4f50-4946-919d-44afeedb8aeb

## Requirements

- Omarchy Quattro (Quickshell shell) on Hyprland (Wayland)
- Hyprland Lua config (`~/.config/hypr/hyprland.lua`)
- Build deps: `hyprctl jq omarchy omarchy-shell pkg-config make g++` and Hyprland headers (`hyprland` package)
- Runtime tools used by tests/scripts: `grim`, `magick` (ImageMagick) optional but recommended

Tested on: Omarchy 4.5.0 / Hyprland 0.56.2 / Quickshell 0.3.2 / Qt 6.12 / Intel Iris Xe (Wayland). Code is capability-detected and should work on other GPUs supported by Hyprland (AMD/NVIDIA) when the engine builds against matching headers.

## Install (safe, user-level)

```bash
git clone https://github.com/hamzaabde-langjk/widows-invert.git ~/Downloads/widows-invert
cd ~/Downlaods/widows-invert
./setup.sh
```

`setup.sh`:
1. detects Hyprland/Quickshell environment
2. syncs plugin to `~/.config/omarchy/plugins/dev.window-inverter/`
3. builds the vendored Hypr-DarkWindow engine against your installed Hyprland headers
4. validates manifest (`omarchy plugin validate`)
5. checks `SUPER + N` for conflicts (never silently overwrites)
6. backs up `~/.config/hypr/bindings.lua` and appends a marked binding block
7. adds marked autostart engine-load block in `~/.config/hypr/autostart.conf` (backed up)
8. loads engine, reloads Hyprland config, enables plugin

Custom shortcut:


## Usage

- Press `SUPER + N` on a focused window to toggle inversion.
- `SUPER + ALT + N` opens the small control panel (if free).
- IPC:

```bash
omarchy-shell window-inverter toggle
omarchy-shell window-inverter restoreAll
omarchy-shell window-inverter status
omarchy-shell window-inverter panel
```

## Test

```bash
bash ~/.config/omarchy/plugins/dev.window-inverter/scripts/test.sh
```

Tests include plugin discovery/IPC, binding check, focused-window detection, unsupported-mode guard (no global fallback), per-window tag toggling, and photometric pixel inversion check (grim+magick).

## Uninstall

```bash
cd ~/Downloads/widows-invert
./setup.sh uninstall
# or
bash ~/.config/omarchy/plugins/dev.window-inverter/scripts/uninstall.sh
```

Uninstall restores inverted windows, unloads engine, removes only the marked binding/autostart blocks (backups kept), disables plugin, and removes plugin dir.

## Project layout

```
manifest.json Service.qml Panel.qml FlatButton.qml config.json
hyprland/window-inverter.lua
scripts/{detect,build-engine,install,uninstall,toggle,restore-all,restore-one,test}.sh
src/hypr-darkwindow/          # vendored engine source (MIT)
setup.sh
```

## Troubleshooting

```bash
omarchy-shell window-inverter status
hyprctl plugin list | grep -i darkwindow
hyprctl binds -j | jq '.[]|select((.description//"")|test("Window Inverter"))'
hyprctl clients -j | jq '.[]|select((.tags//[])|index("omarchy_invert"))|{address,class,tags}'
hyprctl configerrors
```

If service state looks stale after manual QML edits: `omarchy plugin disable dev.window-inverter && omarchy plugin enable dev.window-inverter`.

## Notes / limitations

- Per-window inversion requires compositor shader support (provided by Hypr-DarkWindow). If engine is not loaded, plugin refuses to toggle (never falls back to global inversion).
- Build is local (no prebuilt binaries downloaded). 
- Window close cleanup is automatic because Hyprland drops tags with the window; plugin refresh also reconciles state.

## License

Plugin code in this repo: MIT (see `LICENSE` if present). Vendored `src/hypr-darkwindow` retains its upstream MIT license.
