import QtQuick

// Navegación lateral de las apps en PC (sustituye a las pestañas flotantes del móvil).
Column {
    id: bar
    required property var choices        // [[icono, nombre]]
    property int current: 0
    property color accent: Theme.accent
    signal picked(int index)
    width: 196; spacing: 4
    Repeater {
        model: bar.choices
        Rectangle {
            id: entry
            required property var modelData
            required property int index
            readonly property bool chosen: bar.current === index
            width: bar.width; height: 44; radius: 14
            color: chosen ? bar.accent : over.hovered ? (Theme.light ? "#12000000" : "#1cffffff") : "transparent"
            Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 19; symbol: entry.modelData[0]; ink: entry.chosen ? "#102432" : Theme.text }
            Label {
                x: 44; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter
                text: Theme.tr(entry.modelData[1]); font.pixelSize: 14; font.weight: Font.DemiBold
                color: entry.chosen ? "#102432" : Theme.text
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: bar.picked(entry.index) }
        }
    }
}
