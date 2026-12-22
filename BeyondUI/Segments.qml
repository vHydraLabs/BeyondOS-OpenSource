import QtQuick

GlassCard {
    id: bar
    required property var options
    property int selected: 0
    property color accent: Theme.accent
    signal picked(int position)
    readonly property real cellWidth: (width - 10) / Math.max(1, options.length)
    implicitHeight: 52
    radius: height / 2
    tint: Theme.surface
    highlight: 0.075
    shadow: false
    // Indicador líquido: la cabeza llega antes que la cola y se estira entre opciones.
    property real head: Math.max(0, selected)
    property real tail: Math.max(0, selected)
    Behavior on head { enabled: !Motion.off; SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping + 0.08; epsilon: 0.002 } }
    Behavior on tail { enabled: !Motion.off; SpringAnimation { spring: Motion.gentle.spring * 0.8; damping: Motion.gentle.damping + 0.08; epsilon: 0.002 } }
    GlassCard {
        visible: bar.selected >= 0
        x: 5 + Math.min(bar.head, bar.tail) * bar.cellWidth
        width: bar.cellWidth * (1 + Math.abs(bar.head - bar.tail))
        height: (bar.height - 10) * (1 - Math.min(0.28, Math.abs(bar.head - bar.tail) * 0.25))
        y: (bar.height - height) / 2
        tint: bar.accent; radius: height / 2
    }
    Row {
        x: 5
        Repeater {
            model: bar.options
            Item {
                required property string modelData
                required property int index
                width: bar.cellWidth; height: bar.height
                Label {
                    width: parent.width - 6; anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 13; font.weight: Font.DemiBold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11
                    text: Theme.tr(parent.modelData); color: bar.selected === parent.index ? "#102433" : Theme.text
                    scale: press.pressed ? 0.96 : 1
                    Behavior on scale { SpringAnimation { spring: 5; damping: Theme.damping(0.32); epsilon: 0.001 } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: press; onTapped: bar.picked(parent.index) }
            }
        }
    }
}
