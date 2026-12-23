import QtQuick
import "../BeyondUI"

// Menú oculto: 4 toques en la tarjeta "Almacenamiento" de Acerca de.
GlassSheet {
    id: beta
    full: true
    title: Theme.tr("Actualizaciones beta")
    property string status: "checking"
    property int latest: 0
    property int current: 0
    onOpenedChanged: if (opened) { current = updates.current(); if (status !== "installing") updates.check() }
    Connections {
        target: updates
        function onChanged(state, build) { beta.status = state; beta.latest = build }
    }
    Column {
        x: 17; width: parent.width - 34; spacing: 17
        GroupCard {
            ActionRow {
                title: Theme.tr("Versión instalada"); symbol: "info"; interactive: false; trailing: ""
                subtitle: (beta.current ? "Beta " + beta.current : Theme.tr("Compilación local")) + " · " + updates.arch()
            }
            ActionRow {
                visible: beta.status === "available" || beta.status === "installing" || beta.status === "failed"
                title: "Beta " + beta.latest; symbol: "download-simple"; interactive: false; trailing: ""
                subtitle: Theme.tr("Disponible")
            }
        }
        Paragraph {
            horizontalAlignment: Text.AlignHCenter
            text: beta.status === "checking" ? Theme.tr("Buscando actualizaciones…")
                : beta.status === "current" ? Theme.tr("Ya tenés la última beta.")
                : beta.status === "error" ? Theme.tr("No se pudo buscar. Revisá la conexión.")
                : beta.status === "installing" ? Theme.tr("Descargando e instalando. BeyondOS se reiniciará solo.")
                : beta.status === "failed" ? Theme.tr("No se pudo instalar la actualización.")
                : updates.canInstall() ? Theme.tr("Las betas pueden tener errores.")
                : Theme.tr("En este equipo no se puede instalar.")
        }
        GlassButton {
            width: parent.width
            visible: beta.status !== "checking" && beta.status !== "installing"
            readonly property bool ready: (beta.status === "available" || beta.status === "failed") && updates.canInstall()
            label: ready ? Theme.tr("Instalar") : Theme.tr("Buscar de nuevo")
            onClicked: ready ? updates.install() : updates.check()
        }
    }
}
