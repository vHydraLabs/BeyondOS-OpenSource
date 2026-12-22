import QtQuick
import "../BeyondUI"

AppPage {
    id: mind
    property int tab: 0
    property var activity: []
    property var memory: ({})
    property string reportFolder
    readonly property alias notebook: book
    readonly property alias agent: pilot
    title: ["Mind Space", "Notebook", "Mind Pilot", "Actividad de IA"][tab]
    action: tab === 3 ? "download-simple" : "plus"
    accent: Theme.options.autoAccent ? Theme.accent : "#c1b8ff"
    offset: scroll.contentY
    onTriggered: {
        if (tab === 3) report.start("report", {})
        else { tab = 1; book.newText("") }
    }
    function view(result) {
        memory = result
        detail.show()
    }
    function importMedia(kind) {
        if (book.busy) { Theme.shell.notify("Espera a que termine la transcripción"); return }
        picker.pick(kind)
    }
    onTabChanged: {
        scroll.contentY = 0
        mind.forceActiveFocus()
        if (tab === 3) jobs.recent()
    }
    onOpened: payload => {
        tab = payload.tab || 0
        if (payload.text !== undefined) book.newText(payload.text)
        if (payload.folder) pilot.openFolder(payload.folder)
        if (payload.media) book.transcribe(payload.media)
    }
    Connections {
        target: jobs
        function onActivityChanged() { if (mind.tab === 3) jobs.recent() }
        function onRecentReady(entries) { mind.activity = entries }
    }
    Job {
        id: report
        onDone: result => { mind.reportFolder = result.folder; Theme.shell.notify(result.message) }
        onError: message => Theme.shell.notify(message)
    }

    ElasticView {
        id: scroll
        anchors.fill: parent; bottomMargin: tabs.visible ? 86 : 4
        contentHeight: stack.implicitHeight + 20
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 12
            Column {
                width: parent.width; spacing: 12; visible: mind.tab === 0
                GlassCard {
                    width: parent.width; height: intro.implicitHeight + 36
                    tint: "#f93c3550"; tintEnd: "#fa292832"
                    Column {
                        id: intro
                        x: 18; y: 18; width: parent.width - 36; spacing: 10
                        Glyph { width: 42; symbol: "brain"; ink: mind.accent }
                        Label { text: Theme.tr("Guarda lo que ves"); font.pixelSize: 22; font.weight: Font.DemiBold }
                        Paragraph { text: Theme.tr("Desliza tres dedos hacia arriba sobre una receta o un artículo. En Vídeo se resume el audio en español.") }
                        Row {
                            spacing: 8
                            GlassButton {
                                symbol: "note-pencil"; label: Theme.tr("Texto"); selected: true; accent: mind.accent
                                onClicked: mind.tab = 1
                            }
                            GlassButton { symbol: "film-strip"; label: Theme.tr("Vídeo"); onClicked: mind.importMedia("video") }
                        }
                    }
                }
                GlassField {
                    id: query
                    width: parent.width; symbol: "magnifying-glass"; hint: Theme.tr("Buscar por texto o tema")
                    onAccepted: mind.forceActiveFocus()
                }
                Paragraph {
                    visible: !matches.count
                    text: query.text ? Theme.tr("Sin resultados") : Theme.tr("Los resúmenes guardados aparecerán aquí.")
                }
                Repeater {
                    id: matches
                    model: Theme.shell.memories.filter(m => (m.text + " " + m.tags.join(" ")).toLowerCase().includes(query.text.toLowerCase())).slice(0,80)
                    GlassCard {
                        id: card
                        required property var modelData
                        width: stack.width; height: 152; interactive: true
                        onClicked: mind.view(modelData)
                        Column {
                            x: 16; y: 14; width: parent.width - 32; spacing: 6
                            Label {
                                width: parent.width; font.pixelSize: 12; color: mind.accent
                                text: Qt.formatDateTime(new Date(card.modelData.saved), "dd/MM  ·  HH:mm") + "     " + card.modelData.tags.join("  ·  ")
                            }
                            Label { width: parent.width; text: card.modelData.title; font.pixelSize: 17; font.weight: Font.DemiBold }
                            Label {
                                width: parent.width; text: card.modelData.summary; color: Theme.secondary
                                wrapMode: Text.Wrap; maximumLineCount: 3
                            }
                        }
                    }
                }
            }
            Notebook {
                id: book
                width: parent.width; visible: mind.tab === 1; accent: mind.accent
                onImportAudio: mind.importMedia("audio")
                onBlur: mind.forceActiveFocus()
                onShowResult: result => mind.view(result)
            }
            Pilot { id: pilot; width: parent.width; visible: mind.tab === 2; accent: mind.accent; onBlur: mind.forceActiveFocus() }
            Column {
                width: parent.width; spacing: 10; visible: mind.tab === 3
                Paragraph {
                    text: Theme.tr("Consulta los últimos 100 accesos. El informe completo incluye fecha, hora y tipo de dato. El procesamiento se realiza en el dispositivo.")
                }
                GlassButton {
                    width: parent.width; selected: true; accent: mind.accent; symbol: "download-simple"
                    label: Theme.tr("Exportar informe JSON"); enabled: !report.busy
                    onClicked: report.start("report", {})
                }
                GlassButton {
                    visible: !!mind.reportFolder; width: parent.width; label: Theme.tr("Abrir en Archivos"); symbol: "folder"
                    onClicked: Theme.shell.openApp("files", null, {path:mind.reportFolder})
                }
                Paragraph { visible: !mind.activity.length; text: Theme.tr("Aún no hay actividad registrada.") }
                Repeater {
                    model: mind.tab === 3 ? mind.activity : []
                    ListRow {
                        required property var modelData
                        width: stack.width; symbol: "shield-check"; ink: mind.accent; trailing: ""
                        interactive: false
                        title: modelData.feature + "  ·  " + modelData.data
                        subtitle: modelData.stamp.replace("T"," ")
                    }
                }
            }
        }
    }
    FloatingTabs {
        id: tabs
        view: scroll
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        visible: !Theme.shell.input
        choices: [["brain","Espacio"],["microphone","Notebook"],["sparkle","Agente"],["eye","Actividad"]]
        current: mind.tab; accent: mind.accent
        onPicked: i => mind.tab = i
    }
    sheets: [
        MediaPicker {
            id: picker; page: mind
            onChosen: media => { mind.tab = 1; book.transcribe(media) }
        },
        GlassSheet {
            id: detail; page: mind; full: true
            title: Theme.tr("Resumen"); action: "note-pencil"
            onTriggered: Theme.shell.openApp("notes", null, {title:mind.memory.title, body:mind.memory.summary + "\n\n" + mind.memory.text})
            ElasticView {
                anchors.fill: parent; contentHeight: detailStack.implicitHeight + 20
                Column {
                    id: detailStack
                    width: parent.width - 40; x: 20; spacing: 16
                    Paragraph { text: mind.memory.summary || ""; font.pixelSize: 19; color: "white" }
                    Label { text: Theme.tr("Posibles tareas"); visible: tasks.count > 0; color: mind.accent; font.weight: Font.DemiBold }
                    Repeater {
                        id: tasks
                        model: mind.memory.actions || []
                        GlassCard {
                            required property string modelData
                            width: detailStack.width; height: Math.max(60, line.implicitHeight + 28)
                            interactive: true
                            readonly property bool added: Theme.shell.agenda.some(item => item.text === modelData)
                            onClicked: {
                                if (added) return
                                const next = [{id:Date.now(), text:modelData, done:false, date:""}].concat(Theme.shell.agenda)
                                if (Theme.save("agenda",next)) Theme.shell.agenda = next
                            }
                            Paragraph { id: line; x: 16; y: 14; width: parent.width - 72; text: parent.modelData }
                            Glyph { x: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; symbol: parent.added ? "check" : "plus"; ink: mind.accent }
                        }
                    }
                    Label { text: "Original"; color: mind.accent; font.weight: Font.DemiBold }
                    Paragraph { text: mind.memory.text || "" }
                    GlassButton {
                        label: Theme.tr("Quitar de Mind Space"); symbol: "trash-simple"; ink: Theme.danger; visible: !!mind.memory.saved
                        onClicked: {
                            const keep = Theme.shell.memories.filter(m => m.saved !== mind.memory.saved)
                            if (Theme.save("memories",keep)) { Theme.shell.memories = keep; detail.dismiss() }
                        }
                    }
                }
            }
        }
    ]
}
