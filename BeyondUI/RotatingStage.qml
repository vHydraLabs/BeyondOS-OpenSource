import QtQuick
import QtQuick.Window

Item {
    id: stage
    default property alias media: canvas.data
    property int turns: 0
    property bool automatic: true
    readonly property bool horizontal: automatic && Screen.orientation === Qt.LandscapeOrientation && Screen.width > Screen.height && height > width
    readonly property int angle: turns * 90 + (horizontal ? 90 : 0)
    function rotateRight() { ++turns }
    clip: true
    Item {
        id: canvas
        anchors.centerIn: parent
        width: stage.angle % 180 ? stage.height : stage.width
        height: stage.angle % 180 ? stage.width : stage.height
        rotation: stage.angle
        Behavior on rotation { SpringAnimation { spring: 3.1; damping: 0.38; epsilon: 0.1 } }
        Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
    }
}
