import QtQuick
import "../BeyondUI"

AppPage {
    id: weather
    title: Theme.tr("Clima"); action: "magnifying-glass"; glassTitle: true
    accent: Theme.options.autoAccent ? Theme.accent : "#80d8ff"
    offset: scroll.contentY + scroll.topMargin
    contentUnderHeader: true
    readonly property real scrolled: scroll.contentY + scroll.topMargin
    readonly property var dataNow: Theme.shell.wx
    // En PC: ahora mismo a la izquierda, el pronóstico a la derecha.
    readonly property bool wide: Theme.shell.desktopMode && width >= 640
    readonly property bool available: dataNow.temp !== undefined
    readonly property bool loading: Theme.shell.fetching
    readonly property string icon: Theme.weatherIcon(dataNow.code)
    readonly property bool animate: foreground && !search.opened && Theme.profile !== "economy"
    Binding { target: Theme; property: "forceDark"; value: true; when: weather.foreground }
    // Números y barras se dibujan al abrir y cada vez que llegan datos nuevos.
    property real draw: Motion.off ? 1 : 0
    NumberAnimation { id: drawRun; target: weather; property: "draw"; from: 0; to: 1; duration: Motion.ms(1400) }
    Component.onCompleted: if (!Motion.off) drawRun.restart()
    onDataNowChanged: if (!Motion.off) drawRun.restart()
    function counted(value) { return Math.round(value * (1 - Math.pow(1 - Math.min(1, draw * 1.3), 3))) }
    backdropBleed: 36; backdropBleedBottom: 30
    glassSource: blur; glassScene: sky
    backdrop: WeatherSky {
        id: sky
        anchors.fill: parent
        icon: weather.available ? weather.icon : "cloud"
        night: weather.dataNow.night === true
        running: weather.animate
        windKmh: parseFloat(weather.dataNow.wind) || 0
        windFrom: parseFloat(weather.dataNow.winddir)
    }
    onTriggered: {
        city.text = dataNow.query || ""
        search.show()
        city.input.forceActiveFocus()
    }
    function lookUp(query) {
        search.dismiss()
        Theme.shell.weather(query.trim())
    }

    // Real liquid glass: cards refract a blurred snapshot of the live sky behind them
    GlassTexture { id: blur; scene: sky; reduction: 3 }
    Timer {
        running: weather.animate; interval: 1000; repeat: true; triggeredOnStart: true
        onTriggered: blur.refresh()
    }
    function areaOf(card) {
        scroll.contentY                       // re-evaluate while scrolling
        const p = card.mapToItem(sky, 0, 0)
        return Qt.vector4d(p.x / sky.width, p.y / sky.height, card.width / sky.width, card.height / sky.height)
    }

    // The scroll-edge frost fades toward Theme.background (black); here it must fade into the sky
    Binding { target: scroll.edges; property: "surface"; value: "transparent" }
    Binding { target: scroll.edges; property: "opacity"; value: 0 }

    // Progressive blur: the live sky, blurred, shown through slices whose opacity falls off from the screen edge.
    // Plain Items + the default ShaderEffect (no custom shader), so it cannot silently render nothing.
    veil: Item {
        id: veilRoot
        anchors.fill: parent
        readonly property real topDepth: 210      // status bar + header + a soft tail over the content
        readonly property real bottomDepth: 120   // nav bar + soft tail
        function slice(t) { return t < 0.5 ? 1 : Math.pow(Math.max(0, 1 - (t - 0.5) / 0.5), 1.5) }
        Repeater {
            model: 24
            Item {
                id: topSlice
                required property int index
                y: index * veilRoot.topDepth / 24; width: veilRoot.width; height: veilRoot.topDepth / 24 + 0.6
                clip: true
                // appears as content starts to scroll under the header
                opacity: veilRoot.slice((index + 0.5) / 24) * Math.max(0, Math.min(1, weather.scrolled / 30))
                visible: opacity > 0.01
                ShaderEffect { y: -topSlice.y; width: veilRoot.width; height: veilRoot.height; property var source: blur }
                Rectangle { anchors.fill: parent; color: "#2a000000" }
            }
        }
        Repeater {
            model: 20
            Item {
                id: bottomSlice
                required property int index
                y: veilRoot.height - veilRoot.bottomDepth + index * veilRoot.bottomDepth / 20
                width: veilRoot.width; height: veilRoot.bottomDepth / 20 + 0.6
                clip: true
                opacity: veilRoot.slice(1 - (index + 0.5) / 20)
                ShaderEffect { y: -bottomSlice.y; width: veilRoot.width; height: veilRoot.height; property var source: blur }
                Rectangle { anchors.fill: parent; color: "#2a000000" }
            }
        }
    }

    // The scroll-edge frost fades toward Theme.background (black); here it must fade into the sky
    Binding { target: scroll.edges; property: "surface"; value: "transparent" }
    Binding { target: scroll.edges; property: "opacity"; value: 0 }

    ElasticView {
        id: scroll
        topMargin: 100           // header height at rest: content starts below it but scrolls under it
        Component.onCompleted: contentY = -topMargin
        anchors.fill: parent
        contentHeight: forecast.implicitHeight + 100   // room to scroll clear of the bottom blur
        Grid {
            id: forecast
            x: 16; width: parent.width - 32; spacing: 14
            columns: weather.wide ? 2 : 1
            readonly property real cell: weather.wide ? (width - spacing) / 2 : width
            Column {
            width: forecast.cell; spacing: 14
            GlassCard {
                id: hero
                source: blur; sampleArea: weather.areaOf(hero)
                width: parent.width; height: 248; radius: 38
                tint: "#40000000"
                tintEnd: "#59000000"
                refraction: 1.33
                Row {
                    x: 20; y: 21; spacing: 7
                    Glyph { width: 20; symbol: "map-pin"; anchors.verticalCenter: parent.verticalCenter }
                    Label {
                        width: hero.width - 118
                        text: weather.dataNow.city || Theme.tr("Mi ubicación")
                        font.pixelSize: 17; font.weight: Font.DemiBold
                    }
                }
                GlassButton {
                    anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
                    width: 40; height: 40; symbol: "arrow-clockwise"; iconSize: 19
                    enabled: !weather.loading
                    onClicked: Theme.shell.weather(weather.dataNow.query || "")
                }
                Label {
                    x: 18; y: 44; height: 116; width: parent.width * 0.54
                    font { pixelSize: 88; weight: Font.Light; letterSpacing: -4 }
                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 48
                    text: weather.available ? weather.counted(weather.dataNow.temp) + "°" : "—"
                }
                Item {
                    x: parent.width - width - 22; y: 65
                    width: 116; height: 98
                    Rectangle {
                        x: 38; y: 1; width: 68; height: width; radius: width / 2
                        visible: weather.icon === "cloud-sun" || weather.icon === "sun"
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#fff2ae" }
                            GradientStop { position: 1; color: "#ffb13e" }
                        }
                        SequentialAnimation on scale {
                            running: weather.animate && parent.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.95; to: 1.07; duration: 2250; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0.95; duration: 2250; easing.type: Easing.InOutSine }
                        }
                    }
                    Glyph {
                        width: 94; y: 10; symbol: weather.icon === "cloud-sun" ? "cloud" : weather.icon
                        visible: weather.icon !== "sun"
                        SequentialAnimation on x {
                            running: weather.animate
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: 14; duration: 2900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0; duration: 2900; easing.type: Easing.InOutSine }
                        }
                    }
                }
                Label {
                    x: 22; y: 166; width: parent.width - 44; font.pixelSize: 20; font.weight: Font.Medium
                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 13
                    text: weather.dataNow.text || (weather.loading ? Theme.tr("Actualizando…") : Theme.tr("Sin datos del tiempo"))
                }
                Label {
                    x: 22; y: 204; width: parent.width - 44; font.pixelSize: 14; color: Theme.secondary
                    text: weather.dataNow.feels !== undefined ? Theme.tr("Sensación térmica de ") + weather.dataNow.feels + "°" : ""
                }
            }
            Label {
                width: parent.width - 10; x: 5
                text: Theme.shell.weatherError
                visible: !!text; wrapMode: Text.Wrap; font.pixelSize: 14; color: Theme.danger
            }
            Flow {
                id: stats
                visible: weather.available
                width: parent.width; spacing: 10
                Repeater {
                    model: [["drop", "Humedad", weather.dataNow.humidity !== undefined ? weather.dataNow.humidity + " %" : ""],
                            ["wind", "Viento", weather.dataNow.wind !== undefined ? weather.dataNow.wind + " km/h" : ""],
                            ["sun", "Índice UV", weather.dataNow.uv]]
                    GlassCard {
                        id: stat
                        Appear { id: statIn; index: stat.index + 2; step: 110; distance: 90; duration: 620 }
                        opacity: statIn.opacity; scale: statIn.scale
                        transform: Translate { y: statIn.offset }
                        required property int index
                        required property var modelData
                        source: blur; sampleArea: weather.areaOf(stat)
                        width: index === 2 ? stats.width : (stats.width - 10) / 2; height: 84; radius: 42
                        Glyph { x: 20; width: 28; anchors.verticalCenter: parent.verticalCenter; symbol: stat.modelData[0]; ink: weather.accent }
                        Column {
                            x: 62; width: parent.width - 62 - 18; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                            Label {
                                width: parent.width; font.pixelSize: 12; color: Theme.secondary
                                text: Theme.tr(stat.modelData[1]); fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10
                            }
                            Label {
                                width: parent.width; font.pixelSize: 21; font.weight: Font.DemiBold
                                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12; text: stat.modelData[2] || "—"
                            }
                        }
                    }
                }
            }
            }
            Column {
            width: forecast.cell; spacing: 14
            GlassCard {
                id: week
                source: blur; sampleArea: weather.areaOf(week)
                width: parent.width; height: days.height + 34; visible: weather.available
                Column {
                    id: days
                    x: 18; y: 14; width: parent.width - 36; spacing: 3
                    Label { text: Theme.tr("Pronóstico"); height: 30; font.weight: Font.DemiBold }
                    Repeater {
                        model: weather.dataNow.days || []
                        Item {
                            required property int index
                            required property var modelData
                            width: parent.width; height: 42
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: new Date(modelData.date + "T12:00:00").toLocaleDateString(Theme.locale, "ddd d")
                            }
                            Glyph { x: parent.width * 0.36; width: 26; anchors.verticalCenter: parent.verticalCenter; symbol: Theme.weatherIcon(modelData.code) }
                            Label { x: parent.width * 0.59; text: modelData.min + "°"; anchors.verticalCenter: parent.verticalCenter; color: Theme.secondary }
                            Rectangle {
                                x: parent.width * 0.71; height: 6; radius: 3
                                width: parent.width * 0.15 * Motion.back(Math.max(0, Math.min(1, weather.draw * 1.8 - parent.index * 0.18)), 2.2)
                                anchors.verticalCenter: parent.verticalCenter
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#8adfff" }
                                    GradientStop { position: 1; color: "#ffd791" }
                                }
                            }
                            Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: modelData.max + "°" }
                        }
                    }
                }
            }
            Label {
                visible: weather.available
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.secondary; font.pixelSize: 12
                text: weather.loading ? Theme.tr("Actualizando…") : "wttr.in  ·  " + Qt.formatDateTime(new Date(weather.dataNow.updated || 0), "dd/MM · HH:mm")
            }
            }
        }
    }

    sheets: GlassSheet {
        id: search
        page: weather; title: Theme.tr("Ubicación"); sheetHeight: 247
        GlassField {
            id: city
            x: 18; y: 12; width: parent.width - 36; hint: Theme.tr("Ciudad o localidad"); symbol: "map-pin"
            onAccepted: if (text.trim()) weather.lookUp(text)
        }
        Row {
            x: 18; y: 87; width: parent.width - 36; spacing: 10
            GlassButton { width: (parent.width - 10) / 2; label: Theme.tr("Por IP"); symbol: "crosshair"; onClicked: weather.lookUp("") }
            GlassButton { width: (parent.width - 10) / 2; label: Theme.tr("Buscar"); selected: true; enabled: !!city.text.trim(); onClicked: weather.lookUp(city.text) }
        }
    }
}
