import QtQuick
import "../BeyondUI"

// Icono de un programa de Linux (tema del sistema) o de una app de BeyondOS.
Item {
    id: icon
    required property var app
    property date now: new Date()
    height: width
    Loader {
        anchors.fill: parent
        sourceComponent: icon.app.key ? internal : external
    }
    Component { id: internal; SquircleIcon { width: icon.width; shadow: false; app: icon.app; now: icon.now } }
    Component { id: external; Image { source: "image://icon/" + icon.app.icon; sourceSize: Qt.size(128, 128); smooth: true } }
}
