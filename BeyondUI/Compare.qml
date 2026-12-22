import QtQuick

// Antes / después: la línea barre sola al mostrarse y luego se arrastra con el dedo.
Item {
    id: compare
    property url before
    property url after
    property real split: 0.5
    function sweep() { if (!Motion.off) run.restart() }
    onAfterChanged: if (after.toString()) sweep()
    SequentialAnimation {
        id: run
        PropertyAction { target: compare; property: "split"; value: 1 }
        PauseAnimation { duration: Motion.ms(350) }
        NumberAnimation { target: compare; property: "split"; to: 0; duration: Motion.ms(900); easing.type: Easing.InOutCubic }
        NumberAnimation { target: compare; property: "split"; to: 0.5; duration: Motion.ms(620); easing.type: Easing.OutBack }
    }
    Image {
        anchors.fill: parent; source: compare.after
        fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; sourceSize: Qt.size(860, 860)
    }
    Item {
        width: compare.width * compare.split; height: compare.height; clip: true
        visible: !!compare.before.toString()
        Rectangle { width: compare.width; height: compare.height; color: "#101014" }
        Image {
            width: compare.width; height: compare.height; source: compare.before
            fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; sourceSize: Qt.size(860, 860)
        }
    }
    Rectangle {
        visible: !!compare.before.toString()
        x: compare.width * compare.split - 1.5; width: 3; height: compare.height; color: "white"
        Rectangle {
            anchors.centerIn: parent; width: 34; height: 34; radius: 17; color: "white"
            scale: hand.pressed ? 1.3 : 1
            Behavior on scale { SpringAnimation { spring: 5; damping: 0.25; epsilon: 0.002 } }
            Glyph { anchors.centerIn: parent; width: 20; symbol: "arrows-left-right"; ink: "#111" }
        }
    }
    MouseArea {
        id: hand
        anchors.fill: parent; preventStealing: true
        function move(x) { run.stop(); compare.split = Math.max(0, Math.min(1, x / width)) }
        onPressed: mouse => move(mouse.x)
        onPositionChanged: mouse => move(mouse.x)
    }
}
