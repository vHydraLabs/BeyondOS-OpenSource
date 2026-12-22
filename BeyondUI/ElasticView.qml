import QtQuick

Flickable {
    id: flick
    readonly property Item edges: ScrollEdges { view: flick }
    clip: true
    // Dissolve content into transparency at the scrolled edges instead of a hard cut.
    property bool softEdges: true
    layer.enabled: softEdges && GraphicsInfo.api !== GraphicsInfo.Software
    layer.effect: ShaderEffect {
        property real topAmt: Math.max(0, Math.min(1, (flick.contentY - flick.originY) / 16))
        property real botAmt: Math.max(0, Math.min(1, (flick.originY + flick.contentHeight - flick.contentY - flick.height) / 16))
        property real band: Math.min(0.5, 56 / Math.max(1, flick.height))
        fragmentShader: "../fade.frag.qsb"
    }
    contentWidth: width
    boundsBehavior: Flickable.DragAndOvershootBounds
    flickableDirection: Flickable.VerticalFlick
    maximumFlickVelocity: 4600
    flickDeceleration: 3200
    rebound: Transition { NumberAnimation { properties: "x,y"; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 0.55 } }
}
