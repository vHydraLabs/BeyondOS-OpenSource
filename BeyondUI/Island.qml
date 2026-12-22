import QtQuick

// Cápsula superior que gotea desde la muesca, se estira hasta ser tarjeta y vuelve a recogerse.
// El contenido (hijos) se muestra sobre la forma líquida. Se descarta empujándola hacia arriba.
Item {
    id: island
    property bool open: false
    property real cardWidth: parent ? parent.width - 36 : 300
    property real cardHeight: 76
    property real cardTop: 8
    default property alias content: holder.data
    signal dismissed()
    signal expanded()

    property real s: open ? 1 : 0
    Behavior on s {
        enabled: !Motion.off
        SpringAnimation { spring: Motion.snappy.spring * 0.8; damping: island.open ? Motion.bouncy.damping + 0.06 : 0.55; epsilon: 0.001 }
    }
    property real push: 0      // arrastre vertical del dedo, px
    NumberAnimation { id: settle; target: island; property: "push"; to: 0; duration: Motion.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot }
    readonly property real phase: Math.max(0, Math.min(1, s))
    visible: s > 0.01
    height: cardTop + cardHeight + 40

    // Geometría de la gota: de un punto en la muesca a la tarjeta completa.
    readonly property real stretchX: Math.min(1, Math.max(0, s * 1.15 - 0.05))
    readonly property real cw: 46 + (cardWidth - 46) * (s > 1 ? s : stretchX)
    readonly property real ch: 14 + (cardHeight - 14) * Math.max(0, s > 1 ? s : phase * phase * (3 - 2 * phase))
    readonly property real cy: 7 + (cardTop + cardHeight / 2 - 7) * phase + push

    ShaderEffect {
        width: island.width; height: island.height
        property size size: Qt.size(width, height)
        property vector4d a: Qt.vector4d(width / 2, -2, 38 * (1 - island.phase) + 4, 9 * (1 - island.phase))
        property vector4d b: Qt.vector4d(width / 2, island.cy, island.cw / 2, island.ch / 2)
        property real fuse: 46 * (1 - island.phase) + 2
        property color ink: "#f20b0b0e"
        fragmentShader: "../blob.frag.qsb"
    }
    Item {
        id: holder
        x: (island.width - width) / 2; y: island.cy - height / 2
        width: island.cardWidth; height: island.cardHeight
        opacity: Math.max(0, Math.min(1, (island.phase - 0.55) * 2.6))
        scale: island.cw / Math.max(1, island.cardWidth) * 0.35 + 0.65
    }
    DragHandler {
        target: null; xAxis.enabled: false
        enabled: island.open
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        property real speed: 0
        onTranslationChanged: if (active) {
            speed = centroid.velocity.y
            island.push = translation.y < 0 ? translation.y : translation.y * 0.25
        }
        onActiveChanged: {
            if (active) { settle.stop(); speed = 0; return }
            if (island.push < -24 || speed < -500) island.dismissed()
            else if (island.push > 14) island.expanded()
            settle.restart()
        }
    }
}
