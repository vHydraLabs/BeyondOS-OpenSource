import QtQuick
import "../BeyondUI"
import "Catalog.js" as Catalog

ElasticView {
    id: view
    signal restore()
    contentHeight: stack.implicitHeight + 20
    property var palette: []
    readonly property string wallpaper: Theme.options.wallpaper
    onWallpaperChanged: if (visible) device.requestPalette(wallpaper)
    onVisibleChanged: if (visible) device.requestPalette(wallpaper)
    Component.onCompleted: if (visible) device.requestPalette(wallpaper)
    Connections {
        target: device
        function onPaletteReady(url, colors) { if (url === view.wallpaper) view.palette = colors }
    }
    component Caption: Label {
        x: 7; font.pixelSize: 15; font.weight: Font.DemiBold; color: Theme.secondary
    }
    Column {
        id: stack
        x: 17; width: parent.width - 34; spacing: 16
        Caption { text: Theme.tr("Tema") }
        Segments {
            width: parent.width; options: ["Claro", "Oscuro", "Automático"]
            selected: ({light:0, dark:1, auto:2})[Theme.options.theme] ?? 1
            onPicked: index => Theme.configure({theme:["light","dark","auto"][index]})
        }
        Caption { text: Theme.tr("Idioma") }
        Segments {
            width: parent.width; options: ["Español", "English", "Português", "Français", "Deutsch"]
            selected: Math.max(0, ["es","en","pt","fr","de"].indexOf(Theme.options.lang))
            onPicked: index => Theme.configure({lang:["es","en","pt","fr","de"][index]})
        }
        Flow {
            width: parent.width; spacing: 13
            Repeater {
                model: [["Ondas","../wallpaper.jpg"],["Lago","../assets/wallpapers/lago.jpg"]]
                GlassCard {
                    required property var modelData
                    required property int index
                    readonly property string url: index ? Qt.resolvedUrl(modelData[1]).toString() : ""
                    readonly property bool chosen: view.wallpaper === url
                    width: (stack.width - 13) / 2; height: 158
                    interactive: true
                    radius: 26; shadow: false; highlight: chosen ? 0.34 : 0.08
                    onClicked: Theme.configure({wallpaper:url, adaptive:false})
                    Image {
                        x: 17; y: 15; width: parent.width - 34; height: 91
                        clip: true; asynchronous: true; sourceSize: Qt.size(340,420)
                        fillMode: Image.PreserveAspectCrop; source: parent.modelData[1]
                    }
                    Label {
                        x: 16; y: 116; width: parent.width - 54; font.weight: Font.Medium
                        font.pixelSize: 15; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11
                        text: Theme.tr(parent.modelData[0])
                    }
                    Glyph {
                        x: parent.width - 37; y: 116; width: 21; visible: parent.chosen
                        symbol: "check-circle"; ink: Theme.accent
                    }
                }
            }
        }
        GlassCard {
            width: parent.width; height: 119
            Label { x: 18; y: 16; text: Theme.tr("Colores del fondo"); font.weight: Font.Medium; font.pixelSize: 16 }
            Row {
                x: 18; y: 56; width: parent.width - 36; spacing: (width - 6 * dot) / 5
                readonly property real dot: Math.min(44, width / 7.1)
                Repeater {
                    model: view.palette.concat(["#85d0ff","#88e1bd","#d2b7ff"])
                    GlassButton {
                        required property string modelData
                        width: parent.dot; height: width; tint: modelData
                        symbol: Theme.options.accent === modelData ? "check" : ""; ink: "#19191c"
                        onClicked: Theme.configure({accent:modelData, autoAccent:false})
                    }
                }
            }
        }
        GroupCard {
            ActionRow {
                title: Theme.tr("Bloquear diseño del inicio"); symbol: "lock-simple"; ink: "#ffb86b"
                toggle: true; checked: Theme.options.layoutLocked
                onClicked: Theme.configure({layoutLocked:!checked})
            }
            ActionRow {
                title: Theme.tr("Iconos redondos"); symbol: "circle"; ink: "#8ec5ff"
                toggle: true; checked: Theme.options.roundIcons
                onClicked: Theme.configure({roundIcons:!checked})
            }
            ActionRow {
                title: Theme.tr("Color automático según el fondo"); symbol: "palette"; ink: "#ffa257"
                toggle: true; checked: Theme.options.autoAccent
                onClicked: { const on = !checked; Theme.configure({autoAccent:on}); if (on) device.requestPalette(Theme.options.wallpaper) }
            }
            ActionRow {
                title: Theme.tr("Luz y clima adaptativos"); symbol: "cloud-sun"; ink: "#90c9ff"
                toggle: true; checked: Theme.options.adaptive
                onClicked: Theme.configure({adaptive:!checked})
            }
            ActionRow {
                title: Theme.tr("Modo exterior"); symbol: "sun"; ink: "#ffce60"
                toggle: true; checked: Theme.options.outdoor
                onClicked: Theme.configure({outdoor:!checked})
            }
            ActionRow {
                title: Theme.tr("Pantalla siempre activa"); symbol: "moon-stars"; ink: "#b8acff"
                toggle: true; checked: Theme.options.aod
                onClicked: Theme.configure({aod:!checked})
            }
            ActionRow {
                title: Theme.tr("Carpetas por color"); symbol: "squares-four"; ink: "#76dfb2"
                toggle: true; checked: Theme.options.folders
                onClicked: Theme.configure({folders:!checked})
            }
        }
        Caption { text: Theme.tr("Liquid Glass y movimiento") }
        ControlsSlider {
            id: clarity
            width: parent.width; symbol: "drop"; label: Theme.tr("Transparencia del cristal")
            value: Theme.options.glassClarity; displayValue: Math.round(preview * 100) + " %"
            onMoved: fraction => Theme.configure({glassClarity:Math.round(fraction * 100) / 100})
        }
        ControlsSlider {
            id: springy
            width: parent.width; symbol: "arrows-out"; label: Theme.tr("Elasticidad al tocar")
            value: Theme.options.bounce; displayValue: Math.round(preview * 100) + " %"
            onMoved: fraction => Theme.configure({bounce:Math.round(fraction * 100) / 100})
        }
        GroupCard {
            ActionRow {
                title: Theme.tr("Reducir movimiento"); symbol: "wind"; ink: "#8ec5ff"
                toggle: true; checked: Theme.options.reduceMotion
                onClicked: Theme.configure({reduceMotion:!checked})
            }
            ActionRow {
                title: Theme.tr("Reducir brillos"); symbol: "sun"; ink: "#ffce60"
                toggle: true; checked: Theme.options.reduceBright
                onClicked: Theme.configure({reduceBright:!checked})
            }
            ActionRow {
                title: Theme.tr("Restablecer cristal y movimiento"); symbol: "arrow-counter-clockwise"; ink: "#76dfb2"
                onClicked: Theme.configure({glassClarity:0.5, bounce:0.5, reduceMotion:false, reduceBright:false})
            }
        }
        Caption { text: Theme.tr("Pantalla de inicio") }
        Segments {
            width: parent.width; options: ["Color","Cristal","Noche","Transparente","Oscuro"]
            selected: Theme.options.iconStyle
            onPicked: index => Theme.configure({iconStyle:index})
        }
        Row {
            height: 123; anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
            Repeater {
                model: Catalog.apps.slice(0, 3)
                Column {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(96, (stack.width - 28) / 3); spacing: 5
                    SquircleIcon { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(parent.width, pixels.amount); app: parent.modelData }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; visible: Theme.options.showIconLabels; font.pixelSize: 12; text: Theme.tr(parent.modelData.name) }
                }
            }
        }
        ControlsSlider {
            id: pixels
            readonly property int amount: Math.round(36 + 60 * preview)
            width: parent.width; symbol: "grid-four"; label: Theme.tr("Tamaño de iconos")
            value: (Theme.iconPixels - 36) / 60; displayValue: amount + " px"
            onMoved: fraction => Theme.configure({iconPixels:Math.round(36 + fraction * 60)})
        }
        GroupCard {
            ActionRow {
                title: Theme.tr("Mostrar nombres"); symbol: "squares-four"; ink: Theme.accent
                toggle: true; checked: Theme.options.showIconLabels
                onClicked: Theme.configure({showIconLabels:!checked})
            }
            ActionRow {
                title: Theme.tr("Restablecer orden de las apps"); symbol: "grid-four"; trailing: ""
                onClicked: Theme.configure({homeOrder:[]})
            }
            ActionRow {
                title: Theme.tr("Tamaño automático"); symbol: "arrow-counter-clockwise"; ink: "#76dfb2"
                onClicked: Theme.configure({iconPixels:0, iconSize:1})
            }
        }
        Caption { text: Theme.tr("Dock") }
        DockSurface {
            width: parent.width; height: 78
            rounding: corners.amount
            Row {
                width: parent.width - 18; anchors.centerIn: parent
                Repeater {
                    model: Catalog.ordered(Theme.options.homeOrder).slice(-4)
                    Item {
                        required property var modelData
                        width: parent.width / 4; height: 64
                        SquircleIcon {
                            anchors.centerIn: parent; shadow: false
                            width: Math.min(Theme.iconPixels, parent.width - 10, 60)
                            app: parent.modelData
                        }
                    }
                }
            }
        }
        ControlsSlider {
            id: corners
            readonly property int amount: Math.round(8 + preview * 40)
            width: parent.width; symbol: "square-half-bottom"; label: Theme.tr("Esquinas del dock")
            value: Math.min(1, (Theme.options.dockRadius - 8) / 40); displayValue: amount + " px"
            onMoved: fraction => Theme.configure({dockRadius:Math.round(8 + fraction * 40)})
        }
        Caption { text: Theme.tr("Widget junto al calendario") }
        Segments {
            width: parent.width; options: ["Clima","Tareas","Música"]
            selected: Theme.options.exchange ? -1 : Theme.options.widget
            onPicked: index => Theme.configure({widget:index, exchange:0})
        }
        Caption { text: Theme.tr("Widget de divisas") }
        Segments {
            width: parent.width; options: ["Oculto","2 × 2","4 × 2"]
            selected: Theme.options.exchange
            onPicked: index => Theme.configure({exchange:index})
        }
        GroupCard {
            ActionRow { title: Theme.tr("Elegir en Galería"); symbol: "image"; ink: "#f8adcd"; onClicked: Theme.shell.openApp("gallery") }
            ActionRow { title: Theme.tr("Configuraciones anteriores"); symbol: "clock-counter-clockwise"; onClicked: view.restore() }
        }
    }
}
