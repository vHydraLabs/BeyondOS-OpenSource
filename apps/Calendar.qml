import QtQuick
import "../BeyondUI"

AppPage {
    id: calendar
    title: Theme.tr("Calendario"); action: "calendar-blank"; accent: Theme.options.autoAccent ? Theme.accent : "#ffadb6"
    property date date: new Date()
    property string selected: Qt.formatDate(date, "yyyy-MM-dd")
    onTriggered: date = new Date()
    offset: agenda.offset
    // En PC: el mes a la izquierda, a toda altura, y la agenda del día a la derecha.
    readonly property bool wide: Theme.shell.desktopMode && width >= 640
    readonly property real column: wide ? Math.round(width * 0.62) : width

    GlassCard {
        id: month
        visible: !Theme.shell.input
        x: 16; width: calendar.column - 32
        height: !visible ? 0 : calendar.wide ? Math.max(0, parent.height - 16) : Math.min(356, calendar.height * 0.5)
        GlassButton {
            x: 12; y: 12; width: 40; height: 40; symbol: "caret-left"
            onClicked: calendar.date = new Date(calendar.date.getFullYear(), calendar.date.getMonth()-1, 1)
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter; y: 20
            font.pixelSize: 18; font.weight: Font.DemiBold
            text: calendar.date.toLocaleDateString(Theme.locale, "MMMM yyyy")
        }
        GlassButton {
            anchors.right: parent.right; anchors.rightMargin: 12; y: 12; width: 40; height: 40; symbol: "caret-right"
            onClicked: calendar.date = new Date(calendar.date.getFullYear(), calendar.date.getMonth()+1, 1)
        }
        Grid {
            x: 10; y: 64; columns: 7
            Repeater {
                model: 49
                Item {
                    id: cell
                    required property int index
                    property int day: index - 6 - (new Date(calendar.date.getFullYear(), calendar.date.getMonth(), 1).getDay() + 6) % 7
                    property bool valid: index > 6 && day > 0 && day <= new Date(calendar.date.getFullYear(),calendar.date.getMonth()+1,0).getDate()
                    property date stamp: new Date(calendar.date.getFullYear(), calendar.date.getMonth(), day)
                    width: (month.width - 20) / 7; height: Math.max(1, (month.height - 74) / 7)
                    Rectangle {
                        anchors.centerIn: parent; width: Math.min(34,parent.height - 2); height: width; radius: width / 2
                        color: calendar.accent; visible: cell.valid && cell.day === calendar.date.getDate()
                        scale: tap.pressed ? 0.96 : 1
                        Behavior on scale { SpringAnimation { spring: 5; damping: 0.3; epsilon: 0.001 } }
                    }
                    Label {
                        anchors.centerIn: parent
                        text: cell.index < 7 ? "LMXJVSD"[cell.index] : cell.valid ? cell.day : ""
                        font.pixelSize: cell.index < 7 ? 12 : 14
                        color: cell.index < 7 ? Theme.secondary : cell.day === calendar.date.getDate() ? "#202438" : Theme.text
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 5
                        width: 4; height: 4; radius: 2; color: Theme.accent
                        visible: cell.valid && Theme.shell.agenda.some(t => t.date === Qt.formatDate(cell.stamp, "yyyy-MM-dd") && !t.done)
                    }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: tap; enabled: cell.valid; onTapped: calendar.date = cell.stamp }
                }
            }
        }
    }
    Label {
        x: calendar.wide ? calendar.column + 4 : 20; y: calendar.wide ? 6 : month.height + 14; font.weight: Font.DemiBold
        text: calendar.date.toLocaleDateString(Theme.locale, Theme.longDate)
    }
    TaskList {
        id: agenda
        anchors { fill: parent; topMargin: calendar.wide ? 42 : month.height + 50; leftMargin: calendar.wide ? calendar.column : 16; rightMargin: 16 }
        day: calendar.selected
    }
}
