import QtQuick
import "../BeyondUI"

AppPage {
    id: connectApp
    title: Theme.tr("Conectar"); action: "arrows-clockwise"; offset: view.contentY
    property var devices: []
    property bool busy: false
    property string status
    property var selected
    property var transfer
    function ask(action, device, file) {
        if (busy) return
        busy = true
        links.peer(action,device || "",file || "")
    }
    onTriggered: ask("refresh")
    Component.onCompleted: ask("refresh")
    onOpened: payload => { transfer = payload.file || null; ask("refresh") }
    Connections {
        target: links
        function onComputers(data) {
            connectApp.busy = false
            connectApp.status = data.status
            connectApp.devices = data.items
            if (connectApp.selected)
                connectApp.selected = data.items.find(d => d.device === connectApp.selected.device) || connectApp.selected
        }
    }
    ElasticView {
        id: view
        anchors.fill: parent; contentHeight: stack.implicitHeight + 32
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 16
            GlassCard {
                width: parent.width; height: content.implicitHeight + 42
                tint: "#eb22384c"; tintEnd: "#ee292b33"
                Column {
                    id: content
                    x: 22; y: 21; width: parent.width - 44; spacing: 11
                    Glyph { width: 48; symbol: "devices"; ink: "#86cffb" }
                    Label { text: Theme.tr("Tus equipos"); font.pixelSize: 24; font.weight: Font.DemiBold }
                    Paragraph { text: Theme.tr("Vincula otro equipo mediante KDE Connect para compartir archivos. El portapapeles y el control remoto dependen de los complementos de los dos equipos.") }
                }
            }
            GroupCard {
                visible: !!connectApp.transfer
                ActionRow {
                    title: Theme.tr("Archivo para compartir"); subtitle: connectApp.transfer ? connectApp.transfer.name : ""
                    symbol: "file"; trailing: "x"; onClicked: connectApp.transfer = null
                }
            }
            GroupCard {
                ActionRow {
                    title: connectApp.busy ? Theme.tr("Buscando equipos…") : Theme.tr("Buscar en la red")
                    symbol: "wifi-high"; trailing: "arrows-clockwise"; ink: "#7edcca"
                    enabled: !connectApp.busy; onClicked: connectApp.ask("refresh")
                }
                Repeater {
                    model: connectApp.devices
                    ActionRow {
                        required property var modelData
                        title: modelData.name
                        subtitle: !modelData.available ? Theme.tr("Sin conexión") : modelData.paired ? Theme.tr("Vinculado") : Theme.tr("Disponible")
                        symbol: "desktop"; ink: "#8bc5ff"
                        onClicked: { connectApp.selected = modelData; details.show() }
                    }
                }
            }
            Paragraph { text: connectApp.status; visible: !connectApp.busy && !!text }
            GroupCard {
                ActionRow {
                    title: Theme.tr("Abrir Archivos"); subtitle: Theme.tr("Abre un archivo y toca el icono de compartir")
                    symbol: "folder"; ink: "#f5c38d"
                    onClicked: Theme.shell.openApp("files")
                }
                ActionRow {
                    title: Theme.tr("Acceso desde el navegador"); subtitle: Theme.tr("Vista temporal con clave")
                    symbol: "globe"; ink: "#a6e6d0"; onClicked: web.show()
                }
            }
        }
    }
    sheets: [
        GlassSheet {
            id: details; page: connectApp; sheetHeight: 320
            title: connectApp.selected ? connectApp.selected.name : ""
            GroupCard {
                x: 14; width: parent.width - 28
                ActionRow {
                    visible: !connectApp.selected || !connectApp.selected.paired
                    title: Theme.tr("Solicitar vinculación"); symbol: "link-simple"
                    onClicked: { connectApp.ask("pair",connectApp.selected.device); details.dismiss() }
                }
                ActionRow {
                    visible: !!connectApp.selected && connectApp.selected.paired
                    title: Theme.tr("Comprobar conexión"); symbol: "pulse"
                    onClicked: connectApp.ask("ping",connectApp.selected.device)
                }
                ActionRow {
                    visible: !!connectApp.selected && connectApp.selected.paired && !!connectApp.transfer
                    title: Theme.tr("Enviar archivo"); subtitle: connectApp.transfer ? connectApp.transfer.name : ""
                    symbol: "paper-plane-tilt"
                    onClicked: { connectApp.ask("share",connectApp.selected.device, connectApp.transfer.path); details.dismiss() }
                }
                ActionRow {
                    visible: !!connectApp.selected && connectApp.selected.paired
                    title: Theme.tr("Desvincular"); ink: Theme.danger; symbol: "link-break"
                    onClicked: { connectApp.ask("unpair",connectApp.selected.device); details.dismiss() }
                }
            }
        },
        GlassSheet {
            id: web; page: connectApp; title: Theme.tr("Vista por Internet"); sheetHeight: 340
            Column {
                x: 20; width: parent.width - 40; spacing: 13
                Paragraph { text: Theme.tr("Con Docker en funcionamiento ejecuta bash web.sh --internet en la carpeta de BeyondOS.") }
                Paragraph { text: Theme.tr("Abre el enlace HTTPS en el otro dispositivo e introduce la clave temporal de la terminal. Todos los visitantes autorizados comparten la misma vista de prueba.") }
                Paragraph { text: Theme.tr("Pulsa Ctrl+C en el equipo de origen para cerrar el enlace."); color: Theme.accent }
            }
        }
    ]
}
