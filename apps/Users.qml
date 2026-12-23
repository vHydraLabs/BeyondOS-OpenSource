import QtQuick
import "../BeyondUI"

// Ajustes → Usuarios (solo en PC).
Column {
    id: root
    spacing: 14
    readonly property var users: Theme.shell.users
    property string message: ""
    property string removing: ""
    readonly property var mine: users ? users.users.find(u => u.name === users.me) || null : null
    onVisibleChanged: { message = ""; removing = ""; if (visible && users) users.refresh() }
    Connections {
        target: root.users
        ignoreUnknownSignals: true
        function onFinished(op, ok, text) {
            if (!root.visible) return
            root.message = ok ? Theme.tr("Listo.") : Theme.tr(text)
            if (ok) { current.text = ""; fresh.text = ""; name.text = ""; secret.text = ""; own.text = ""; root.removing = "" }
        }
    }
    Paragraph {
        visible: !root.users
        horizontalAlignment: Text.AlignHCenter
        text: Theme.tr("Las cuentas solo funcionan en BeyondOS instalado. En este equipo no se pueden crear.")
    }
    GroupCard {
        visible: !!root.users
        Repeater {
            model: root.users ? root.users.users : []
            ActionRow {
                required property var modelData
                title: modelData.full
                subtitle: modelData.admin ? Theme.tr("Administrador") : Theme.tr("Usuario")
                symbol: modelData.password ? "key" : "warning-circle"
                interactive: !!root.mine && root.mine.admin && modelData.name !== root.users.me && modelData.name !== "beyondos"
                trailing: interactive ? "trash-simple" : ""
                onClicked: root.removing = modelData.name
            }
        }
    }
    Paragraph { visible: !!root.message; text: root.message; horizontalAlignment: Text.AlignHCenter }
    Label { visible: !!root.users; x: 6; text: Theme.tr("Tu contraseña"); font.pixelSize: 16; font.weight: Font.DemiBold }
    GlassField { id: current; visible: !!root.mine && root.mine.password; width: parent.width; secret: true; hint: "Contraseña actual" }
    GlassField { id: fresh; visible: !!root.users; width: parent.width; secret: true; hint: "Contraseña nueva" }
    GlassButton {
        visible: !!root.users
        width: parent.width; label: Theme.tr("Guardar contraseña"); enabled: fresh.text.length >= 4
        onClicked: root.users.setPassword(current.text, fresh.text)
    }
    Column {
        width: parent.width; spacing: 14
        visible: !!root.mine && root.mine.admin
        Label { x: 6; text: root.removing ? Theme.tr("Eliminar usuario") + ": " + root.removing : Theme.tr("Agregar usuario"); font.pixelSize: 16; font.weight: Font.DemiBold }
        GlassField { id: name; visible: !root.removing; width: parent.width; hint: "Nombre de usuario" }
        GlassField { id: secret; visible: !root.removing; width: parent.width; secret: true; hint: "Contraseña del usuario nuevo" }
        GlassField { id: own; width: parent.width; secret: true; hint: "Tu contraseña de administrador" }
        GlassButton {
            width: parent.width
            label: root.removing ? Theme.tr("Eliminar (sus archivos se conservan)") : Theme.tr("Agregar usuario")
            ink: root.removing ? Theme.danger : Theme.text
            enabled: !!own.text && (!!root.removing || (!!name.text && secret.text.length >= 4))
            onClicked: root.removing ? root.users.remove(root.removing, own.text) : root.users.create(name.text.trim(), secret.text, own.text)
        }
        GlassButton { visible: !!root.removing; width: parent.width; label: Theme.tr("Cancelar"); onClicked: root.removing = "" }
    }
}
