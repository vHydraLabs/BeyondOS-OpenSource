import QtQuick
import "../BeyondUI"

AppPage {
    id: app
    title: Theme.tr("Traductor"); accent: Theme.options.autoAccent ? Theme.accent : "#8ef1c8"
    offset: scroll.contentY
    action: "arrows-left-right"
    property int direction: 0
    property int tone: 0
    property string grammar
    property var history: Theme.load("translations", [])
    onOpened: data => {
        source.text = data.text || ""
        direction = data.direction || 0
        target.text = ""
        grammar = ""
        scroll.contentY = 0
    }
    onTriggered: {
        if (operation.busy) return
        if (!Motion.off) swap.restart()
        direction = 1 - direction
        if (target.text) source.text = target.text
        target.text = ""
        grammar = ""
    }
    function translate() {
        app.forceActiveFocus()
        grammar = ""
        target.text = ""
        operation.start("translate", {text:source.text, direction:direction ? "en_es" : "es_en",
                                    tone:["auto","formal","casual"][tone]})
    }
    // La traducción aparece escribiéndose; el texto completo queda igual al terminar.
    property string pending: ""
    property real typed: 1
    function reveal(text) {
        pending = text
        if (Motion.reduced) { target.text = text; return }
        typed = 0
        typing.duration = Motion.ms(Math.min(1600, 300 + text.length * 14))
        typing.restart()
    }
    onTypedChanged: if (typing.running) target.text = pending.slice(0, Math.ceil(pending.length * typed))
    NumberAnimation { id: typing; target: app; property: "typed"; from: 0; to: 1; onFinished: target.text = app.pending }
    Job {
        id: operation
        onDone: result => {
            app.reveal(result.text)
            app.grammar = result.grammar
            const pair = {from:source.text, to:result.text, direction:app.direction, tone:app.tone, grammar:app.grammar}
            app.history = [pair].concat(app.history.filter(p => p.from !== pair.from)).slice(0,20)
            Theme.save("translations", app.history)
            if (!app.foreground) Theme.shell.badge("translate",1)
        }
    }
    // Las dos cajas de idioma giran sobre sí mismas al intercambiar.
    property real spin: 0
    NumberAnimation { id: swap; target: app; property: "spin"; from: -180; to: 0; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 1.4 }
    ElasticView {
        id: scroll
        anchors.fill: parent
        contentHeight: stack.implicitHeight + 24
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 12
            Segments {
                width: parent.width; options: ["Español  →  Inglés", "Inglés  →  Español"]
                selected: app.direction; accent: app.accent; enabled: !operation.busy
                onPicked: i => { if (app.direction !== i) app.triggered() }
            }
            TextBox {
                transform: Rotation { origin.x: source.width / 2; origin.y: source.height / 2; axis { x: 1; y: 0; z: 0 } angle: app.spin }
                id: source
                width: parent.width; height: 146
                hint: Theme.tr("Escribe o pega el texto"); readOnly: operation.busy
                pointSize: 19
            }
            Segments {
                width: parent.width; options: ["Original", "Formal", "Informal"]
                selected: app.tone; accent: app.accent; enabled: !operation.busy
                onPicked: i => app.tone = i
            }
            GlassButton {
                width: parent.width; height: 54; selected: true; accent: app.accent
                label: operation.busy ? Theme.tr("Cancelar") : Theme.tr("Traducir")
                symbol: operation.busy ? "x" : "translate"
                enabled: operation.busy || !!source.text.trim()
                onClicked: if (operation.busy) operation.cancel(); else app.translate()
            }
            Paragraph {
                visible: !!operation.status || !target.text
                text: operation.status || Theme.tr("El primer uso descarga el modelo del idioma. El texto se traduce en este dispositivo.")
            }
            GlassCard {
                visible: !!target.text; width: parent.width; height: resultStack.implicitHeight + 32
                tint: "#f61d3c34"
                Column {
                    id: resultStack
                    y: 16; x: 16; width: parent.width - 32; spacing: 14
                    TextEdit {
                        id: target
                        width: parent.width; readOnly: true; textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap; font.family: Theme.font; font.pixelSize: 20
                        color: Theme.text; selectByMouse: true
                    }
                    Paragraph { text: app.grammar }
                    Row {
                        spacing: 7
                        GlassButton { label: Theme.tr("Copiar"); onClicked: { target.selectAll(); target.copy(); target.deselect(); Theme.shell.notify("Traducción copiada") } }
                        GlassButton {
                            symbol: "note-pencil"; label: Theme.tr("Guardar en Notas")
                            onClicked: Theme.shell.openApp("notes", null, {title:Theme.tr("Traducción"), body:target.text})
                        }
                    }
                }
            }
            Row {
                width: parent.width; visible: app.history.length
                Label { width: parent.width - 46; height: 46; text: Theme.tr("Recientes"); font.pixelSize: 18; font.weight: Font.DemiBold }
                GlassButton { symbol: "trash-simple"; onClicked: { app.history = []; Theme.save("translations", []) } }
            }
            Repeater {
                model: app.history
                ListRow {
                    required property var modelData
                    width: stack.width; symbol: "translate"; title: modelData.from; subtitle: modelData.to
                    ink: app.accent; enabled: !operation.busy
                    onClicked: {
                        app.direction = modelData.direction; app.tone = modelData.tone
                        app.grammar = modelData.grammar; source.text = modelData.from; target.text = modelData.to
                        scroll.contentY = 0
                    }
                }
            }
        }
    }
}
