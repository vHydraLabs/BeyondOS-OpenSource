import QtQuick

// El logo de BeyondOS: la B del arranque en serif, con una chispa de cuatro puntas a la derecha.
Item {
    id: logo
    property real size: 32
    FontLoader { id: face; source: "../assets/fonts/serif/InstrumentSerif-Regular.ttf" }
    width: size; height: size
    Accessible.name: "BeyondOS"

    Canvas {
        id: spark
        width: Math.round(logo.size * 0.34); height: width
        x: logo.size * 0.66; y: logo.size * 0.38
        readonly property color tint: Theme.accent
        onTintChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), r = width / 2, k = r * 0.16
            c.reset()
            c.moveTo(r, 0)
            c.quadraticCurveTo(r + k, r - k, width, r)
            c.quadraticCurveTo(r + k, r + k, r, height)
            c.quadraticCurveTo(r - k, r + k, 0, r)
            c.quadraticCurveTo(r - k, r - k, r, 0)
            const fill = c.createLinearGradient(0, height, width, 0)
            fill.addColorStop(0, tint)
            fill.addColorStop(1, "white")
            c.fillStyle = fill
            c.fill()
        }
    }
    Text {
        x: logo.size * 0.06; width: logo.size * 0.58; height: logo.size
        text: "B"; textFormat: Text.PlainText
        color: "white"
        font.family: face.name; font.pixelSize: Math.round(logo.size * 1.12)
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
    }
}
