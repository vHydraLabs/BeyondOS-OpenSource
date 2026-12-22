import QtQuick

// Take one logical-resolution snapshot, then filter it in two cached passes.
// All lenses on the same surface share the final texture.
ShaderEffectSource {
    id: result
    required property Item scene
    property bool wallpaper: false
    property real reduction: wallpaper ? 1 : 2
    property real zoom: 1
    function refresh() {
        if (!scene || width <= 0 || height <= 0) return
        snapshot.scheduleUpdate()
        horizontal.scheduleUpdate()
        scheduleUpdate()
    }
    Component.onCompleted: Qt.callLater(refresh)
    onSceneChanged: Qt.callLater(refresh)
    onTextureSizeChanged: Qt.callLater(refresh)
    Connections {
        target: result.scene
        ignoreUnknownSignals: true
        function onTextureInvalidated() { Qt.callLater(result.refresh) }
    }
    width: scene.width
    height: scene.height
    visible: false
    live: false
    smooth: true
    textureSize: Qt.size(Math.max(1, Math.round(width / reduction)),
                         Math.max(1, Math.round(height / reduction)))

    ShaderEffectSource {
        id: snapshot
        sourceItem: result.scene
        textureSize: Qt.size(Math.max(1, Math.ceil(result.width)), Math.max(1, Math.ceil(result.height)))
        // Filter fine strokes before shrinking the scene.
        mipmap: result.reduction > 1
        smooth: true; visible: false; live: false
    }
    ShaderEffectSource {
        id: horizontal
        textureSize: result.textureSize
        smooth: true; visible: false; live: false
        sourceItem: ShaderEffect {
            width: result.width; height: result.height
            property size stepSize: Qt.size(1 / result.textureSize.width, 0)
            property var source: snapshot
            fragmentShader: "../blur.frag.qsb"
        }
    }
    sourceItem: ShaderEffect {
        width: result.width; height: result.height
        property size stepSize: Qt.size(0, 1 / result.textureSize.height)
        property var source: horizontal
        fragmentShader: "../blur.frag.qsb"
    }
}
