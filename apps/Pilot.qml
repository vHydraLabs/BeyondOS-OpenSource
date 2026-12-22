import QtQuick
import "../BeyondUI"

Column {
    id: pilot
    required property color accent
    property string folder
    property int location: 0
    property var plan: ({})
    property var result: ({})
    property alias instruction: request.text
    signal blur()
    spacing: 12

    function reset() { plan = {}; result = {} }
    function openFolder(path) { folder = path; reset() }
    function run() {
        blur()
        task.start(plan.token ? "pilot" : "plan", {source:location, folder:folder, text:request.text, title:title.text, token:plan.token || ""})
    }
    Job {
        id: task
        onDone: data => {
            if (action === "plan") pilot.plan = data
            else {
                pilot.result = data
                pilot.plan = {}
                if (data.album) library.scanMedia("image")
                Theme.shell.notify(data.message)
            }
        }
        onError: message => { pilot.plan = {}; Theme.shell.notify(message) }
    }
    Paragraph { text: Theme.tr("Escribe los pasos en español. El agente crea copias dentro de Documentos y Galería. Conserva los originales.") }
    Segments {
        width: parent.width; options: ["Descargas","Fotos","Docs","Música"]; accent: pilot.accent
        selected: pilot.folder ? -2 : pilot.location; enabled: !task.busy
        onPicked: i => { pilot.location = i; pilot.openFolder("") }
    }
    Label { width: parent.width; elide: Text.ElideLeft; visible: !!pilot.folder; text: pilot.folder; color: pilot.accent }
    TextBox {
        id: request
        width: parent.width; height: 116; readOnly: task.busy
        text: Theme.tr("Organiza los archivos, crea un álbum y genera un PDF.")
        hint: Theme.tr("Por ejemplo, ordena mis archivos por tipo")
        onTextChanged: pilot.reset()
    }
    GlassField {
        id: title
        width: parent.width; hint: Theme.tr("Nombre para la colección"); enabled: !task.busy
        onAccepted: pilot.blur()
    }
    GlassCard {
        visible: !!pilot.plan.token
        width: parent.width; height: steps.implicitHeight + 32
        Column {
            id: steps
            x: 16; y: 16; width: parent.width - 32; spacing: 8
            Label { text: (pilot.plan.count || 0) + Theme.tr(" archivos  ·  ") + Theme.fileSize(pilot.plan.size || 0); color: pilot.accent }
            Repeater {
                model: pilot.plan.steps || []
                Paragraph { required property string modelData; required property int index; text: (index + 1) + ".  " + modelData }
            }
            Label { text: (pilot.plan.pictures || 0) + Theme.tr(" fotos  ·  ") + (pilot.plan.texts || 0) + Theme.tr(" textos"); font.pixelSize: 13 }
        }
    }
    Paragraph { visible: !!task.status; text: task.status }
    GlassButton {
        width: parent.width; selected: true; accent: pilot.accent; height: 52; enabled: !!request.text.trim()
        label: task.busy ? Theme.tr("Cancelar") : pilot.plan.token ? Theme.tr("Ejecutar plan") : Theme.tr("Revisar plan")
        symbol: task.busy ? "x" : "sparkle"
        onClicked: if (task.busy) task.cancel(); else pilot.run()
    }
    ListRow {
        width: parent.width; visible: !!pilot.result.folder; title: Theme.tr("Ver resultado"); symbol: "folder"
        subtitle: pilot.result.folder || ""
        onClicked: Theme.shell.openApp("files", null, {path:pilot.result.folder})
    }
    ListRow {
        width: parent.width; visible: !!pilot.result.album; title: Theme.tr("Ver álbum"); symbol: "images-square"
        onClicked: Theme.shell.openApp("gallery", null, {album:pilot.result.album})
    }
}
