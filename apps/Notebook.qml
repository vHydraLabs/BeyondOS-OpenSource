import QtQuick
import "../BeyondUI"

Column {
    id: notebook
    required property color accent
    property var result: ({})
    property string liveText
    readonly property bool recording: work.busy && work.action === "record"
    readonly property bool busy: work.busy
    property int mode: 0
    property alias content: source.text
    signal importAudio()
    signal blur()
    signal showResult(var result)
    spacing: 12

    function newText(text) {
        if (work.busy) return
        result = {}
        source.text = text
        work.status = ""
        mode = 0
    }
    function transcribe(item) {
        if (work.busy) return
        liveText = ""
        work.start("transcribe", {path:item.path})
    }
    function generate() {
        blur()
        work.start(mode ? "write" : "summary", {text:source.text, kind:["", "minutes", "mail", "list"][mode]})
    }
    Job {
        id: work
        onPartial: text => notebook.liveText = text
        onBusyChanged: if (action === "record") Theme.shell.recording = busy ? ticket : 0
        onDone: data => {
            notebook.liveText = ""
            if (action === "transcribe" || action === "record") source.text = data.text
            notebook.result = data
            if (action !== "write") Theme.shell.keep(data)
            if (!notebook.visible) Theme.shell.notify("Resumen disponible en Mind Space")
        }
        onError: message => { notebook.liveText = ""; Theme.shell.notify(message) }
    }
    Component.onDestruction: if (recording && Theme.shell) Theme.shell.recording = 0
    Row {
        width: parent.width; spacing: 8
        GlassButton {
            width: (parent.width - 8) / 2; height: 52; symbol: notebook.recording ? "stop" : "microphone"
            label: notebook.recording ? Theme.tr("Finalizar") : Theme.tr("Grabar"); enabled: !work.busy || notebook.recording
            selected: true; accent: notebook.recording ? "#ffaba7" : notebook.accent
            onClicked: {
                notebook.blur()
                if (notebook.recording) work.finish()
                else work.start("record", {})
            }
        }
        GlassButton {
            width: (parent.width - 8) / 2; height: 52
            label: Theme.tr("Transcribir"); symbol: "waveform"; enabled: !work.busy
            onClicked: notebook.importAudio()
        }
    }
    Paragraph {
        text: work.status || Theme.tr("Graba con permiso de los participantes. El primer uso descarga los modelos de voz. Las etiquetas de hablantes son aproximadas.")
        color: work.busy ? notebook.accent : Theme.secondary
    }
    TextBox {
        id: source
        width: parent.width; height: 172; visible: !notebook.liveText
        readOnly: work.busy; hint: Theme.tr("Pega una nota, un artículo o una receta…")
    }
    Paragraph { visible: !!notebook.liveText; text: notebook.liveText; font.pixelSize: 17; color: "white" }
    Segments {
        width: parent.width; options: ["Resumen","Acta","Correo","Lista"]
        selected: notebook.mode; accent: notebook.accent; enabled: !work.busy
        onPicked: i => notebook.mode = i
    }
    GlassButton {
        width: parent.width; selected: true; accent: notebook.accent; symbol: "sparkle"
        label: work.busy ? Theme.tr("Cancelar") : notebook.mode === 0 ? Theme.tr("Resumir y guardar") : Theme.tr("Redactar")
        enabled: (work.busy && !notebook.recording) || (!work.busy && !!source.text.trim())
        onClicked: if (work.busy) work.cancel(); else notebook.generate()
    }
    GlassCard {
        width: parent.width; height: resultStack.implicitHeight + 32
        visible: !!notebook.result.text
        Column {
            id: resultStack
            x: 16; y: 16; width: parent.width - 32; spacing: 14
            Paragraph {
                id: output
                color: "white"; font.pixelSize: 16
                text: (work.action === "write" ? notebook.result.text : notebook.result.summary) || ""
            }
            Row {
                spacing: 8
                GlassButton { label: Theme.tr("Detalles"); onClicked: notebook.showResult(notebook.result) }
                GlassButton {
                    label: Theme.tr("A Notas"); symbol: "note-pencil"
                    onClicked: Theme.shell.openApp("notes", null, {title:notebook.result.title, body:output.text})
                }
            }
        }
    }
}
