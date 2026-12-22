import QtQuick

// Capture just the strip of scroll content behind a bar. The bar is a sibling
// of the view, so it can never feed its own pixels back into the capture.
ShaderEffectSource {
    id: band
    required property Flickable view
    required property Item bar
    property bool upper: false
    readonly property real zoom: 1
    readonly property real factor: Theme.bandReduction
    // Include neighbouring rows so filtering across the header seam never
    // repeats the final row of text.
    readonly property int margin: 4
    function paddedArea(area) {
        const h = height + 2 * margin
        return Qt.vector4d(area.x, (margin + area.y * height) / h, area.z, area.w * height / h)
    }
    readonly property bool available: !!view && view.visible && bar.visible && bar.width > 0 && bar.height > 0
        && GraphicsInfo.api !== GraphicsInfo.Software
        && (!upper || view.contentY > view.originY + view.y + 1)
    width: bar.width; height: bar.height
    visible: false; smooth: true; mipmap: true
    sourceItem: available ? view.contentItem : null
    // Follow changes inside the visible strip, even when scrolling stops.
    live: available
    textureSize: Qt.size(Math.max(1, Math.ceil(width / factor)), Math.max(1, Math.ceil((height + 2 * margin) / factor)))
    sourceRect: {
        if (!available) return Qt.rect(0,0,1,1)
        const left = upper ? -view.x : bar.x - view.x
        const top = upper ? -height - view.y : bar.y - view.y
        return Qt.rect(view.contentX + left, view.contentY + top - margin, width, height + 2 * margin)
    }
}
