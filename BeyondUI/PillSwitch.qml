import QtQuick

Rectangle {
    id: control
    property bool checked: false
    property color accent: Theme.accent
    width: 48; height: 28; radius: height / 2
    color: checked ? accent : "#57575d"
    Behavior on color { ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Rectangle {
        id: thumb
        // The thumb stretches while it travels, like the iOS switch.
        readonly property real stretch: travel.running && !Motion.reduced ? 11 : 0
        x: (control.checked ? 23 : 3) - (control.checked ? stretch : 0); y: 3
        width: 22 + stretch; height: 22; radius: 11
        color: "#ffffff"
        Behavior on x { SpringAnimation { id: travel; spring: Motion.snappy.spring; damping: Motion.bouncy.damping; epsilon: 0.03 } }
        // La perilla se aplasta al viajar: gota que cruza.
        transform: Scale { origin.x: thumb.width / 2; origin.y: thumb.height / 2; yScale: travel.running && !Motion.reduced ? 0.78 : 1
            Behavior on yScale { SpringAnimation { spring: 6; damping: 0.22; epsilon: 0.005 } } }
        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Rectangle {
            z: -1; anchors.fill: parent; anchors.topMargin: 2; anchors.margins: -1
            radius: height / 2; color: "#33000000"
        }
    }
}
