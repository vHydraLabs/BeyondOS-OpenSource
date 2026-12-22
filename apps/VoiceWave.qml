import QtQuick
import "../BeyondUI"

Item {
    id: meter
    property var levels: []
    property real progress: 0
    property real seconds: 0
    property bool active: false
    property bool recording: false
    signal tapped()
    signal seek(real fraction)
    implicitHeight: 44
    GlassButton {
        id: control
        anchors.verticalCenter: parent.verticalCenter
        width: 38; height: 38; iconSize: 20
        tint: "#28ffffff"; shadow: false
        ink: meter.recording ? "#ff7970" : "#eefffb"
        symbol: meter.recording ? "record" : meter.active ? "pause" : "play"
        onClicked: meter.tapped()
    }
    Canvas {
        id: wave
        anchors { left: control.right; leftMargin: 9; right: time.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
        height: 36
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const n = Math.max(1, Math.floor(width / 4))
            const values = meter.levels || []
            ctx.lineCap = "round"
            ctx.lineWidth = 2.5
            for (let i = 0; i < n; ++i) {
                const level = values.length ? values[Math.floor(i * values.length / n)] : 0
                const h = Math.max(1.2, Math.min(14, level * 0.14))
                const x = 2 + i * width / n
                ctx.strokeStyle = meter.recording || i / n < meter.progress ? "#86f6bd" : "#96b4ad"
                ctx.beginPath()
                ctx.moveTo(x, height / 2 - h)
                ctx.lineTo(x, height / 2 + h)
                ctx.stroke()
            }
        }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; enabled: !meter.recording; onTapped: event => meter.seek(event.position.x / wave.width) }
    }
    Label {
        id: time
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        text: Math.floor(meter.seconds / 60) + ":" + ("0" + Math.floor(meter.seconds % 60)).slice(-2)
        font.pixelSize: 12; color: "#e2eeec"
    }
    onLevelsChanged: wave.requestPaint()
    onProgressChanged: wave.requestPaint()
}
