import QtQuick

GlassCard {
    property real rounding: Theme.options.dockRadius
    radius: Math.min(height / 2, rounding)
    highlight: 0.8
    refraction: 1.46
    tint: "#10000000"
    tintEnd: "#40000000"
    // Thin rim so the corner radius stays readable now that the glass itself is much less white.
    Rectangle {
        anchors.fill: parent; color: "transparent"
        radius: parent.radius
        border.width: 1; border.color: "#30ffffff"
    }
}
