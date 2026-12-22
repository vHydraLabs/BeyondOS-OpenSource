import QtQuick

// Render a narrow band of the scroll content, excluding the overlay itself.
Item {
    id: edges
    required property Flickable view
    property color surface: Theme.background
    parent: view
    anchors.fill: parent
    z: 20
    enabled: false
    visible: view.height > 115 && view.contentHeight > view.height && view.width > 0
    FrostBand { upper: true; view: edges.view; surfaceColor: edges.surface }
    FrostBand { upper: false; view: edges.view; surfaceColor: edges.surface }
}
