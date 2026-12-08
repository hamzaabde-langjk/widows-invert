import QtQuick
import qs.Commons
Rectangle {
    id: btn
    property string text: ""
    property color fg: Commons.Color.popups.text
    signal clicked()
    implicitWidth: label.implicitWidth + Style.space(16)
    implicitHeight: Style.space(26)
    radius: Style.cornerRadius
    color: ma.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.12) : Util.alpha(Commons.Color.popups.text, 0.06)
    Text { id: label; anchors.centerIn: parent; text: btn.text; color: btn.fg; font.pixelSize: Style.font.subtitle }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
}
