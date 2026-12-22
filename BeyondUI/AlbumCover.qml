import QtQuick

GlassCard {
    id: cover
    property int track: 0
    property bool playing: false
    readonly property bool warm: track % 2 === 0
    radius: width * 0.19
    height: width
    tint: warm ? "#ffb584" : "#83e6da"
    tintEnd: warm ? "#9a295c" : "#233e8c"
    highlight: 0.9
    Behavior on tint { ColorAnimation { duration: 460 } }
    Behavior on tintEnd { ColorAnimation { duration: 460 } }
    onTrackChanged: swap.restart()
    SequentialAnimation {
        id: swap
        NumberAnimation { target: art; property: "scale"; from: 0.82; to: 1.0; duration: 510; easing.type: Easing.OutBack }
    }
    Item {
        id: art; anchors.fill: parent
        Rectangle {
            anchors.centerIn: parent; width: parent.width * 0.76; height: width; radius: width / 2
            color: "#35271148"; border.color: "#7affffff"
        }
        Item {
            anchors.fill: parent
            RotationAnimation on rotation {
                from: 0; to: 360; duration: 30000; loops: Animation.Infinite
                running: cover.playing && cover.visible && Theme.profile !== "economy"
            }
            Repeater {
                model: 11
                Rectangle {
                    required property int index
                    width: parent.width * (0.66 - index * 0.038)
                    height: width; radius: width / 2
                    x: (parent.width - width) / 2 + Math.cos(index * 0.48) * parent.width * 0.07
                    y: (parent.height - height) / 2 + Math.sin(index * 0.48) * parent.width * 0.07
                    border.width: Math.max(1, parent.width * 0.008); border.color: Qt.rgba(1, 1, 1, 0.78 - index * 0.04)
                    color: "transparent"; antialiasing: true
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent; width: parent.width * 0.2; height: width; radius: width / 2
            color: cover.warm ? "#ffdcad" : "#bef5ef"
            Rectangle { anchors.centerIn: parent; width: parent.width * 0.2; height: width; radius: width / 2; color: "#502551" }
        }
    }
}
