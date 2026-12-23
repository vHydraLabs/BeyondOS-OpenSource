import QtQuick
import "../BeyondUI"

GlassSheet {
    id: panel
    property string section
    readonly property var sys: Theme.shell.sys
    readonly property var profiles: ["economy", "balanced", "performance"]
    full: true
    onOpenedChanged: if (opened) {
        scroll.contentY = 0
        if (section === "storage") backend.refreshUsage()
        backend.refreshStatus()
    }
    ElasticView {
        id: scroll
        anchors.fill: parent
        contentHeight: stack.implicitHeight + 24
        Column {
            id: stack
            x: 17; width: parent.width - 34; spacing: 17
            Column {
                width: parent.width; visible: panel.section === "display"; spacing: 17
                ControlsSlider {
                    width: parent.width; label: Theme.tr("Brillo"); symbol: "sun"; accent: "#ffda86"
                    minimum: 0.05; value: panel.sys.light
                    onMoved: amount => Theme.shell.setLevel("light", amount)
                }
                GroupCard {
                    ActionRow {
                        title: Theme.tr("Negro AMOLED"); symbol: "moon"; ink: "#ffc28a"
                        toggle: true; checked: Theme.options.amoled
                        onClicked: Theme.configure({amoled:!checked})
                    }
                    ActionRow {
                        title: Theme.tr("Modo exterior"); ink: "#ffc66e"; symbol: "sun-horizon"
                        toggle: true; checked: Theme.options.outdoor
                        onClicked: Theme.configure({outdoor:!checked})
                    }
                    ActionRow {
                        title: Theme.tr("Pantalla siempre activa"); ink: "#c2afff"; symbol: "moon-stars"
                        toggle: true; checked: Theme.shell.desktopMode ? Theme.options.aodPc : Theme.options.aod
                        onClicked: Theme.configure(Theme.shell.desktopMode ? {aodPc:!checked} : {aod:!checked})
                    }
                }
                Paragraph { visible: !panel.sys.hasLight; text: Theme.tr("El brillo se ajusta dentro de BeyondOS en este equipo.") }
            }
            Column {
                width: parent.width; visible: panel.section === "sound"; spacing: 17
                ControlsSlider {
                    width: parent.width; label: Theme.tr("Volumen multimedia"); symbol: "speaker-high"; accent: "#83e0ac"
                    value: panel.sys.volume
                    onMoved: amount => Theme.shell.setLevel("volume", amount)
                }
                GroupCard {
                    ActionRow {
                        title: "Bluetooth"; ink: "#5bc7e9"; symbol: "headphones"
                        onClicked: panel.page.section("bluetooth", "Bluetooth")
                    }
                    ActionRow {
                        title: Theme.tr("Pausar música al bloquear"); symbol: "pause-circle"
                        toggle: true; checked: Theme.options.pauseLocked
                        onClicked: Theme.configure({pauseLocked:!checked})
                    }
                    ActionRow {
                        title: Theme.tr("Sonido de huella"); ink: "#f0aaff"; symbol: "fingerprint"
                        onClicked: { panel.dismiss(); panel.page.tab = 2 }
                    }
                }
            }
            Column {
                width: parent.width; visible: panel.section === "bluetooth"; spacing: 17
                GroupCard {
                    ActionRow {
                        title: "Bluetooth"; ink: "#58bfea"; symbol: "bluetooth"; toggle: true
                        checked: !!panel.sys.bluetooth; enabled: !!panel.sys.hasBluetooth
                        onClicked: Theme.shell.flip("bluetooth")
                    }
                }
                Paragraph {
                    visible: (!panel.sys.hasBluetooth || !panel.sys.bluetooth)
                    text: !panel.sys.hasBluetooth ? Theme.tr("No hay un adaptador Bluetooth disponible en este entorno.") :
                          "Activa Bluetooth para ver tus dispositivos."
                }
                BluetoothDevices {
                    visible: !!panel.sys.bluetooth
                    active: panel.opened && panel.section === "bluetooth" && !!panel.sys.bluetooth
                }
            }
            Column {
                width: parent.width; visible: panel.section === "notices"; spacing: 17
                GroupCard {
                    ActionRow {
                        title: Theme.tr("Isla de avisos"); symbol: "bell-ringing"; ink: "#4ed3d4"
                        toggle: true; checked: Theme.options.alerts
                        onClicked: Theme.configure({alerts:!checked})
                    }
                    ActionRow {
                        title: Theme.tr("Insignias de iconos"); symbol: "notification"; ink: "#ff928f"
                        toggle: true; checked: Theme.options.badges
                        onClicked: Theme.configure({badges:!checked})
                    }
                    ActionRow {
                        title: Theme.tr("Mostrar mensajes en el bloqueo"); symbol: "eye"; ink: "#8edda8"
                        toggle: true; checked: Theme.options.lockContent
                        onClicked: Theme.configure({lockContent:!checked})
                    }
                }
                GroupCard {
                    ActionRow {
                        title: Theme.tr("Centro de avisos"); symbol: "bell"
                        onClicked: Theme.shell.showPanel("notices")
                    }
                    ActionRow {
                        title: Theme.tr("Borrar insignias"); symbol: "x"; ink: Theme.danger
                        onClicked: { Theme.shell.badges = {}; Theme.shell.notify("Insignias borradas") }
                    }
                    ActionRow {
                        title: Theme.tr("Ajustes rápidos"); symbol: "sliders-horizontal"
                        onClicked: Theme.shell.openCC(true)
                    }
                }
                Paragraph { text: Theme.tr("También puedes separar dos dedos sobre el inicio para borrar todas las insignias.") }
            }
            Column {
                width: parent.width; visible: panel.section === "power"; spacing: 17
                GroupCard {
                    ActionRow {
                        title: Theme.tr("Batería"); ink: "#71df99"; symbol: "battery-high"; interactive: false
                        trailing: ""; value: Theme.shell.bat || "Sin datos"
                    }
                    ActionRow {
                        title: Theme.tr("Ahorro de energía"); symbol: "leaf"; ink: "#70dc97"
                        toggle: true; checked: !!panel.sys.saver; enabled: !!panel.sys.hasPower
                        subtitle: enabled ? "" : Theme.tr("Sin perfil de energía del equipo")
                        onClicked: Theme.shell.flip("saver")
                    }
                }
                Label { x: 6; text: Theme.tr("Calidad gráfica"); font.pixelSize: 18; font.weight: Font.DemiBold }
                GroupCard {
                    Repeater {
                        model: [["Ahorro","leaf"],["Equilibrado","gauge"],["Rendimiento","lightning"]]
                        ActionRow {
                            required property int index
                            required property var modelData
                            title: modelData[0]; symbol: modelData[1]
                            trailing: Theme.profile === panel.profiles[index] ? "check" : ""
                            onClicked: {
                                Theme.profile = panel.profiles[index]
                                Theme.save("graphics", Theme.profile)
                            }
                        }
                    }
                }
                Paragraph {
                    text: Theme.tr("Ahorro conserva la refracción del cristal y reduce las sombras y las animaciones ambientales.")
                }
            }
            Users { visible: panel.section === "users"; width: parent.width }
            Column {
                visible: panel.section === "storage"; width: parent.width; spacing: 16
                GroupCard {
                    ActionRow {
                        title: Theme.tr("Espacio disponible"); symbol: "hard-drive"
                        subtitle: panel.page.info.space.toFixed(1) + Theme.tr(" GiB de ") + (panel.page.info.capacity || 0).toFixed(1) + Theme.tr(" GiB")
                        interactive: false; trailing: ""
                    }
                    ActionRow { visible: !Theme.shell.desktopMode; title: Theme.tr("Explorar archivos"); symbol: "folder"; onClicked: Theme.shell.openApp("files") }
                }
            }
            Column {
                visible: panel.section === "access"; width: parent.width; spacing: 16
                GroupCard {
                    Repeater {
                        model: [["camera","Cámara","Sensor de imagen","camera"],["scan","OC","Sensor de imagen","scan"],
                                ["voice","WhatsApp","Micrófono para notas de voz","whatsapp-logo"],
                                ["record","Notebook","Micrófono para grabaciones","microphone"],
                                ["files","Archivos","Explorar carpetas y copiar archivos","folder"],
                                ["photos","Fotos y vídeos","Galería y selectores multimedia","images-square"]]
                        ActionRow {
                            required property var modelData
                            title: modelData[1]; subtitle: modelData[2]; symbol: modelData[3]
                            toggle: true; checked: library.allowed(modelData[0])
                            onClicked: { library.allow(modelData[0], !checked); checked = library.allowed(modelData[0]) }
                        }
                    }
                }
                Paragraph { text: Theme.tr("Estos permisos controlan las funciones indicadas dentro de BeyondOS. El sistema anfitrión también puede pedir autorización.") }
            }
            Column {
                visible: panel.section === "apps"; width: parent.width; spacing: 16
                Label { x: 6; text: Theme.tr("Abiertas"); font.pixelSize: 18; font.weight: Font.DemiBold }
                GroupCard {
                    Repeater {
                        model: panel.section === "apps" ? Theme.shell.tasks : null
                        ActionRow {
                            id: application
                            required property int index
                            required property var model
                            title: model.title
                            symbol: "squares-four"; ink: "#adbdff"
                            value: index === Theme.shell.current ? Theme.tr("En uso") : ""
                            onClicked: Theme.shell.activate(index)
                            onHeld: if (index !== Theme.shell.current) Theme.shell.closeApp(index)
                        }
                    }
                }
                Paragraph { text: Theme.tr("Toca una app para volver a ella. Mantén pulsada una app en segundo plano para cerrarla.") }
            }
        }
    }
}
