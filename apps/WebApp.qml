import QtQuick
import "../BeyondUI"
import "Catalog.js" as Catalog

// Fallback for services with no usable API and no desktop client. BeyondWindow tells the page which app it is.
AppPage {
    id: page
    property string appKey
    readonly property var app: Catalog.find(appKey)
    title: app ? app.name : "Web"
    headerVisible: true
    Loader {
        id: view
        anchors.fill: parent
        source: page.app ? "WebPane.qml" : ""
        onLoaded: item.address = page.app.url
        visible: status === Loader.Ready
    }
    Column {
        visible: view.status !== Loader.Ready
        anchors.centerIn: parent; width: parent.width - 48; spacing: 14
        Label {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: page.app ? page.app.name : ""; font.pixelSize: 24; font.weight: Font.DemiBold
        }
        Label {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.secondary
            text: Theme.tr("Este servicio no tiene API ni cliente de escritorio utilizables, así que solo existe su versión web. Este equipo no incluye el visor web integrado (instala PyQt6-WebEngine).")
        }
        GlassButton {
            anchors.horizontalCenter: parent.horizontalCenter
            label: Theme.tr("Abrir en el navegador"); selected: true
            onClicked: if (page.app) Qt.openUrlExternally(page.app.url)
        }
    }
}
