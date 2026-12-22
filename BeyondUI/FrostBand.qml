import QtQuick

Loader {
    required property Flickable view
    required property color surfaceColor
    id: edge
    required property bool upper
    width: parent.width; height: Math.min(64, parent.height * 0.12)
    y: upper ? 0 : parent.height - height
    readonly property real remaining: upper ? edge.view.contentY - edge.view.originY
        : edge.view.originY + edge.view.contentHeight - edge.view.contentY - parent.height
    opacity: Math.max(0, Math.min(1, remaining / 16))
    active: visible && opacity > 0
    sourceComponent: GraphicsInfo.api === GraphicsInfo.Software ? fade : frosted
    Component {
        id: fade
        Rectangle {
            rotation: edge.upper ? 0 : 180
            gradient: Gradient {
                GradientStop { position: 0; color: edge.surfaceColor }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
    Component {
        id: frosted
        ShaderEffect {
            property color surface: edge.upper && edge.view.y === 0 && edge.view.parent && edge.view.parent.beneathHeader === edge.view ? "transparent" : edge.surfaceColor
            readonly property real factor: Theme.bandReduction
            property real flip: edge.upper ? 0 : 1
            property var source: ShaderEffectSource {
                sourceItem: edge.view.contentItem
                sourceRect: Qt.rect(edge.view.contentX, edge.view.contentY + edge.y - 4,
                                    edge.width, edge.height + 8)
                textureSize: Qt.size(Math.ceil(edge.width / factor), Math.ceil((edge.height + 8) / factor))
                smooth: true; live: true; visible: false
            }
            property size stepSize: Qt.size(1 / Math.max(1,width), 1 / Math.max(1,height))
            fragmentShader: "../edge.frag.qsb"
        }
    }
}
