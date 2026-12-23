import QtQuick
import QtQuick.Window
import "../BeyondUI"

// ColorOS-style "About phone": soft pastel gradient, big version mark, device + storage cards, spec rows.
GlassSheet {
    id: about
    property var info: ({})
    signal betaRequested()
    property int taps: 0
    Timer { id: tapReset; interval: 1500; onTriggered: about.taps = 0 }
    full: true
    headerLens: false   // wallpaper sits in panelBackground, so the header lens would capture nothing (black band in dark mode)
    onOpenedChanged: if (opened) backend.refreshUsage()
    title: Theme.tr("Acerca de")
    readonly property bool light: Theme.light
    readonly property var rows: {
        const i = info, out = []
        function add(name, value) { if (value !== undefined && value !== null && String(value).length) out.push([name, String(value)]) }
        add(Theme.tr("Procesador"), i.cpu)
        add(Theme.tr("Núcleos"), i.cores ? i.cores + (i.threads && i.threads !== i.cores ? " · " + i.threads + " " + Theme.tr("hilos") : "") : "")
        add("GPU", i.gpu)
        add(Theme.tr("Memoria RAM"), i.total ? i.total.toFixed(1) + " GB" : "")
        add(Theme.tr("Pantalla"), Screen.width + " × " + Screen.height)
        add(Theme.tr("Batería"), (Theme.shell.bat || "") + (i.batteryHealth ? " · " + Theme.tr("salud") + " " + i.batteryHealth : ""))
        add(Theme.tr("Sistema"), i.os)
        add("Kernel", i.kernel ? i.kernel + (i.arch ? " · " + i.arch : "") : "")
        add(Theme.tr("Equipo"), i.host)
        add("BIOS", i.bios)
        add(Theme.tr("Tiempo encendido"), i.uptime ? uptime(i.uptime) : "")
        add(Theme.tr("Versión de Qt"), i.qt)
        add(Theme.tr("Almacenamiento total"), total ? total.toFixed(0) + " GB" : "")
        add(Theme.tr("Libre"), free ? free.toFixed(1) + " GB" : "")
        return out
    }
    readonly property string deviceName: info.model || "BeyondOS"
    readonly property real total: info.capacity || 0
    readonly property real free: info.space || 0
    readonly property real used: Math.max(0, total - free)
    readonly property string version: Qt.application.version || "1.0"
    readonly property string shortVersion: String(version).split("-")[0] || "1.0"
    readonly property string major: String(version).split(".")[0] || "1"

    readonly property color card: light ? "#d9ffffff" : "#8c0a0d14"
    function uptime(sec) {
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
        return (d ? d + " d " : "") + (h || d ? h + " h " : "") + m + Theme.tr(" min")
    }
    // The real wallpaper, edge to edge, with a soft veil so text stays readable.
    panelBackground: [
        Item {
            id: hero
            // Header-only backdrop: ends just below the "Ver novedades" button.
            readonly property real cut: 340
            // Bleeds 36 px above the page so the status bar sits over the picture, not a solid block.
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: -36 }
            height: cut + 36
            Image {
                id: paper
                anchors.fill: parent
                source: Qt.resolvedUrl("../assets/wallpapers/lago.jpg")   // "Lago"
                fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true
                sourceSize.width: 900
                onStatusChanged: if (status === Image.Ready) Qt.callLater(frost.refresh)
            }
            // Whole-page blur of the wallpaper, using the shell's own two-pass blur.
            GlassTexture { id: frost; scene: paper; reduction: 3 }
            GlassCard {
                anchors.fill: parent
                source: frost; sampleArea: Qt.vector4d(0, 0, 1, 1)
                radius: 0; refraction: 0; highlight: 0; shadow: false; adaptTint: false
                tint: about.light ? "#08ffffff" : "#26000000"
            }
        },
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: -36 }
            height: 376
            gradient: Gradient {
                GradientStop { position: 0; color: about.light ? "#10ffffff" : "#33000000" }
                GradientStop { position: 0.45; color: about.light ? "#26ffffff" : "#66000000" }
                GradientStop { position: 1; color: about.light ? "#66f2f3f7" : "#c0000000" }
            }
        },
        // Clean fade from the blurred header into the theme's base background.
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 340 - 110 }
            height: 112
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0) }
                GradientStop { position: 1; color: Theme.background }
            }
        }
    ]

    ElasticView {
        id: scroller
        anchors.fill: parent
        softEdges: true
        // Keep the frosted edge blur, but without the opaque theme-grey tint that made it a whitish block.
        Binding { target: scroller.edges; property: "surface"; value: "transparent" }
        contentHeight: column.implicitHeight + 40
        Column {
            id: column
            x: 14; width: parent.width - 28; spacing: 12
            // Hero
            Item {
                width: parent.width; height: 262
                Label {
                    id: digits
                    x: 0; y: 6; width: parent.width; height: 150
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: about.shortVersion
                    fontSizeMode: Text.Fit; minimumPixelSize: 48
                    font { pixelSize: 132; weight: Font.Bold; letterSpacing: -4 }
                    color: about.light ? "#15161a" : "#ffffff"; opacity: about.light ? 0.55 : 0.7
                    style: Text.Raised; styleColor: "#30000000"
                }
                Label {
                    x: 0; y: 160; width: parent.width; height: 38
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: "beyondOS"
                    font { pixelSize: 30; weight: Font.DemiBold; letterSpacing: -1 }
                    color: about.light ? "#15161a" : "#ffffff"
                }
                GlassButton {
                    x: (parent.width - width) / 2; y: 208
                    width: Math.min(parent.width - 40, 320); height: 52
                    label: Theme.tr("Ver novedades")
                    // Fixed iOS blue: solid, never tinted by what is behind it.
                    tint: "#007AFF"; adaptTint: false; ink: "white"; refraction: 0; highlight: 0.2; shadow: false
                    onClicked: Theme.shell.notify(Theme.tr("Sistema") + " · v" + about.version)
                }
            }
            // Device + storage
            Row {
                width: parent.width; spacing: 12
                Rectangle {
                    width: (parent.width - 12) * 0.5; height: 122; radius: 28
                    color: about.card
                    Glyph { x: 18; y: 18; width: 28; symbol: "device-mobile" ; ink: Theme.text }
                    Column {
                        x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 16; width: parent.width - 30; spacing: 2
                        Label { width: parent.width; text: Theme.tr("Nombre del dispositivo"); font.pixelSize: 12; color: Theme.secondary
                            elide: Text.ElideRight }
                        Label { width: parent.width; text: about.deviceName; font { pixelSize: 15; weight: Font.DemiBold } }
                    }
                }
                Rectangle {
                    width: (parent.width - 12) * 0.5; height: 122; radius: 28
                    color: about.card
                    TapHandler {
                        onTapped: {
                            tapReset.restart()
                            if (++about.taps === 4) { about.taps = 0; about.betaRequested() }
                        }
                    }
                    // Segmented usage bar
                    Rectangle {
                        x: 16; y: 20; width: parent.width - 32; height: 10; radius: 5
                        color: about.light ? "#e4e6ec" : "#3a3a40"; clip: true
                        Row {
                            height: parent.height
                            Repeater {
                                model: [["#7b61ff", 0.3], ["#37c2ff", 0.22], ["#34d17c", 0.22], ["#ffb23e", 0.16], ["#ff5d73", 0.10]]
                                Rectangle {
                                    required property var modelData
                                    height: parent.height
                                    width: (parent.parent.width) * Math.min(1, about.total > 0 ? about.used / about.total : 0) * modelData[1]
                                    color: modelData[0]
                                }
                            }
                        }
                    }
                    Column {
                        x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 16; width: parent.width - 28; spacing: 2
                        Label { width: parent.width; text: Theme.tr("Almacenamiento"); font.pixelSize: 12; color: Theme.secondary }
                        Label {
                            width: parent.width; font { pixelSize: 15; weight: Font.DemiBold }
                            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11
                            text: Math.round(about.used) + " GB / " + Math.round(about.total) + " GB"
                        }
                    }
                }
            }
            // Spec list
            Rectangle {
                width: parent.width; height: specs.implicitHeight + 8; radius: 28
                color: about.card
                Column {
                    id: specs
                    y: 4; width: parent.width
                    Repeater {
                        model: about.rows
                        Item {
                            required property int index
                            required property var modelData
                            width: specs.width; height: 58
                            Label { x: 20; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[0]; font.pixelSize: 16 }
                            Label {
                                anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                                width: parent.width * 0.52; horizontalAlignment: Text.AlignRight
                                text: parent.modelData[1]; color: Theme.secondary; font.pixelSize: 14
                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            }
                            Rectangle {
                                visible: index < about.rows.length - 1
                                x: 20; width: parent.width - 40; height: 1; anchors.bottom: parent.bottom
                                color: Theme.divider
                            }
                        }
                    }
                }
            }
        }
    }
}
