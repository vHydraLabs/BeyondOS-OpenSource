import QtQuick
import "../BeyondUI"

AppPage {
    id: tasks
    title: Theme.tr("Tareas"); action: "calendar-dots"; accent: Theme.options.autoAccent ? Theme.accent : "#70e3cd"
    onTriggered: Theme.shell.openApp("calendar")
    offset: items.offset
    readonly property bool wide: Theme.shell.desktopMode && width >= 640
    SideBar {
        visible: tasks.wide; x: 12; y: 8
        accent: tasks.accent; current: filters.selected
        choices: [["check","Pendientes"],["squares-four","Todas"]]
        onPicked: index => filters.selected = index
    }
    Segments {
        id: filters
        visible: !tasks.wide
        x: 16; width: parent.width - 32
        options: ["Pendientes", "Todas"]
        onPicked: index => selected = index
    }
    TaskList {
        id: items
        anchors { fill: parent; leftMargin: tasks.wide ? 232 : 16; rightMargin: tasks.wide ? 24 : 16; topMargin: tasks.wide ? 8 : 68 }
        showDone: filters.selected === 1
    }
}
