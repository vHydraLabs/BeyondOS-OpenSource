import QtQuick

ListView {
    id: list
    readonly property Item edges: ScrollEdges { view: list }
    clip: true
    boundsBehavior: Flickable.DragAndOvershootBounds
    flickDeceleration: 3200
    maximumFlickVelocity: 4600
    spacing: 10
    bottomMargin: 18
    readonly property real offset: Math.max(0, contentY - originY)
    rebound: Transition { NumberAnimation { properties: "x,y"; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 0.55 } }
    // Primera carga: las filas entran en cascada desde abajo.
    populate: Transition {
        id: cascade
        enabled: !Motion.off
        SequentialAnimation {
            PropertyAction { property: "opacity"; value: 0 }
            PauseAnimation { duration: Motion.stagger(cascade.ViewTransition.index, 45) }
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 1; duration: Motion.ms(220) }
                NumberAnimation { property: "y"; from: cascade.ViewTransition.destination.y + Motion.dist(90); duration: Motion.ms(520); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                NumberAnimation { property: "scale"; from: 1 - 0.14 * Motion.amount; to: 1; duration: Motion.ms(520); easing.type: Easing.OutBack }
            }
        }
    }
    add: Transition { ParallelAnimation {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.88; to: 1; duration: Theme.motionBase; easing.type: Easing.OutBack; easing.overshoot: Theme.overshoot }
    } }
    addDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.motionBase; easing.type: Easing.OutBack; easing.overshoot: Theme.overshoot * 0.5 } }
    remove: Transition { ParallelAnimation {
        NumberAnimation { property: "opacity"; to: 0; duration: Theme.motionFast; easing.type: Easing.InCubic }
        NumberAnimation { property: "scale"; to: 0.9; duration: Theme.motionFast; easing.type: Easing.InCubic }
    } }
    removeDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.motionBase; easing.type: Easing.OutQuint } }
    displaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.motionBase; easing.type: Easing.OutBack; easing.overshoot: Theme.overshoot * 0.5 } }
}
