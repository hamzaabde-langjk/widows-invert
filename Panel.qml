import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

Item {
    id: root
    property bool opened: false
    property var inverted: []
    property var activeWin: null
    property bool engineOk: false
    readonly property int pad: Style.space(16)
    function open(payloadJson) { opened = true; refresh(); hideTimer.restart(); }
    function close() { opened = false; }
    function refresh() {
        if (!clientsProc.running) clientsProc.running = true;
        if (!activeProc.running) activeProc.running = true;
        if (!capProc.running) capProc.running = true;
    }
    function tagDispatch(expr) { Quickshell.execDetached(["hyprctl","dispatch",expr]); refreshSoon.restart(); }
    Process { id: capProc; command: ["hyprctl","plugin","list"]
        stdout: StdioCollector { onStreamFinished: root.engineOk = /darkwindow/i.test(text) } }
    Process { id: clientsProc; command: ["hyprctl","-j","clients"]
        stdout: StdioCollector { onStreamFinished: { try { const a = JSON.parse(text); const l = [];
            for (const c of a) if ((c.tags||[]).indexOf("omarchy_invert") !== -1) l.push({ address:c.address, class:c.class||"?", title:c.title||"" });
            root.inverted = l; } catch(e) {} } } }
    Process { id: activeProc; command: ["hyprctl","-j","activewindow"]
        stdout: StdioCollector { onStreamFinished: { try { const w = JSON.parse(text);
            root.activeWin = (w && w.address) ? { address:w.address, class:w.class||"?", title:w.title||"", tags:w.tags||[] } : null;
            } catch(e) { root.activeWin = null; } } } }
    Timer { id: hideTimer; interval: 9000; onTriggered: root.opened = false }
    Timer { id: refreshSoon; interval: 150; onTriggered: root.refresh() }
    Timer { interval: 1500; repeat: true; running: root.opened; onTriggered: root.refresh() }
    Shortcut { sequence: "Escape"; enabled: root.opened; onActivated: root.close() }

    OverlayWindow {
        id: surf
        shown: root.opened
        shownKeyboardFocus: WlrKeyboardFocus.OnDemand
        WlrLayershell.namespace: "dev-window-inverter"
        mask: Region { item: card }
        BorderSurface {
            id: card
            anchors.top: parent.top; anchors.right: parent.right
            anchors.topMargin: Style.space(12); anchors.rightMargin: Style.space(12)
            width: Style.space(380)
            height: card.borderTop + root.pad + content.implicitHeight + root.pad + card.borderBottom
            color: Util.alpha(Commons.Color.background, 0.97)
            borderSpec: Border.surfaceSpec("popups","border",Commons.Color.popups.border,Math.max(1,Style.space(2)))
            radius: Style.cornerRadius
            Column {
                id: content
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.leftMargin: card.borderLeft + root.pad
                anchors.rightMargin: card.borderRight + root.pad
                anchors.topMargin: card.borderTop + root.pad
                spacing: Style.space(8)
                Row { width: parent.width; spacing: Style.space(8)
                    Text { text: "Window Inverter"; color: Commons.Color.popups.text; font.pixelSize: Style.font.title; font.bold: true; width: parent.width - 40 }
                    FlatButton { text: "✕"; onClicked: root.close() } }
                Text { width: parent.width; wrapMode: Text.Wrap
                    text: root.engineOk ? "Engine: Hypr-DarkWindow (per-window)" : "Unsupported: install Hypr-DarkWindow (no global fallback)"
                    color: root.engineOk ? Commons.Color.accent : Commons.Color.popups.text; font.pixelSize: Style.font.subtitle }
                Text { width: parent.width; text: "Shortcut: SUPER + N — toggle focused"; color: Commons.Color.popups.text; font.pixelSize: Style.font.subtitle }
                Text { width: parent.width; elide: Text.ElideRight
                    text: root.activeWin ? ("Focused: " + root.activeWin.class + ((root.activeWin.tags||[]).indexOf("omarchy_invert") !== -1 ? "  [INVERTED]" : "  [normal]")) : "Focused: (none)"
                    color: Commons.Color.popups.text; font.pixelSize: Style.font.body }
                Rectangle { width: parent.width; height: 1; color: Util.alpha(Commons.Color.popups.text, 0.2) }
                Text { text: "Inverted windows (" + root.inverted.length + ")"; color: Commons.Color.popups.text; font.pixelSize: Style.font.subtitle }
                Repeater { model: root.inverted
                    delegate: Row { width: content.width; spacing: Style.space(8)
                        Text { width: parent.width - 40; elide: Text.ElideRight; text: modelData.class + " — " + modelData.title; color: Commons.Color.popups.text; font.pixelSize: Style.font.body }
                        FlatButton { text: "↩"; onClicked: root.tagDispatch('hl.dsp.window.tag({ tag = "-omarchy_invert", window = "address:' + modelData.address + '" })') } } }
                Row { spacing: Style.space(8)
                    FlatButton { text: "Toggle focused"; fg: Commons.Color.accent; onClicked: root.tagDispatch('hl.dsp.window.tag({ tag = "omarchy_invert" })') }
                    FlatButton { text: "Restore all"; visible: root.inverted.length > 0
                        onClicked: { for (const w of root.inverted) root.tagDispatch('hl.dsp.window.tag({ tag = "-omarchy_invert", window = "address:' + w.address + '" })'); } } }
            }
        }
    }
}
