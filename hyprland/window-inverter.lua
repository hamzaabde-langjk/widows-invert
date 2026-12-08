-- dev.window-inverter (generated template; install.sh rewrites with absolute paths)
-- Manual use: replace PLUGIN_DIR with your plugin path.
local plugin_dir = os.getenv("HOME") .. "/.config/omarchy/plugins/dev.window-inverter"
o.bind("SUPER + N", "Window Inverter: toggle focused window", "bash " .. plugin_dir .. "/scripts/toggle.sh")
o.bind("SUPER + ALT + N", "Window Inverter: open panel", "omarchy-shell shell summon dev.window-inverter '{}'")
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
