import QtQuick

GlassCard {
    id: card
    property alias title: row.title
    property alias subtitle: row.subtitle
    property alias value: row.value
    property alias symbol: row.symbol
    property alias ink: row.ink
    property alias trailing: row.trailing
    property alias toggle: row.toggle
    property alias checked: row.checked
    property alias preview: row.preview
    implicitHeight: row.implicitHeight
    radius: 24
    interactive: true
    ActionRow {
        id: row
        anchors.fill: parent; divider: false; interactive: false
        tile: !hasPreview
        Accessible.onPressAction: if (card.interactive && card.enabled) card.clicked()
    }
}
