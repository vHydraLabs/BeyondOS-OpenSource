import QtQuick
import "BeyondUI"

Item {
    id: center
    required property Item scene
    required property var shell
    visible: shell.cc > 0.01
    onVisibleChanged: if (visible && panel.item) panel.item.refresh()
    // Entrada escalonada: cada bloque aparece con un retraso según su índice.
    function stage(i) { return Math.max(0, Math.min(1, (shell.cc - i * 0.05) / 0.5)) }
    // Cada bloque se desprende de la gota de arriba, se estira al caer y rebota al llegar.
    function fall(i) { return Motion.back(stage(i), 2.2) }
    function squeeze(i) { const s = stage(i); return Math.sin(Math.PI * Math.min(1, s * 1.15)) * 0.22 * Motion.amount }

    Loader {
        id: panel
        anchors.fill: parent
        active: center.visible || !center.shell.locked || loaded
        asynchronous: !center.visible
        property bool loaded: false
        onLoaded: loaded = true
        sourceComponent: Item {
            function refresh() { backdrop.refresh() }
            GlassTexture { id: backdrop; scene: center.scene }
            GlassCard {
                anchors.fill: parent; source: backdrop
                tint: "#85000000"; radius: 0; refraction: 0; highlight: 0
                opacity: Math.min(1, center.shell.cc)
            }
            MouseArea { anchors.fill: parent; onClicked: center.shell.openCC(false) }
            Row {
                x: 22; y: 10; spacing: 10
                GlassButton {
                    source: backdrop; height: 42; width: (center.width - 54) / 2; symbol: "bell"
                    label: Theme.tr("Avisos · ") + (center.shell.inbox.length + center.shell.alerts.length)
                    onClicked: center.shell.showPanel("notices")
                }
                GlassButton {
                    source: backdrop; height: 42; width: (center.width - 54) / 2; symbol: "stack"; label: Theme.tr("Abiertas")
                    onClicked: center.shell.showPanel("tasks")
                }
            }
            Column {
                x: 22; width: parent.width - 44; spacing: 16
                y: 64 - (1 - Math.min(1, center.shell.cc)) * 60
                Row {
                    Repeater {
                        model: [["wifi", "Wi-Fi", "wifi-high"], ["bluetooth", "Bluetooth", "bluetooth"],
                                ["saver", "Ahorro", "leaf"], ["net", "Redes", "globe"]]
                        Column {
                            id: control
                            required property var modelData
                            required property int index
                            readonly property string key: modelData[0]
                            width: (center.width - 44) / 4; spacing: 6
                            opacity: Math.min(1, center.stage(index) * 2)
                            transform: [
                                Scale { origin.x: control.width / 2; origin.y: control.height / 2; xScale: (0.35 + 0.65 * center.fall(index)) * (1 - center.squeeze(index)); yScale: (0.35 + 0.65 * center.fall(index)) * (1 + center.squeeze(index)) },
                                Translate { x: ((center.width - 44) / 2 - control.x - control.width / 2) * (1 - center.fall(index)) * Motion.amount; y: -(control.y + 190) * (1 - center.fall(index)) * Motion.amount }
                            ]
                            GlassButton {
                                id: toggle
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 66; height: 66
                                // Encendido muta de círculo a escuadra redondeada.
                                radius: selected ? 20 : 33
                                Behavior on radius { SpringAnimation { spring: 4; damping: 0.25; epsilon: 0.1 } }
                                onSelectedChanged: pop.restart()
                                SequentialAnimation {
                                    id: pop
                                    NumberAnimation { target: toggle; property: "scale"; to: 1.3; duration: 110; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: toggle; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBack }
                                }
                                source: backdrop
                                symbol: control.modelData[2]; iconSize: 26
                                tint: selected ? Theme.accent : "#4f000000"
                                enabled: control.key === "wifi" || control.key === "net" ? !!center.shell.sys.hasWifi :
                                         control.key === "bluetooth" ? !!center.shell.sys.hasBluetooth : true
                                selected: !!center.shell.sys[control.key] || (control.key === "saver" && Theme.profile === "economy")
                                onClicked: {
                                    if (control.key !== "net") center.shell.flip(control.key)
                                    else { center.shell.openCC(false); center.shell.wifiOpen = true }
                                }
                            }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 12; text: Theme.tr(control.modelData[1]) }
                        }
                    }
                }
                Row {
                    Repeater {
                        model: [["Bloquear", "lock-simple"], ["Cámara", "camera"], ["Agenda", "calendar-blank"], ["Clima", "cloud-sun"]]
                        Column {
                            id: quick
                            required property var modelData
                            required property int index
                            width: (center.width - 44) / 4; spacing: 6
                            opacity: Math.min(1, center.stage(2 + index) * 2)
                            transform: [
                                Scale { origin.x: quick.width / 2; origin.y: quick.height / 2; xScale: (0.35 + 0.65 * center.fall(2 + index)) * (1 - center.squeeze(2 + index)); yScale: (0.35 + 0.65 * center.fall(2 + index)) * (1 + center.squeeze(2 + index)) },
                                Translate { x: ((center.width - 44) / 2 - quick.x - quick.width / 2) * (1 - center.fall(2 + index)) * Motion.amount; y: -(quick.y + 190) * (1 - center.fall(2 + index)) * Motion.amount }
                            ]
                            GlassButton {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 66; height: 66; source: backdrop
                                symbol: quick.modelData[1]; iconSize: 26
                                onClicked: {
                                    const n = quick.modelData[0]
                                    if (n === "Bloquear") { center.shell.openCC(false); center.shell.lockNow() }
                                    else { center.shell.openCC(false); center.shell.openApp(n === "Cámara" ? "camera" : n === "Agenda" ? "calendar" : "weather") }
                                }
                            }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 12; text: Theme.tr(quick.modelData[0]) }
                        }
                    }
                }
                ControlsSlider {
                    id: block1
                    opacity: Math.min(1, center.stage(4) * 2)
                    transform: [
                        Scale { origin.x: block1.width / 2; origin.y: 0; xScale: (0.2 + 0.8 * center.fall(4)); yScale: (0.4 + 0.6 * center.fall(4)) * (1 + center.squeeze(4)) },
                        Translate { y: -(block1.y + 130) * (1 - center.fall(4)) * Motion.amount }
                    ]
                    source: backdrop; width: parent.width
                    label: Theme.tr("Brillo"); symbol: "sun"; minimum: 0.05; value: center.shell.sys.light
                    onMoved: amount => center.shell.setLevel("light", amount)
                }
                ControlsSlider {
                    id: block2
                    opacity: Math.min(1, center.stage(5) * 2)
                    transform: [
                        Scale { origin.x: block2.width / 2; origin.y: 0; xScale: (0.2 + 0.8 * center.fall(5)); yScale: (0.4 + 0.6 * center.fall(5)) * (1 + center.squeeze(5)) },
                        Translate { y: -(block2.y + 130) * (1 - center.fall(5)) * Motion.amount }
                    ]
                    source: backdrop; width: parent.width
                    label: Theme.tr("Volumen"); symbol: "speaker-high"; value: center.shell.sys.volume
                    onMoved: amount => center.shell.setLevel("volume", amount)
                }
                Row {
                    id: block3
                    spacing: 12
                    opacity: Math.min(1, center.stage(6) * 2)
                    transform: [
                        Scale { origin.x: block3.width / 2; origin.y: 0; xScale: (0.2 + 0.8 * center.fall(6)); yScale: (0.4 + 0.6 * center.fall(6)) * (1 + center.squeeze(6)) },
                        Translate { y: -(block3.y + 130) * (1 - center.fall(6)) * Motion.amount }
                    ]
                    GlassButton {
                        source: backdrop; width: (center.width - 56) / 2; height: 52
                        symbol: "moon"; label: Theme.tr("Suspender"); fontSize: 14
                        onClicked: center.shell.suspend()
                    }
                    GlassButton {
                        source: backdrop; width: (center.width - 56) / 2; height: 52
                        label: Theme.tr("Apagar (mantén)"); ink: Theme.danger; fontSize: 14
                        onHeld: { center.shell.openCC(false); center.shell.powerOff() }
                    }
                }
                NowPlaying {
                    id: block4
                    opacity: Math.min(1, center.stage(7) * 2)
                    transform: [
                        Scale { origin.x: block4.width / 2; origin.y: 0; xScale: (0.2 + 0.8 * center.fall(7)); yScale: (0.4 + 0.6 * center.fall(7)) * (1 + center.squeeze(7)) },
                        Translate { y: -(block4.y + 130) * (1 - center.fall(7)) * Motion.amount }
                    ]
                    width: parent.width; source: backdrop; visible: center.shell.player.hasSession
                    player: center.shell.player
                    onJump: center.shell.openApp("music")
                }
            }
        }
    }
}
