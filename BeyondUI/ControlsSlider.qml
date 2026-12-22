import QtQuick

GlassCard {
    id: slider
    property string label
    property string symbol
    property real value: 0
    property real minimum: 0
    property real preview: value
    property color accent: Theme.accent
    signal moved(real amount)
    implicitHeight: 88
    radius: 26
    opacity: enabled ? 1 : 0.55
    transform: Scale {
        origin.x: slider.width / 2; origin.y: slider.height / 2
        xScale: area.pressed ? 1.026 : 1
        yScale: area.pressed ? 0.96 : 1
        Behavior on xScale { SpringAnimation { spring: 5; damping: Theme.damping(0.34); epsilon: 0.001 } }
        Behavior on yScale { SpringAnimation { spring: 6; damping: Theme.damping(0.28); epsilon: 0.001 } }
    }
    property string displayValue: Math.round(preview * 100) + " %"
    // Pasarse de los extremos estira la barra como goma; al soltar vuelve con resorte.
    property real over: 0
    Behavior on over { enabled: !area.pressed; SpringAnimation { spring: Motion.bouncy.spring; damping: Motion.bouncy.damping; epsilon: 0.001 } }
    function adjust(x) {
        const raw = (x - 31) / (width - 62)
        const beyond = raw > 1 ? raw - 1 : raw < minimum ? raw - minimum : 0
        over = Math.max(-1, Math.min(1, beyond * 1.6)) * Motion.amount
        preview = Math.max(minimum, Math.min(1, raw))
    }
    Binding on preview { value: slider.value; when: !area.pressed }
    Glyph { x: 19; y: 12; width: 21; symbol: slider.symbol; ink: slider.accent }
    Label {
        x: 49; y: 12; width: Math.max(0, readout.x - x - 10)
        text: slider.label; font.pixelSize: 15; font.weight: Font.Medium
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11
    }
    Label {
        id: readout
        anchors.right: parent.right; anchors.rightMargin: 20; y: 12
        color: Theme.secondary; font.pixelSize: 14
        text: slider.displayValue
    }
    Rectangle {
        id: track
        x: 18; y: 43; width: parent.width - 36; height: 30; radius: 15
        color: "#32ffffff"
        transform: Scale {
            origin.x: slider.over >= 0 ? 0 : track.width; origin.y: track.height / 2
            xScale: 1 + Math.abs(slider.over) * 0.09
            yScale: 1 - Math.abs(slider.over) * 0.28
        }
        Rectangle {
            width: Math.max(0, Math.min(parent.width, (parent.width - 26) * slider.preview + 26))
            height: parent.height; radius: 15; color: slider.accent
            Rectangle {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                height: area.pressed ? 17 : 13; width: 3; radius: 1.5; color: "#6208090b"
                Behavior on height { SpringAnimation { spring: 5; damping: Theme.damping(0.25) } }
            }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        onPressed: mouse => slider.adjust(mouse.x)
        onPositionChanged: mouse => slider.adjust(mouse.x)
        onReleased: mouse => {
            slider.moved(Math.max(slider.minimum, Math.min(1, (mouse.x - 31) / (width - 62))))
            Qt.callLater(function() { slider.over = 0 })
        }
        onCanceled: slider.over = 0
    }
}
