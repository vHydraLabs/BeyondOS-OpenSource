import QtQuick
import "BeyondUI"

// Bottom sheet used by the lock-screen editor: pick a widget, a date format or a shortcut function.
Item {
    id: picker
    property Item backdrop
    property string title
    property var model: []        // [{key, label, symbol}]
    property var selected: []     // keys shown with a check mark
    property bool shown: true
    property bool armed: false
    Timer { running: true; interval: 30; onTriggered: picker.armed = true }
    property real enter: shown && armed ? 1 : 0
    Behavior on enter { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
    signal picked(string key)
    signal closed()
    anchors.fill: parent
    Rectangle {
        anchors.fill: parent; color: "#8c000000"; opacity: picker.enter
        MouseArea { anchors.fill: parent; onClicked: picker.closed() }
    }
    GlassCard {
        id: sheet
        source: picker.backdrop; radius: 30
        tint: "#a0000000"; tintEnd: "#c8000000"; highlight: 0.45
        x: 16; width: parent.width - 32
        height: Math.min(picker.height * 0.66, 82 + list.contentHeight)
        y: picker.height - height - 28 + (1 - picker.enter) * (height + 40)
        opacity: picker.enter
        Label { x: 24; y: 24; text: picker.title; font.pixelSize: 17; font.weight: Font.DemiBold }
        GlassButton {
            x: sheet.width - 92; y: 14; width: 76; height: 40
            source: picker.backdrop; label: Theme.tr("Listo"); selected: true; fontSize: 14
            onClicked: picker.closed()
        }
        ListView {
            id: list
            x: 10; y: 66; width: sheet.width - 20; height: sheet.height - 76
            clip: true; boundsBehavior: Flickable.StopAtBounds
            model: picker.model
            delegate: Item {
                required property var modelData
                width: ListView.view.width; height: 50
                readonly property bool on: picker.selected.indexOf(modelData.key) >= 0
                Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 16; color: "#22ffffff"; opacity: parent.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 24; symbol: modelData.symbol || "" }
                Label { x: 56; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 110; elide: Text.ElideRight
                        text: modelData.label; font.pixelSize: 16 }
                Glyph { anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                        width: 22; symbol: "check"; opacity: parent.on ? 1 : 0; scale: parent.on ? 1 : 0.5
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: picker.picked(modelData.key) }
            }
        }
    }
}
