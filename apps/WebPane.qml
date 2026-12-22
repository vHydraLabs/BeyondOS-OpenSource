import QtQuick
import QtWebEngine

// Loaded only when QtWebEngine is installed; otherwise WebApp shows its fallback.
WebEngineView {
    id: pane
    property string address
    url: address
    profile: WebEngineProfile { storageName: "beyondos-web"; offTheRecord: false }
    onNewWindowRequested: request => request.openIn(pane)
}
