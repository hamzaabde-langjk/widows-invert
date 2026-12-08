import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.Commons

Item {
    id: root
    property var shell: null
    property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
    property var cfg: ({ enabled: true, tag: "omarchy_invert", notify: true, pollMs: 4000 })
    property var activeWin: null
    property var inverted: []
    property bool engineOk: false
    property bool luaOk: false
    property bool forceUnsupported: false
    property string lastError: ""
    // engineOk = DarkWindow plugin loaded (actual per-window shader capability).
    // luaOk tracked for diagnostics only; rule/binding are installed by install.sh.
    readonly property bool supported: !forceUnsupported && engineOk

    FileView { id: cfgFile; path: root.pluginDir + "/config.json"; blockLoading: true }
    FileView { id: capsFile; path: root.pluginDir + "/capabilities.json"; blockLoading: true }
    function _load() {
        try { const t = cfgFile.text(); if (t && t.trim()) cfg = Object.assign({}, cfg, JSON.parse(t)); } catch (e) { lastError = "cfg: " + e; }
        try { const c = capsFile.text(); if (c && c.trim()) luaOk = !!JSON.parse(c).has_lua; } catch (e) { /* caps may be unreadable on first load */ }
    }
    function saveCfg() { cfgFile.setText(JSON.stringify(cfg, null, 2)); }

    Process { id: capProc; command: ["hyprctl","plugin","list"]
        stdout: StdioCollector { onStreamFinished: root.engineOk = /darkwindow/i.test(text) } }
    Process { id: luaProc; command: ["sh","-c","test -f "$HOME/.config/hypr/hyprland.lua" && echo yes || echo no"]
        stdout: StdioCollector { onStreamFinished: root.luaOk = /yes/.test(text) } }
    Process { id: clientsProc; command: ["hyprctl","-j","clients"]
        stdout: StdioCollector { onStreamFinished: root._clients(text) } }
    Process { id: activeProc; command: ["hyprctl","-j","activewindow"]
        stdout: StdioCollector { onStreamFinished: root._active(text) } }

    function refresh() {
        _load();
        if (!clientsProc.running) clientsProc.running = true;
        if (!activeProc.running) activeProc.running = true;
        if (!capProc.running) capProc.running = true;
        if (!luaProc.running) luaProc.running = true;
    }
    function _clients(t) {
        try {
            const arr = JSON.parse(t);
            const list = [];
            const live = {};
            for (const c of arr) {
                live[c.address] = true;
                if ((c.tags||[]).indexOf(cfg.tag) !== -1) list.push({ address:c.address, class:(c.class||c.initialClass||"?"), title:c.title||"", workspace:c.workspace ? (c.workspace.name||c.workspace.id) : "" });
                if (activeWin && c.address === activeWin.address) activeWin = Object.assign({}, activeWin, { tags:c.tags||[], class:(c.class||activeWin.class), title:(c.title||activeWin.title) });
            }
            // cleanup: windows that disappeared are implicitly gone (Hyprland drops tags with window)
            inverted = list;
            // if focused window vanished, clear it
            if (activeWin && !live[activeWin.address]) activeWin = null;
        } catch (e) { lastError = "clients: " + e; }
    }
    function _active(t) {
        try { const w = JSON.parse(t);
            activeWin = (w && w.address) ? { address:w.address, class:w.class||"?", title:w.title||"", tags:w.tags||[] } : null;
        } catch (e) { activeWin = null; }
    }
    function note(msg) { if (cfg.notify) Quickshell.execDetached(["notify-send","-a","Window Inverter","-t","1600",msg]); }
    function tagDispatch(expr) { Quickshell.execDetached(["hyprctl","dispatch",expr]); }
    function toggleFocused() {
        if (!cfg.enabled) { note("Window Inverter is disabled."); return "disabled"; }
        if (!supported) { note("No per-window engine — install Hypr-DarkWindow (no global fallback)."); return "unsupported"; }
        // use cached focused window; refresh keeps it current. fallback to live query.
        if (!activeWin || !activeWin.address) {
            // fire live query and let it toggle
            if (!toggleProc.running) toggleProc.running = true;
            return "pending";
        }
        const on = (activeWin.tags||[]).indexOf(cfg.tag) !== -1;
        tagDispatch('hl.dsp.window.tag({ tag = "' + (on ? "-" : "+") + cfg.tag + '" })');
        // optimistic local update so rapid toggles are stable
        const tags = (activeWin.tags||[]).slice();
        if (on) { const i = tags.indexOf(cfg.tag); if (i>=0) tags.splice(i,1); }
        else if (tags.indexOf(cfg.tag) === -1) tags.push(cfg.tag);
        activeWin = Object.assign({}, activeWin, { tags: tags });
        note((on ? "Restored: " : "Inverted: ") + (activeWin.class || activeWin.address));
        debounce.restart();
        return on ? "restored" : "inverted";
    }
    Process { id: toggleProc
        command: ["hyprctl","-j","activewindow"]
        stdout: StdioCollector { onStreamFinished: root._toggleWithActive(text) } }
    function _toggleWithActive(t) {
        try {
            const w = JSON.parse(t);
            if (!w || !w.address) { note("No focused window."); return; }
            activeWin = { address:w.address, class:w.class||w.initialClass||"?", title:w.title||"", tags:w.tags||[] };
            const on = (activeWin.tags||[]).indexOf(cfg.tag) !== -1;
            tagDispatch('hl.dsp.window.tag({ tag = "' + (on ? "-" : "+") + cfg.tag + '" })');
            const tags = (activeWin.tags||[]).slice();
            if (on) { const i = tags.indexOf(cfg.tag); if (i>=0) tags.splice(i,1); } else tags.push(cfg.tag);
            activeWin = Object.assign({}, activeWin, { tags: tags });
            note((on ? "Restored: " : "Inverted: ") + (activeWin.class || activeWin.address));
            debounce.restart();
        } catch (e) { lastError = "toggle: " + e; note("Toggle failed."); }
    }
    function restoreOne(addr) { Quickshell.execDetached(["bash", root.pluginDir + "/scripts/restore-one.sh", addr]); debounce.restart(); return "ok"; }
    function restoreAll() {
        restoreAllProc.command = ["bash", root.pluginDir + "/scripts/restore-all.sh"];
        restoreAllProc.running = true;
        return "ok";
    }
    Process { id: restoreAllProc
        stdout: StdioCollector { onStreamFinished: { if ((text||"").trim()) root.note("Restored windows."); root.debounce.restart(); } } }
    function setEnabled(on) { if (!on) restoreAll(); cfg.enabled = on; saveCfg(); note(on?"Enabled.":"Disabled — all restored."); return on?"enabled":"disabled"; }

    Timer { id: debounce; interval: 90; onTriggered: root.refresh() }
    Timer { interval: Math.max(2000, root.cfg.pollMs); repeat: true; running: true; triggeredOnStart: true; onTriggered: root.refresh() }
    Connections { target: Hyprland
        function onRawEvent(event) { const n = String(event).split(">>")[0];
            if (["activewindow","activewindowv2","openwindow","closewindow","windowtitle","changefloatingmode"].indexOf(n) !== -1) debounce.restart(); } }
    Component.onCompleted: { _load(); refresh(); }

    ShellIpc {
        target: "window-inverter"
        function ping(): string { return "pong"; }
        function toggle(): string { return root.toggleFocused(); }
        function restoreAll(): string { return root.restoreAll(); }
        function restoreOne(addr: string): string { return root.restoreOne(addr); }
        function refresh(): void { root.refresh(); }
        function focused(): string { return root.activeWin ? root.activeWin.address : ""; }
        function enable(): string { return root.setEnabled(true); }
        function disable(): string { return root.setEnabled(false); }
        function panel(): string { Quickshell.execDetached(["omarchy-shell","shell","summon","dev.window-inverter","{}"]); return "ok"; }
        function status(): string { return JSON.stringify({ enabled:root.cfg.enabled, supported:root.supported, engineOk:root.engineOk, focused:root.activeWin, inverted:root.inverted, lastError:root.lastError }); }
        function debugForceUnsupported(on: bool): void { root.forceUnsupported = on; }
    }
}
