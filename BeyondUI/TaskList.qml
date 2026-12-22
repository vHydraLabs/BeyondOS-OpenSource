import QtQuick

Item {
    id: panel
    property string day: ""
    property bool showDone: true
    readonly property real offset: list.offset
    function commit(data) {
        if (Theme.save("agenda", data)) Theme.shell.agenda = data
    }
    function add() {
        const value = draft.text.trim()
        if (!value) return
        commit([{id:Date.now(), text:value, done:false, date:day}].concat(Theme.shell.agenda))
        draft.text = ""
        panel.forceActiveFocus()
    }
    GlassField {
        id: draft
        width: parent.width - 60; height: 48
        hint: panel.day ? Theme.tr("Tarea para este día") : Theme.tr("Añadir tarea")
        onAccepted: panel.add()
    }
    GlassButton {
        anchors.right: parent.right; width: 48; height: 48
        selected: true; symbol: "plus"; enabled: !!draft.text.trim()
        onClicked: panel.add()
    }
    ElasticList {
        id: list
        anchors.fill: parent; anchors.topMargin: 62
        model: Theme.shell.agenda.filter(t => (!panel.day || t.date === panel.day) && (panel.showDone || !t.done))
        delegate: GlassCard {
            id: card
            required property var modelData
            width: list.width; height: 68; interactive: true; radius: 22
            onClicked: panel.commit(Theme.shell.agenda.map(t => t.id === modelData.id ? Object.assign({}, t, {done:!t.done}) : t))
            Rectangle {
                x: 16; anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26; radius: 13; border.width: 1; border.color: Theme.accent
                color: card.modelData.done ? Theme.accent : "transparent"
                Behavior on color { ColorAnimation { duration: 180 } }
                Glyph { visible: card.modelData.done; anchors.centerIn: parent; width: 17; symbol: "check"; ink: "#153949" }
            }
            Column {
                x: 54; width: parent.width - 116; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                Label { width: parent.width; text: card.modelData.text; font.strikeout: card.modelData.done }
                Label {
                    visible: !!card.modelData.date && !panel.day
                    text: card.modelData.date || ""; font.pixelSize: 12; color: Theme.secondary
                }
            }
            GlassButton {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 40; height: 40; symbol: "trash-simple"; iconSize: 18; ink: Theme.danger
                onClicked: panel.commit(Theme.shell.agenda.filter(t => t.id !== card.modelData.id))
            }
        }
        Label {
            anchors.centerIn: parent; visible: !list.count && list.height > 50
            text: panel.day ? Theme.tr("Sin tareas para este día") : Theme.tr("No tienes tareas pendientes")
            color: Theme.secondary; font.pixelSize: 14
        }
    }
}
