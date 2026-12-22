import QtQuick
import "../BeyondUI"

ElasticView {
    id: privacy
    signal permissions()
    signal editPin()
    signal transparency()
    contentHeight: stack.implicitHeight + 24
    Column {
        id: stack
        x: 17; width: parent.width - 34; spacing: 17
        GroupCard {
            ActionRow {
                title: Theme.tr("PIN de pantalla"); symbol: "lock-simple"; ink: "#89ccff"
                value: Theme.shell.pinEnabled ? Theme.tr("Activado") : Theme.tr("Desactivado")
                onClicked: privacy.editPin()
            }
            ActionRow { title: Theme.tr("Permisos"); symbol: "key"; onClicked: privacy.permissions() }
            ActionRow { title: Theme.tr("Bloquear ahora"); symbol: "moon"; ink: "#c1b4ff"; onClicked: Theme.shell.lockNow() }
            ActionRow {
                visible: !Theme.shell.desktopMode
                title: Theme.tr("Transparencia de IA"); symbol: "shield-check"; ink: "#6ad7ae"
                onClicked: privacy.transparency()
            }
        }
        GlassCard {
            width: parent.width; height: 298
            Label { x: 18; y: 14; text: Theme.tr("Huella dactilar"); font.weight: Font.DemiBold }
            GlassField {
                id: fingerprint
                x: 14; y: 49; width: parent.width - 94
                hint: Theme.tr("Letra o emoji"); input.maximumLength: 4
                text: Theme.options.fingerprint
                onAccepted: {
                    Theme.configure({fingerprint:text.trim() || "B"})
                    privacy.forceActiveFocus()
                }
            }
            GlassButton {
                anchors.right: parent.right; anchors.rightMargin: 16; y: 50
                symbol: "check"; selected: true
                onClicked: fingerprint.accepted()
            }
            Segments {
                x: 14; y: 116; width: parent.width - 28
                options: ["Halo","Pulso","Órbita"]; selected: Theme.options.animation
                onPicked: index => Theme.configure({animation:index})
            }
            Label { x: 18; y: 183; text: Theme.tr("Sonido para esta animación"); font.pixelSize: 13; color: Theme.secondary }
            Segments {
                x: 14; y: 218; width: parent.width - 28
                options: ["Silencio","Gota","Cristal"]
                selected: Theme.options.sounds[Theme.options.animation]
                onPicked: index => {
                    const sounds = Theme.options.sounds.slice()
                    sounds[Theme.options.animation] = index
                    Theme.configure({sounds:sounds})
                }
            }
        }
        Label {
            x: 6; width: parent.width - 12; wrapMode: Text.Wrap; color: Theme.secondary; font.pixelSize: 12
            text: Theme.tr("El botón de huella aparece al activar el PIN. Para verificar necesitas un lector con huellas registradas en fprintd.")
        }
    }
}
