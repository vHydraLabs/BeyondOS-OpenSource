import QtQuick
import "../BeyondUI"

ElasticView {
    id: link
    readonly property var stateInfo: whatsApp.state
    readonly property string step: stateInfo.phase
    readonly property bool linking: ["qr", "code", "connecting", "sync"].indexOf(step) !== -1
    property bool phone: false
    contentHeight: stack.implicitHeight + 32

    function request(number) {
        forceActiveFocus()
        whatsApp.link(number)
    }
    Column {
        id: stack
        x: 17; width: parent.width - 34; spacing: 16
        GlassCard {
            width: parent.width; height: body.implicitHeight + 46
            tint: "#f32c3431"; tintEnd: "#f3292a2d"
            Column {
                id: body
                width: parent.width - 40
                x: 20; y: 23; spacing: 15
                Rectangle {
                    color: "#245841"; width: 74; height: 74; radius: 26
                    visible: !link.linking
                    Glyph { anchors.centerIn: parent; width: 49; symbol: "whatsapp-logo"; ink: "#89f7b7" }
                }
                Label {
                    width: parent.width; wrapMode: Text.Wrap
                    text: link.step === "qr" ? Theme.tr("Escanea el código") : link.step === "code" ? Theme.tr("Introduce este código") :
                        link.linking ? link.stateInfo.info : link.phone ? Theme.tr("Tu teléfono") : Theme.tr("Vincula tu teléfono")
                    font.pixelSize: 23; font.weight: Font.DemiBold; font.letterSpacing: -0.6
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(272, parent.width); height: width
                    radius: 19; color: Theme.text
                    visible: link.step === "qr"
                    Image {
                        anchors.fill: parent; anchors.margins: 10
                        cache: false; smooth: false
                        source: link.stateInfo.qr
                    }
                }
                Label {
                    visible: link.step === "code"
                    color: "#85f4b6"; font.pixelSize: 30; font.weight: Font.DemiBold
                    font.letterSpacing: 1.5; text: link.stateInfo.code
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                }
                Paragraph {
                    visible: !link.linking || link.step === "qr" || link.step === "code"
                    text: link.step === "code" ?
                          "En tu teléfono, abre WhatsApp y elige Dispositivos vinculados, Vincular un dispositivo y Vincular con número de teléfono." :
                          link.phone ? Theme.tr("Escribe tu número de WhatsApp con el prefijo internacional.") :
                          "Abre WhatsApp en tu teléfono. En Dispositivos vinculados, toca Vincular un dispositivo y escanea el QR."
                }
                GlassField {
                    id: number
                    visible: link.phone && !link.linking
                    width: parent.width; hint: "+1 555 000 0000"; symbol: "phone"
                    input.inputMethodHints: Qt.ImhDialableCharactersOnly
                    onAccepted: if (text.trim()) link.request(text)
                }
                Paragraph {
                    visible: !link.linking && !!link.stateInfo.info
                    text: link.stateInfo.info; color: link.step === "error" ? Theme.danger : "#97e3b8"
                }
                GlassButton {
                    width: parent.width; visible: !link.linking
                    enabled: !link.phone || !!number.text.trim()
                    selected: true; accent: "#8eebb5"
                    symbol: link.phone ? "device-mobile" : "qr-code"
                    label: link.phone ? Theme.tr("Solicitar código") : Theme.tr("Mostrar código QR")
                    onClicked: link.request(link.phone ? number.text : "")
                }
                GlassButton {
                    width: parent.width
                    label: link.linking ? Theme.tr("Cancelar") : link.phone ? Theme.tr("Usar código QR") : Theme.tr("Vincular con número")
                    onClicked: {
                        if (link.linking) whatsApp.cancelLink()
                        else { link.phone = !link.phone; link.forceActiveFocus() }
                    }
                }
            }
        }
        Paragraph {
            x: 8; width: parent.width - 16
            text: Theme.tr("Cliente multidispositivo no oficial. La sesión y las conversaciones se guardan en este equipo. No compartas el código de vinculación.")
            font.pixelSize: 13; color: Theme.muted
        }
    }
}
