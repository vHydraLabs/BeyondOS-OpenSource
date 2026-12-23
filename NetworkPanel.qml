import QtQuick
import "BeyondUI"

AppPage {
    id: network
    required property var shell
    property var picked
    property bool scanning: false
    // En PC es una tarjeta de cristal: textura borrosa de lo que hay detrás.
    property Item glass: null
    property vector4d glassArea
    fill: glass ? "transparent" : Theme.background
    backdrop: GlassCard {
        anchors.fill: parent; visible: !!network.glass
        source: network.glass; sampleArea: network.glassArea
        radius: 28; tint: "#c2141418"
    }
    title: Theme.tr("Redes Wi-Fi")
    action: "arrow-clockwise"
    offset: list.offset
    navigateBack: function() { shell.wifiOpen = false }
    onTriggered: scan()
    function scan() {
        if (scanning) return
        scanning = true
        backend.scan()
    }
    function connect() {
        if (!picked || !password.text) return
        backend.connectWifi(picked.ssid, password.text)
        credentials.dismiss()
        scanning = true
    }
    Connections {
        target: network.shell
        function onWifiOpenChanged() {
            if (network.shell.wifiOpen) network.scan()
            else credentials.dismiss()
        }
    }
    GroupCard {
        x: 16; width: parent.width - 32
        ActionRow {
            title: "Wi-Fi"; symbol: "wifi-high"; ink: "#38d4cb"
            toggle: true; checked: !!network.shell.sys.wifi
            enabled: !!network.shell.sys.hasWifi
            subtitle: enabled ? "" : Theme.tr("Este entorno no tiene adaptador Wi-Fi")
            onClicked: network.shell.flip("wifi")
        }
    }
    Connections {
        target: backend
        function onNetworks(items) {
            list.model = items
            network.scanning = false
            backend.refreshStatus()
        }
    }

    ElasticList {
        id: list
        anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 96; bottomMargin: 66 }
        delegate: GlassCard {
            required property var modelData
            width: list.width; height: 68; radius: 22
            interactive: true
            tint: modelData.active ? "#ce1f615e" : Theme.surface
            Glyph { x: 18; anchors.verticalCenter: parent.verticalCenter; symbol: "wifi-high"; ink: Theme.accent }
            Column {
                x: 56; width: parent.width - 110; anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: modelData.ssid; font.weight: Font.Medium }
                Label {
                    text: (modelData.active ? Theme.tr("Conectada · ") : "") + modelData.signal + " %"
                    font.pixelSize: 12; color: Theme.secondary
                }
            }
            Glyph {
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                width: 20; symbol: modelData.active ? "check" : modelData.secure ? "lock-simple" : "caret-right"
            }
            onClicked: {
                if (modelData.active) return
                if (modelData.secure) {
                    network.picked = modelData
                    credentials.show()
                    password.input.forceActiveFocus()
                } else {
                    backend.connectWifi(modelData.ssid, "")
                    network.scanning = true
                }
            }
        }
        Label {
            anchors.centerIn: parent
            visible: !list.count
            text: network.scanning ? Theme.tr("Buscando redes…") : Theme.tr("Sin redes disponibles")
            color: Theme.secondary
        }
    }
    Row {
        anchors { bottom: parent.bottom; bottomMargin: 10; horizontalCenter: parent.horizontalCenter }
        spacing: 12
        GlassButton { label: Theme.tr("Buscar redes"); enabled: !network.scanning; onClicked: network.scan() }
        GlassButton { label: Theme.tr("Cerrar"); onClicked: network.navigateBack() }
    }
    sheets: GlassSheet {
        id: credentials
        page: network
        title: network.picked ? network.picked.ssid : "Wi-Fi"
        sheetHeight: 232
        onClosing: { password.text = ""; network.picked = null }
        GlassField {
            id: password
            x: 18; y: 8; width: parent.width - 36
            secret: true; hint: Theme.tr("Contraseña"); symbol: "lock-simple"
            onAccepted: network.connect()
        }
        GlassButton {
            x: 18; y: 80; width: parent.width - 36
            label: Theme.tr("Conectar"); selected: true; enabled: !!password.text
            onClicked: network.connect()
        }
    }
}
