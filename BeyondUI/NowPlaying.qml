import QtQuick

GlassCard {
    id: strip
    required property var player
    property bool compact: false
    property bool canDismiss: false
    signal jump()
    implicitHeight: compact ? 56 : 92
    radius: compact ? 27 : 29
    tint: compact ? "#fa08080a" : "#d1242426"
    highlight: compact ? 0.28 : 0.8

    Item {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: controls.left }
        GlassCard {
            id: record
            x: strip.compact ? 9 : 15; anchors.verticalCenter: parent.verticalCenter
            width: strip.compact ? 36 : 52; height: width; radius: width * 0.29
            tint: "#ff9b80"; tintEnd: "#de2461"; shadow: false
            Glyph { width: parent.width * 0.6; anchors.centerIn: parent; symbol: "music-notes" }
        }
        Column {
            x: record.x + record.width + 10; width: parent.width - x - 5
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label { width: parent.width; text: strip.player.title; font.weight: Font.DemiBold; font.pixelSize: strip.compact ? 13 : 16 }
            Label { width: parent.width; text: strip.player.artist; font.pixelSize: 12; color: Theme.secondary }
        }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: strip.jump() }
    }
    Row {
        id: controls
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4
        component Control: GlassButton {
            width: strip.compact ? 36 : 40; height: width; iconSize: 18
            shadow: false; highlight: 0.22
        }
        Control { symbol: "skip-back"; onClicked: strip.player.skip(-1) }
        Control { symbol: strip.player.playing ? "pause" : "play"; selected: true; accent: "white"; onClicked: strip.player.toggle() }
        Control { symbol: "skip-forward"; onClicked: strip.player.skip(1) }
        Control { visible: strip.canDismiss; symbol: "x"; onClicked: strip.player.stop() }
    }
    Rectangle {
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: strip.compact ? 4 : 8 }
        width: parent.width - 55; height: 2; radius: 1; color: "#44ffffff"
        Rectangle { width: strip.player ? parent.width * strip.player.progress : 0; height: 2; color: Theme.accent; radius: 1 }
    }
}
