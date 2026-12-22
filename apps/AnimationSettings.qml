import QtQuick
import "../BeyondUI"

// Ajustes → Animaciones: estilo, intensidad, velocidad, calidad y galería con todo en vivo.
GlassSheet {
    id: sheet
    full: true
    title: Theme.tr("Animaciones")
    readonly property var intensities: ["Expresiva", "Normal", "Reducida", "Desactivada"]
    readonly property var qualities: [["auto", "Automática"], ["high", "Alta"], ["medium", "Media"], ["low", "Baja"]]
    property string demo: "open"
    function play(name) {
        demo = name
        scroll.contentY = 0
        stage.play()
    }
    onOpenedChanged: if (opened) play("open")

    ElasticView {
        id: scroll
        anchors.fill: parent
        contentHeight: stack.implicitHeight + 40
        Column {
            id: stack
            x: 17; width: parent.width - 34; spacing: 14

            // ---- Escenario: cada animación se ve con los mismos componentes que usa el sistema
            Rectangle {
                id: stage
                width: parent.width; height: 230; radius: 30; clip: true
                gradient: Gradient {
                    GradientStop { position: 0; color: "#2b3566" }
                    GradientStop { position: 1; color: "#6b2f5c" }
                }
                property real t: 0
                property bool on: false
                function play() {
                    run.stop(); on = false; t = 0; bubbles.model = 0
                    bubbles.model = sheet.demo === "cascade" ? 12 : 0
                    run.restart()
                }
                SequentialAnimation {
                    id: run
                    PauseAnimation { duration: 60 }
                    ScriptAction { script: stage.on = true }
                    NumberAnimation { target: stage; property: "t"; from: 0; to: 1; duration: Motion.ms(1100) }
                    PauseAnimation { duration: 500 }
                    ScriptAction { script: stage.on = false }
                }

                // Ícono → app, ida y vuelta con resorte.
                Rectangle {
                    id: card
                    visible: sheet.demo === "open"
                    property real p: stage.on ? 1 : 0
                    Behavior on p { SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping; epsilon: 0.001 } }
                    width: 54 + (stage.width - 40 - 54) * p; height: 54 + (stage.height - 30 - 54) * p
                    x: 22 + (20 - 22) * p; y: stage.height - 76 + (15 - (stage.height - 76)) * p
                    radius: 16 + 14 * p; color: Theme.accent
                    Glyph { anchors.centerIn: parent; width: 28 + 34 * card.p; symbol: "star"; ink: "#111721" }
                }

                // Cascada de íconos, como al desbloquear.
                Grid {
                    visible: sheet.demo === "cascade"
                    anchors.centerIn: parent; columns: 4; spacing: 18
                    Repeater {
                        id: bubbles
                        Rectangle {
                            id: bubble
                            required property int index
                            Appear { id: enter; index: bubble.index; step: 40; distance: 120; duration: 640 }
                            width: 46; height: 46; radius: 14
                            color: Qt.hsla((index * 0.083) % 1, 0.7, 0.65, 1)
                            opacity: enter.opacity; scale: enter.scale
                            transform: Translate { y: enter.offset }
                        }
                    }
                }

                // Cápsula líquida.
                Island {
                    visible: sheet.demo === "island" && s > 0.01
                    width: stage.width; cardWidth: stage.width - 60; cardHeight: 66; cardTop: 34
                    open: sheet.demo === "island" && stage.on
                    Label { anchors.centerIn: parent; text: Theme.tr("Mensaje nuevo"); color: "white" }
                }

                // Gelatina: la malla que usan las ventanas.
                Rectangle {
                    id: jellyCard
                    visible: false
                    width: 170; height: 130; radius: 22; color: "#f0f2f6"
                    Column {
                        anchors.centerIn: parent; spacing: 12
                        Repeater { model: 4; Rectangle { required property int index; width: 130 - index * 14; height: 10; radius: 5; color: "#8c93a6" } }
                    }
                }
                ShaderEffectSource { id: jellyTexture; sourceItem: jellyCard; visible: false; hideSource: true }
                ShaderEffect {
                    visible: sheet.demo === "jelly"
                    width: 170; height: 130; y: 50
                    readonly property real swing: Math.sin(stage.t * Math.PI * 4) * (1 - stage.t)
                    x: (stage.width - width) / 2 + swing * 90
                    mesh: GridMesh { resolution: Qt.size(16, 20) }
                    property var source: jellyTexture
                    property size size: Qt.size(width, height)
                    property real radius: 22
                    property point lag: Qt.point(Math.cos(stage.t * Math.PI * 4) * (1 - stage.t) * 34, 0)
                    property real genie: 0
                    property point target: Qt.point(0, 0)
                    property real ripple: 0
                    property real phase: stage.t * 9
                    vertexShader: "../warp.vert.qsb"
                    fragmentShader: "../warp.frag.qsb"
                }

                // Genio: se escurre hacia su ícono.
                ShaderEffect {
                    visible: sheet.demo === "genie"
                    width: 170; height: 130; x: (stage.width - width) / 2; y: 20
                    mesh: GridMesh { resolution: Qt.size(16, 24) }
                    property var source: jellyTexture
                    property size size: Qt.size(width, height)
                    property real radius: 22
                    property point lag: Qt.point(0, 0)
                    property real genie: stage.on ? Math.sin(Math.min(1, stage.t * 1.4) * Math.PI / 2) : 0
                    property point target: Qt.point(width / 2, stage.height - 40)
                    property real ripple: 0
                    property real phase: 0
                    vertexShader: "../warp.vert.qsb"
                    fragmentShader: "../warp.frag.qsb"
                }

                // Cristal que responde al dedo.
                GlassCard {
                    visible: sheet.demo === "glass"
                    anchors.centerIn: parent; width: 200; height: 110; radius: 34
                    interactive: true
                    Label { anchors.centerIn: parent; text: Theme.tr("Toca el cristal"); color: "white" }
                }
            }
            Label {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.secondary; font.pixelSize: 13
                text: Theme.tr(sheet.intensities[Motion.intensity]) + " · " + Theme.tr("calidad") + " " + Theme.tr(Motion.quality === "high" ? "Alta" : Motion.quality === "low" ? "Baja" : "Media") + " · " + Motion.version
            }

            Label { text: Theme.tr("Intensidad"); font.weight: Font.DemiBold }
            Segments {
                width: parent.width; options: sheet.intensities.map(n => Theme.tr(n))
                selected: Theme.options.motionIntensity; accent: Theme.accent
                onPicked: i => { Theme.configure({motionIntensity: i}); stage.play() }
            }
            Label { visible: Theme.options.reduceMotion; width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Theme.muted; font.pixelSize: 12; text: Theme.tr("«Reducir movimiento» está activado: la intensidad queda en Reducida como máximo.") }
            ControlsSlider {
                width: parent.width; label: Theme.tr("Velocidad"); symbol: "gauge"; accent: Theme.accent
                minimum: 0; value: (Theme.options.motionSpeed - 0.5) / 1.5
                displayValue: (0.5 + preview * 1.5).toFixed(1) + "×"
                onMoved: amount => { Theme.configure({motionSpeed: Math.round((0.5 + amount * 1.5) * 10) / 10}); stage.play() }
            }
            Label { text: Theme.tr("Calidad gráfica"); font.weight: Font.DemiBold }
            Segments {
                width: parent.width; options: sheet.qualities.map(q => Theme.tr(q[1]))
                selected: Math.max(0, sheet.qualities.findIndex(q => q[0] === Theme.options.motionQuality)); accent: Theme.accent
                onPicked: i => Theme.configure({motionQuality: sheet.qualities[i][0]})
            }

            Label { text: Theme.tr("Estilo"); font.weight: Font.DemiBold }
            GroupCard {
                Repeater {
                    model: Motion.styles
                    ActionRow {
                        required property var modelData
                        title: modelData.name; subtitle: Theme.tr(modelData.note); symbol: "sparkle"
                        ink: Theme.accent; trailing: Motion.style === modelData.key ? "check" : ""
                        onClicked: { Theme.configure({motionStyle: modelData.key}); sheet.play("cascade") }
                    }
                }
            }

            Label { text: Theme.tr("Galería"); font.weight: Font.DemiBold }
            GroupCard {
                Repeater {
                    model: [["open", "Abrir desde el ícono"], ["cascade", "Cascada de desbloqueo"], ["island", "Cápsula líquida"],
                            ["jelly", "Ventana de gelatina"], ["genie", "Efecto genio"], ["glass", "Cristal vivo"]]
                    ActionRow {
                        required property var modelData
                        title: Theme.tr(modelData[1]); symbol: "play"; ink: Theme.accent; trailing: "play-circle"
                        onClicked: sheet.play(modelData[0])
                    }
                }
                ActionRow {
                    title: Theme.tr("Revelado circular"); subtitle: Theme.tr("Como al cambiar de tema"); symbol: "play"; ink: Theme.accent; trailing: "play-circle"
                    onClicked: Theme.shell.revealChange(function() {})
                }
                ActionRow {
                    title: Theme.tr("Onda de vecinos en el inicio"); symbol: "play"; ink: Theme.accent; trailing: "play-circle"
                    onClicked: { Theme.shell.home(); waveSoon.restart() }
                }
                ActionRow {
                    title: Theme.tr("Cierre de apagado (simulado)"); subtitle: Theme.tr("No apaga el equipo"); symbol: "play"; ink: Theme.accent; trailing: "play-circle"
                    onClicked: Theme.shell.depart("off", null)
                }
            }
            GroupCard {
                ActionRow {
                    title: Theme.tr("Contador de cuadros"); symbol: "gauge"; ink: Theme.accent
                    toggle: true; checked: Theme.options.motionFps
                    onClicked: Theme.configure({motionFps: !checked})
                }
            }
        }
    }
    Timer { id: waveSoon; interval: 650; onTriggered: Motion.impulse(Qt.point(Theme.shell.width / 2, Theme.shell.height / 2), 1) }
}
