import QtQuick

// Entrada escalonada para delegados y bloques. Se usa como objeto hijo y se leen sus valores:
//   Appear { id: enter; index: row.index }
//   opacity: enter.opacity; transform: Translate { y: enter.offset }
QtObject {
    id: appear
    property int index: 0
    property int step: 34
    property int duration: 420
    property real distance: 44
    property bool armed: true
    property real t: Motion.off ? 1 : 0
    readonly property real opacity: Math.min(1, t * 1.8)
    readonly property real offset: (1 - Motion.back(t, 1.4)) * Motion.dist(distance)
    readonly property real scale: 1 - (1 - Motion.back(t, 1.8)) * 0.16 * Motion.amount
    function restart() { run.stop(); t = Motion.off ? 1 : 0; if (!Motion.off) run.start() }
    onArmedChanged: if (armed) restart()
    Component.onCompleted: if (armed && !Motion.off) run.start()
    property SequentialAnimation animation: SequentialAnimation {
        id: run
        PauseAnimation { duration: Motion.stagger(appear.index, appear.step) }
        NumberAnimation { target: appear; property: "t"; to: 1; duration: Motion.ms(appear.duration) }
    }
}
