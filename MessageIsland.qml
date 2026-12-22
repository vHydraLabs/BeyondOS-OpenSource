import QtQuick
import "BeyondUI"

GlassCard {
    id: notice
    required property var message
    property bool privateMode: false
    width: parent.width - 36; height: 76
    radius: 29; tint: "#8a000000"; highlight: 0.74
    property string pressedChat: ""
    // Own the whole pointer sequence, including the part over home widgets.
    MouseArea {
        anchors.fill: parent
        preventStealing: true
        acceptedButtons: Qt.AllButtons
        onPressed: notice.pressedChat = notice.message.chat || ""
        onClicked: if (notice.pressedChat) notice.clicked()
    }
    Rectangle {
        x: 16; anchors.verticalCenter: parent.verticalCenter
        width: 44; height: 44; radius: 15; color: "#24b96c"
        Glyph { width: 32; anchors.centerIn: parent; symbol: "whatsapp-logo" }
    }
    Column {
        x: 74; width: parent.width - 94; anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Label {
            width: parent.width; font.weight: Font.DemiBold
            text: notice.privateMode || !notice.message.chatName ? "WhatsApp" : notice.message.chatName
        }
        Label {
            width: parent.width; color: "#eeeeee"; font.pixelSize: 14
            text: notice.privateMode || !notice.message.preview ?
                (whatsApp.unread > 1 ? whatsApp.unread + Theme.tr(" mensajes sin leer") : Theme.tr("Nuevo mensaje")) : notice.message.preview
        }
    }
}
