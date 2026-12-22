import QtQuick
import "../BeyondUI"

GlassSheet {
    id: finder
    required property string chatName
    required property color accent
    property var results: []
    property int token: 0
    property bool stars: false
    signal chosen(var entry)
    title: stars ? Theme.tr("Destacados") : Theme.tr("Buscar mensajes")
    full: true
    function search() {
        results = []
        token = whatsApp.findMessages(query.text, stars)
    }
    function browse() {
        stars = false
        query.text = ""
        show()
        search()
    }
    onClosing: { token = 0; timer.stop(); results = [] }
    Connections {
        target: whatsApp
        function onMatches(id, entries) {
            if (finder.opened && id === finder.token) {
                finder.results = entries
                finder.token = 0
                list.positionViewAtBeginning()
            }
        }
    }
    Timer { id: timer; interval: 230; onTriggered: finder.search() }
    Row {
        x: 14; width: parent.width - 28; spacing: 8
        GlassField {
            id: query; width: parent.width - 57
            hint: finder.chatName; symbol: "magnifying-glass"; input.maximumLength: 120
            onTextChanged: if (finder.opened) { finder.token = 0; timer.restart() }
            onAccepted: { finder.forceActiveFocus(); timer.stop(); finder.search() }
        }
        GlassButton {
            width: 49; height: 49; symbol: finder.stars ? "solid-star" : "star"
            ink: finder.stars ? "#ffcd55" : Theme.text; Accessible.name: Theme.tr("Solo destacados")
            onClicked: { finder.stars = !finder.stars; timer.stop(); finder.search() }
        }
    }
    ElasticList {
        id: list; x: 14; y: 62; width: parent.width - 28; height: Math.max(1,parent.height-y)
        model: finder.results
        delegate: Rectangle {
            required property var modelData
            width: list.width; height: details.height + 26; radius: 17; color: Theme.light ? "#ffffff" : "#191b1c"
            Column {
                id: details; x: 15; y: 12; width: parent.width - 30; spacing: 7
                Row {
                    width: parent.width; spacing: 6
                    Label { width: parent.width - 100; text: modelData.sender || finder.chatName; font.weight: Font.DemiBold; color: finder.accent; font.pixelSize: 13 }
                    Glyph { width: 16; symbol: modelData.starred ? "solid-star" : ""; ink: "#ffcd55" }
                    Label { text: modelData.clock; color: Theme.secondary; font.pixelSize: 12 }
                }
                Label { width: parent.width; text: modelData.body; wrapMode: Text.Wrap; maximumLineCount: 5 }
            }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: { finder.dismiss(); finder.chosen(modelData) } }
        }
        footer: Paragraph {
            width: list.width; visible: list.count >= 80; text: Theme.tr("Se muestran los 80 resultados más recientes."); font.pixelSize: 12
        }
    }
    Paragraph {
        x: 32; width: parent.width - 64; y: 90; horizontalAlignment: Text.AlignHCenter
        visible: !list.count && !finder.token && !timer.running
        text: finder.stars ? Theme.tr("Mantené pulsado un mensaje para destacarlo.") : query.text.trim() ?
              "No hay coincidencias en este chat." : "Buscá en el historial local o tocá la estrella para ver los destacados."
    }
}
