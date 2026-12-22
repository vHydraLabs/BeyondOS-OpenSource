import QtQuick
import "../BeyondUI"

AppPage {
    id: sketch
    title: Theme.tr("Dibujo"); action: "download-simple"; accent: Theme.options.autoAccent ? Theme.accent : "#c9a0ff"
    onTriggered: pad.exportImage()
    GlassCard {
        x: 14; width: parent.width - 28
        height: parent.height - 92; radius: 22
        InkPad {
            id: pad
            anchors.fill: parent; anchors.margins: 9
            strokes: Theme.load("sketch", [])
            onEdited: Theme.save("sketch", strokes)
        }
    }
    InkTools {
        anchors { bottom: parent.bottom; bottomMargin: 28; horizontalCenter: parent.horizontalCenter }
        pad: pad
    }
}
