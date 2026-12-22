import QtQuick

// El logo de BeyondOS: la B del arranque con una chispa de cuatro puntas encima.
Item {
    id: logo
    property real size: 32
    FontLoader { id: face; source: "../assets/fonts/boot/Outfit-BeyondBoot.ttf" }
    width: size; height: size
    Accessible.name: "BeyondOS"

    Canvas {
        id: spark
        width: Math.round(logo.size * 0.36); height: width
        anchors.horizontalCenter: parent.horizontalCenter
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
        // La caja de la letra deja aire arriba; así queda justo bajo la chispa.
        anchors.horizontalCenter: parent.horizontalCenter
        y: logo.size * 0.2
        height: logo.size * 0.82
        text: "B"; textFormat: Text.PlainText
        color: "white"
        font.family: face.name; font.pixelSize: Math.round(logo.size * 0.82)
        verticalAlignment: Text.AlignVCenter
    }
}
