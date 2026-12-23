import QtQuick

GlassCard {
    id: icon
    required property var app
    property date now: new Date()
    width: 64; height: width
    readonly property bool round: Theme.options.roundIcons
    radius: width * (round ? 0.5 : 0.29)
    property int appearance: Theme.options.iconStyle
    readonly property bool crystal: appearance === 1
    readonly property bool night: appearance === 2
    readonly property bool clear: appearance === 3
    readonly property bool dark: appearance === 4
    property color topColor: app.top
    property color bottomColor: app.bottom
    adaptTint: false
    // 0 = dark wallpaper behind the tile, 1 = bright: the glass lightens and the glyph darkens (crystal style only).
    readonly property real backLuma: { const t = x + y + width; return Theme.lumaAt(icon) }
    readonly property real bright: crystal && backLuma >= 0 ? Math.max(0, Math.min(1, (backLuma * 0.67 - 0.55) / 0.3)) : 0
    readonly property color glyphInk: bright > 0.6 ? "#1c1f26" : "white"
    // Solo cristal y transparente se compensan sobre fondo oscuro; el estilo normal va siempre claro.
    // Sin muestra de brillo (aún no calculada) en tema oscuro se asume fondo oscuro, en vez de no hacer nada.
    readonly property real lumaNow: backLuma >= 0 ? backLuma : (Theme.light ? -1 : 0.3)
    readonly property real dim: (crystal || clear) && lumaNow >= 0 ? Math.max(0, Math.min(1, (0.62 - lumaNow) / 0.3)) : 0
    function shade(c, alpha) {
        const f = 1 - 0.6 * dim * Math.max(0, Math.min(1, (c.hslLightness - 0.4) / 0.5))
        return Qt.rgba(c.r * f, c.g * f, c.b * f, alpha)
    }
    function veil(from, to) { return Qt.rgba(from.r + (to.r - from.r) * bright, from.g + (to.g - from.g) * bright,
                                             from.b + (to.b - from.b) * bright, from.a + (to.a - from.a) * bright) }
    tint: clear ? "#12ffffff" : dark ? "#f2181818" : crystal ? veil(Qt.color("#4a000000"), Qt.color("#30ffffff")) : night ? "#fc242424" : shade(topColor, 0.76)
    tintEnd: clear ? "#2effffff" : dark ? "#ff0b0b0b" : crystal ? veil(Qt.color("#80000000"), Qt.color("#4dffffff")) : night ? "#ff060606" : shade(bottomColor, 0.86)
    highlight: clear ? 1.15 : dark ? 0.3 : crystal ? 1.06 : night ? 0.43 : 0.64
    refraction: clear ? 1.6 : crystal ? 1.32 : 0.92
    Accessible.name: app.name
    // Cristal / transparente: el vidrio deja pasar el fondo y se ve lechoso; una base oscura lo compensa.
    Rectangle {
        anchors.fill: parent; radius: icon.radius
        color: "#0c1016"; opacity: 0.5 * icon.dim
        visible: (icon.crystal || icon.clear) && icon.dim > 0
    }
    Loader {
        width: 64; height: 64
        anchors.centerIn: parent
        scale: icon.width / 64 * (icon.night ? 0.95 : 1)
        sourceComponent: {
            if ((icon.crystal || icon.clear || icon.dark || icon.round) && icon.app.key !== "clock" && icon.app.key !== "calendar") return symbol
            switch (icon.app.key) {
            case "tiktok": return tiktok
            case "clock": return dial
            case "calendar": return calendar
            default: return drawing
            }
        }
    }
    Component {
        id: drawing
        Image {
            source: "../assets/launcher/" + icon.app.key + ".svg"
            sourceSize: Qt.size(192, 192)
            smooth: true; mipmap: true
            // El SVG es opaco y tapa el tinte del cristal: sobre fondo oscuro se oscurece encima.
            Rectangle {
                anchors.fill: parent
                radius: icon.radius * 64 / icon.width
                color: "#0c1016"; opacity: 0.62 * icon.dim
                visible: icon.dim > 0
            }
        }
    }
    Component {
        id: tiktok
        Item {
            Glyph { x: 9; y: 9; width: 42; symbol: icon.app.glyph; ink: "#26f4ee" }
            Glyph { x: 13; y: 13; width: 42; symbol: icon.app.glyph; ink: "#fe2c55" }
            Glyph { x: 11; y: 11; width: 42; symbol: icon.app.glyph; ink: icon.glyphInk }
        }
    }
    Component {
        id: symbol
        Item {
            Glyph {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 1.5
                width: 39; symbol: icon.app.glyph; ink: "#45000000"
            }
            Glyph {
                anchors.centerIn: parent; width: 39; symbol: icon.app.glyph
                ink: icon.dark ? Qt.lighter(icon.topColor, 1.3) : (icon.round && !icon.crystal && !icon.clear && !icon.night && icon.topColor.hslLightness > 0.9) ? "#2a2f3a" : icon.glyphInk
            }
        }
    }
    Component {
        id: dial
        Item {
            Repeater {
                model: 12
                Item {
                    required property int index
                    anchors.fill: parent
                    rotation: index * 30
                    Rectangle { x: 31; y: 6; width: 2; height: index % 3 === 0 ? 6 : 3; radius: 1; opacity: 0.85 }
                }
            }
            Rectangle {
                x: 30; y: 18; width: 4; height: 14; radius: 2; transformOrigin: Item.Bottom
                rotation: icon.now.getHours() * 30 + icon.now.getMinutes() / 2
            }
            Rectangle {
                x: 30.5; y: 12; width: 3; height: 20; radius: 2; transformOrigin: Item.Bottom
                rotation: icon.now.getMinutes() * 6
            }
            Rectangle { x: 31; y: 9; width: 2; height: 23; color: "#ff755b"; transformOrigin: Item.Bottom; rotation: icon.now.getSeconds() * 6 }
            Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#ff7855" }
        }
    }
    Component {
        id: calendar
        Item {
            Label {
                y: 5; anchors.horizontalCenter: parent.horizontalCenter
                text: icon.now.toLocaleDateString(Theme.locale, "ddd").replace(".", "").toUpperCase()
                color: icon.appearance ? Theme.accent : "#ee3b56"; font.pixelSize: 12; font.weight: Font.DemiBold
                style: icon.clear ? Text.Raised : Text.Normal; styleColor: "#90000000"
            }
            Label { y: 16; anchors.horizontalCenter: parent.horizontalCenter; text: icon.now.getDate(); color: icon.appearance ? "white" : "#19293e"; font.pixelSize: 32; font.weight: Font.DemiBold; style: icon.clear ? Text.Raised : Text.Normal; styleColor: "#90000000" }
        }
    }
}
