import QtQuick
import "BeyondUI"

Item {
    id: home
    required property var shell
    readonly property date now: shell.clock.now
    readonly property real unit: Math.min(1.1, height / 178)
    component Widget: GlassCard {
        source: Theme.texture
        readonly property real pad: Math.max(11, Math.min(17, width * 0.086))
        y: 0
        width: (home.width - 14) / 2
        height: home.height
        radius: Math.min(27, height * 0.18)
        interactive: true
        tint: "#50000000"; tintEnd: "#79000000"
        highlight: 0.93; refraction: 1.32
    }
    Widget {
        id: calendar
        x: 0
        visible: Theme.options.exchange !== 2
        readonly property int first: (new Date(home.now.getFullYear(), home.now.getMonth(), 1).getDay() + 6) % 7
        readonly property int days: new Date(home.now.getFullYear(), home.now.getMonth() + 1, 0).getDate()
        readonly property int weeks: Math.ceil((first + days) / 7)
        readonly property real headerSize: Math.round(height * 0.215)
        readonly property real row: (height - headerSize - 13) / (weeks + 1)
        onClicked: home.shell.openApp("calendar", mapToItem(home.shell.contentItem, width/2, height/2))
        Label {
            x: calendar.pad; y: 3; height: calendar.headerSize
            width: parent.width - x * 2; font.pixelSize: Math.max(13, 16 * home.unit)
            font.capitalization: Font.Capitalize; font.weight: Font.DemiBold
            text: home.now.toLocaleDateString(Theme.locale, "MMMM")
        }
        Grid {
            x: calendar.pad - 4; y: calendar.headerSize + 2; columns: 7
            Repeater {
                model: (calendar.weeks + 1) * 7
                Item {
                    required property int index
                    readonly property int day: index - 6 - calendar.first
                    readonly property bool today: day === home.now.getDate()
                    width: (calendar.width - 2 * (calendar.pad - 4)) / 7
                    height: calendar.row
                    Rectangle {
                        anchors.centerIn: parent; visible: parent.today
                        width: Math.min(parent.width, parent.height); height: width; radius: width / 2
                        color: "#ffe3a4"
                    }
                    Label {
                        anchors.centerIn: parent
                        font.pixelSize: Math.max(8, Math.round(Math.min(13, calendar.row * 0.70, parent.width * 0.65)))
                        font.weight: index < 7 || parent.today ? Font.Bold : Font.Medium
                        color: parent.today ? "#332417" : index < 7 ? "#dcffffff" : "white"
                        text: index < 7 ? "LMXJVSD"[index] : parent.day > 0 && parent.day <= calendar.days ? parent.day : ""
                    }
                }
            }
        }
    }
    Widget {
        id: forecast
        x: parent.width / 2 + 7
        visible: Theme.options.exchange === 0 && Theme.options.widget === 0
        readonly property bool available: home.shell.wx.temp !== undefined
        readonly property var today: home.shell.wx.days && home.shell.wx.days[0]
        tint: "#55000000"; tintEnd: "#79000000"
        onClicked: home.shell.openApp("weather", mapToItem(home.shell.contentItem, width/2, height/2))
        Label {
            x: forecast.pad; y: 3; height: calendar.headerSize
            width: parent.width - x * 2; font.pixelSize: Math.max(13, 16 * home.unit)
            font.weight: Font.DemiBold; text: home.shell.wx.city || Theme.tr("Clima")
        }
        Label {
            x: forecast.pad - 2; y: parent.height * 0.21
            height: parent.height * 0.41; width: sky.x - x - 3
            text: forecast.available ? home.shell.wx.temp + "°" : "–°"
            font.pixelSize: 55 * home.unit; font.weight: Font.Medium; font.letterSpacing: -2
            minimumPixelSize: 18; fontSizeMode: Text.Fit
        }
        Item {
            id: sky
            readonly property string kind: Theme.weatherIcon(home.shell.wx.code)
            width: Math.min(parent.height * 0.43, parent.width * 0.38); height: width
            x: parent.width - forecast.pad - width + 5; y: parent.height * 0.408 - width / 2
            Image {
                anchors.fill: parent
                source: "assets/launcher/weather.svg"; sourceSize: Qt.size(150,150)
                visible: sky.kind === "cloud-sun" && forecast.available
            }
            Rectangle {
                visible: sky.kind === "sun" && forecast.available
                anchors.centerIn: parent; height: width; width: parent.width * 0.65; radius: width/2
                gradient: Gradient {
                    GradientStop { position: 0; color: "#fff89e" }
                    GradientStop { position: 1; color: "#ffae22" }
                }
                Rectangle {
                    anchors.centerIn: parent; width: parent.width * 1.24; height: width; radius: width/2
                    color: "#33ffe489"; border.color: "#44ffe489"
                }
            }
            Glyph {
                visible: !forecast.available || (sky.kind !== "sun" && sky.kind !== "cloud-sun")
                anchors.centerIn: parent; width: parent.width * 0.75
                symbol: sky.kind; ink: "white"
            }
        }
        Label {
            x: forecast.pad; y: parent.height * 0.60; width: parent.width - 2 * x
            height: parent.height * 0.19; font.pixelSize: Math.max(12,15 * home.unit)
            fontSizeMode: Text.Fit; minimumPixelSize: 10; font.weight: Font.DemiBold
            wrapMode: Text.WordWrap; maximumLineCount: 2
            text: home.shell.wx.text || Theme.tr("Sin conexión")
        }
        Label {
            x: forecast.pad; y: parent.height * 0.79; width: parent.width - 2 * x
            font.pixelSize: Math.max(10,12 * home.unit); color: "#d5ffffff"
            text: forecast.today ? Theme.tr("Máx. ") + forecast.today.max + Theme.tr("°   Mín. ") + forecast.today.min + "°" : Theme.tr("Abrir Clima")
        }
    }

    Widget {
        id: tasks
        x: parent.width / 2 + 7
        visible: !Theme.options.exchange && Theme.options.widget === 1
        readonly property var pending: home.shell.agenda.filter(task => !task.done)
        onClicked: home.shell.openApp("tasks", mapToItem(home.shell.contentItem, width/2, height/2))
        Label { x: tasks.pad; y: 3; height: calendar.headerSize; font.weight: Font.DemiBold; text: Theme.tr("Tareas") }
        Label {
            anchors.right: parent.right; anchors.rightMargin: tasks.pad; y: 3; height: calendar.headerSize
            text: tasks.pending.length; color: "#a6ffdc"; font.weight: Font.DemiBold
        }
        Column {
            x: tasks.pad; y: calendar.headerSize + 2; width: parent.width - 2 * x
            Repeater {
                model: tasks.pending.slice(0,3)
                Item {
                    required property var modelData
                    height: (tasks.height - calendar.headerSize - 11) / 3; width: parent.width
                    Rectangle {
                        width: 13; height: width; anchors.verticalCenter: parent.verticalCenter
                        radius: 7; color: "transparent"; border.color: "#abffde"; border.width: 1.5
                    }
                    Label {
                        x: 20; width: parent.width - x; height: parent.height
                        text: modelData.text; font.pixelSize: 13
                    }
                }
            }
        }
        Column {
            visible: !tasks.pending.length; spacing: 4
            x: tasks.pad; y: parent.height * 0.34; width: parent.width - 2 * x
            Glyph { symbol: "check-circle"; width: Math.min(33, tasks.height * 0.26); ink: "#affcdc" }
            Label { width: parent.width; text: Theme.tr("Todo al día"); font.weight: Font.DemiBold; font.pixelSize: 15 }
        }
    }
    Widget {
        id: audio
        x: parent.width / 2 + 7
        visible: !Theme.options.exchange && Theme.options.widget === 2
        readonly property var player: home.shell.player
        interactive: false
        tint: "#70470b1b"; tintEnd: "#95000000"
        Item {
            x: audio.pad; width: parent.width - 2 * x; y: 12; height: parent.height - 64
            Image {
                source: "assets/launcher/music.svg"; sourceSize: Qt.size(160,160)
                width: Math.min(48, parent.height * 0.63); height: width; x: -4
            }
            Label {
                width: parent.width; anchors.bottom: parent.bottom
                font.pixelSize: 14; font.weight: Font.DemiBold
                text: audio.player.hasSession ? audio.player.title : Theme.tr("Música")
            }
            TapHandler { onTapped: home.shell.openApp("music") }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 54
            Repeater {
                model: ["skip-back", audio.player.playing ? "pause" : "play", "skip-forward"]
                GlassButton {
                    required property int index
                    required property string modelData
                    width: Math.min(48, (audio.width - 18)/3); height: 46; symbol: modelData
                    clearGlass: true; tint: index === 1 ? "#22ffffff" : "transparent"; highlight: index === 1 ? 0.36 : 0
                    iconSize: index === 1 ? 23 : 19
                    onClicked: {
                        if (!audio.player.hasSession && !audio.player.tracks.length) home.shell.openApp("music")
                        else if (index === 1) audio.player.toggle()
                        else audio.player.skip(index - 1)
                    }
                }
            }
        }
    }

    Widget {
        id: exchange
        visible: Theme.options.exchange > 0
        x: Theme.options.exchange === 1 ? home.width / 2 + 7 : 0
        width: Theme.options.exchange === 1 ? (home.width - 14) / 2 : home.width
        onClicked: home.shell.openApp("calc", mapToItem(home.shell.contentItem, width/2, height/2), {mode:2})
        Column {
            x: exchange.pad; width: parent.width - 2 * x; anchors.verticalCenter: parent.verticalCenter; spacing: 9 * home.unit
            Label { width: parent.width; text: "1 " + Theme.pair[0] + "  →  " + Theme.pair[1]; font.weight: Font.DemiBold }
            Label {
                width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 14
                font.pixelSize: Math.min(44, exchange.height * 0.29); font.weight: Font.Medium
                text: Theme.exchange("1",home.shell.rates.values)
            }
            Label {
                width: parent.width; font.pixelSize: 12; color: "#d5ffffff"
                text: home.shell.rates.updated ? Theme.tr("Coinbase · ") + Qt.formatTime(new Date(home.shell.rates.updated), "HH:mm") : Theme.tr("Sin cotización")
            }
        }
    }

}
