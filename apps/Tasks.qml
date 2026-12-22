import QtQuick
import "../BeyondUI"

AppPage {
    id: tasks
    title: Theme.tr("Tareas"); action: "calendar-dots"; accent: Theme.options.autoAccent ? Theme.accent : "#70e3cd"
    onTriggered: Theme.shell.openApp("calendar")
    offset: items.offset
    Segments {
        id: filters
        x: 16; width: parent.width - 32
        options: ["Pendientes", "Todas"]
        onPicked: index => selected = index
    }
    TaskList {
        id: items
        anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 68 }
        showDone: filters.selected === 1
    }
}
