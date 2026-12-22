import QtQuick

GlassCard {
    id: tabs
    required property var choices
    property int current: 0
    property color accent: Theme.accent
    property real cell: (width - 12) / choices.length
    property real target: pan.active ? Math.min(choices.length - 1, Math.max(0, (pan.centroid.position.x - 6) / cell - 0.5)) : current
    property real head: target
    property real tail: target
    signal picked(int index)

    height: 68; radius: 34
    property Flickable view: null
    GlassBand { id: band; view: tabs.view; bar: tabs }
    source: band.available && !Theme.light ? band : null
    sampleArea: Qt.vector4d(0,0,1,1)
    tint: source ? "#4d000000" : "#bb101010"
    refraction: 1.55
    highlight: 0.76
    Behavior on head { enabled: !pan.active; SpringAnimation { spring: 5.2; damping: Theme.damping(0.36); epsilon: 0.002 } }
    Behavior on tail { SpringAnimation { spring: 3.1; damping: Theme.damping(0.43); epsilon: 0.002 } }
    ShaderEffect {
        anchors.fill: parent; anchors.margins: 5
        property size dims: Qt.size(width, height)
        property real head: (tabs.head + 0.5) * tabs.cell + 1
        property real tail: (Math.max(tabs.head - 0.4,Math.min(tabs.head + 0.4,tabs.tail)) + 0.5) * tabs.cell + 1
        property real span: tabs.cell - 3
        property color ink: tabs.accent
        fragmentShader: "../island.frag.qsb"
    }
    Row {
        x: 6
        Repeater {
            model: tabs.choices
            Item {
                id: slot
                required property var modelData
                required property int index
                width: tabs.cell; height: tabs.height
                readonly property color ink: Math.abs(tabs.head - index) < 0.47 ? "#102432" : "white"
                scale: press.pressed ? 0.96 : 1
                Behavior on scale { SpringAnimation { spring: 5; damping: Theme.damping(0.28); epsilon: 0.001 } }
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 6
                    spacing: 2
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: 21; symbol: slot.modelData[0]; ink: slot.ink }
                    Label {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        text: Theme.tr(slot.modelData[1]); font.pixelSize: 11; font.weight: Font.DemiBold; color: slot.ink
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9
                    }
                }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: press; onTapped: tabs.picked(slot.index) }
            }
        }
    }
    DragHandler {
        id: pan
        target: null
        yAxis.enabled: false
        property int last
        onCentroidChanged: if (active) last = Math.max(0, Math.min(tabs.choices.length - 1, Math.floor((centroid.position.x - 6) / tabs.cell)))
        onActiveChanged: if (!active) tabs.picked(last)
    }
}
