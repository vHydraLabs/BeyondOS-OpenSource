import QtQuick
import "../BeyondUI"

// Barra que avanza bajo un icono mientras su app se está abriendo.
Rectangle {
    id: bar
    required property var shell
    required property string key
    visible: shell.launching === key
    width: 44; height: 4; radius: 2; color: "#73000000"
    Rectangle { height: parent.height; radius: 2; color: Theme.accent; width: Math.max(height, parent.width * bar.shell.launchProgress) }
}
