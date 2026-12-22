import QtQuick

// Keeps long groups virtualized. Only the visible rows are instantiated.
ActionRow {
    id: row
    required property int index
    readonly property bool first: index === 0
    readonly property bool last: !ListView.view || index === ListView.view.count - 1
    property color tint: Theme.surface
    width: ListView.view ? ListView.view.width : 0
    divider: false
    tile: !hasPreview
    Item {
        anchors.fill: parent; clip: true; z: -1
        Rectangle {
            width: parent.width
            y: row.first ? 0 : -26
            height: parent.height + (row.first ? 0 : 26) + (row.last ? 0 : 26)
            radius: 26; color: row.tint; antialiasing: true
        }
        Rectangle {
            visible: !row.last; anchors.bottom: parent.bottom
            x: row.leadingInset; width: parent.width - x - 18
            height: 1 / Screen.devicePixelRatio; color: Theme.divider
        }
    }
}
