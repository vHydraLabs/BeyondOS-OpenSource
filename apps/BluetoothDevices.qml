import QtQuick
import "../BeyondUI"

Column {
    id: devices
    property bool active
    property bool busy
    property var stateInfo: ({devices:[],outputs:0,dual:false})
    width: parent.width; spacing: 14
    function request(action, address) {
        busy = true
        links.bluetooth(action, address || "")
    }
    onActiveChanged: if (active) request("refresh")
    Connections {
        target: links
        function onRadio(data) { devices.busy = false; devices.stateInfo = data }
    }
    GroupCard {
        ActionRow {
            title: Theme.tr("Audio Bluetooth dual"); symbol: "headphones"; ink: "#86ddb2"
            subtitle: devices.stateInfo.outputs >= 2 ? Theme.tr("Enviar sonido a dos salidas") : Theme.tr("Conecta dos pares de auriculares")
            toggle: true; checked: devices.stateInfo.dual
            enabled: !devices.busy && (checked || devices.stateInfo.outputs >= 2)
            onClicked: devices.request("dual")
        }
    }
    GroupCard {
        ActionRow {
            title: devices.busy ? Theme.tr("Buscando dispositivos…") : Theme.tr("Buscar dispositivos")
            symbol: "arrows-clockwise"; trailing: ""; enabled: !devices.busy
            onClicked: devices.request("scan")
        }
        Repeater {
            model: devices.stateInfo.devices
            ActionRow {
                required property var modelData
                symbol: modelData.connected ? "bluetooth-connected" : "bluetooth"; ink: "#69ccfe"
                title: modelData.name
                subtitle: modelData.connected ? Theme.tr("Desconectar") : modelData.paired ? Theme.tr("Conectar") : Theme.tr("Vincular y conectar")
                enabled: !devices.busy
                onClicked: devices.request(modelData.connected ? "disconnect" : modelData.paired ? "connect" : "pair", modelData.address)
            }
        }
    }
    Paragraph { visible: !!devices.stateInfo.error; text: devices.stateInfo.error || "" }
}
