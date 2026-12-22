import QtQuick
import "BeyondUI"

// A blurred copy of an image: decoded small, then run through the shared two-pass blur. level = opacity.
Item {
    id: layer
    property url source
    property size decode: Qt.size(72, 156)
    property real reduction: 6
    property real level: 0
    visible: level > 0.01
    onVisibleChanged: if (visible) tex.refresh()
    Image {
        id: img
        anchors.fill: parent
        source: layer.source; sourceSize: layer.decode
        fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true
        onStatusChanged: if (status === Image.Ready) tex.refresh()
    }
    GlassTexture { id: tex; scene: img; reduction: layer.reduction }
    ShaderEffect { anchors.fill: parent; property var source: tex; opacity: layer.level }
}
