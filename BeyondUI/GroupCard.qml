import QtQuick

GlassCard {
    id: group
    default property alias entries: rows.data
    implicitHeight: rows.implicitHeight > 8 ? rows.implicitHeight : 0
    width: parent ? parent.width : 0
    radius: 26; highlight: 0.32
    Column {
        id: rows
        width: group.width
        topPadding: 4; bottomPadding: 4
    }
}
