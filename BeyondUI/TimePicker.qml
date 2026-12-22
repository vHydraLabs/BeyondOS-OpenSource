import QtQuick

Row {
    id: picker
    property bool seconds: false
    property alias h: hours.value
    property alias m: minutes.value
    property alias s: secs.value
    readonly property int duration: h * 3600 + m * 60 + (seconds ? s : 0)
    spacing: 12
    height: 164
    function setDuration(total) {
        h = Math.floor(total / 3600)
        m = Math.floor(total / 60) % 60
        s = total % 60
    }

    component Dial: GlassCard {
        id: dial
        property int value: 0
        property int limit: 60
        property string unit
        width: Math.min(104, (picker.width - (picker.seconds ? 24 : 12)) / (picker.seconds ? 3 : 2))
        height: picker.height; radius: 26
        function step(n) { value = ((value + n) % limit + limit) % limit }
        Column {
            anchors.centerIn: parent; spacing: 2
            GlassButton {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 54; height: 36; shadow: false; symbol: "caret-up"; iconSize: 18
                onClicked: dial.step(1)
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Theme.two(dial.value); font.pixelSize: 36; font.weight: Font.DemiBold
                onTextChanged: bump.restart()
                NumberAnimation on scale { id: bump; from: 0.88; to: 1; duration: 240; easing.type: Easing.OutBack }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Theme.tr(dial.unit); color: Theme.secondary; font.pixelSize: 12
            }
            GlassButton {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 54; height: 36; shadow: false; symbol: "caret-down"; iconSize: 18
                onClicked: dial.step(-1)
            }
        }
        DragHandler {
            property int startValue
            target: null; xAxis.enabled: false
            onActiveChanged: if (active) startValue = dial.value
            onTranslationChanged: if (active) dial.value = ((startValue - Math.round(translation.y / 14)) % dial.limit + dial.limit) % dial.limit
        }
        WheelHandler { target: null; onWheel: event => dial.step(event.angleDelta.y > 0 ? 1 : -1) }
    }
    Dial { id: hours; unit: "Horas"; limit: 24 }
    Dial { id: minutes; unit: "Minutos" }
    Dial { id: secs; unit: "Segundos"; visible: picker.seconds }
}
