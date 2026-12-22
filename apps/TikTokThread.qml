import QtQuick
import "../BeyondUI"

ElasticList {
    anchors.fill: parent; anchors.margins: 16; spacing: 20
    delegate: Column {
        required property var modelData
        width: ListView.view.width; spacing: 5
        Label { width: parent.width; text: modelData.author || modelData.sender; color: "#7ee3df"; font.weight: Font.DemiBold }
        Paragraph { text: modelData.text; color: Theme.primary; font.pixelSize: 15 }
        Label { text: modelData.date || ("♡  " + String(modelData.likes || 0)); color: Theme.secondary; font.pixelSize: 12 }
    }
}
