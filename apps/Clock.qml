import QtQuick
import "../BeyondUI"

AppPage {
    id: clockPage
    property var clock: Theme.shell.clock
    property int tab: 0
    readonly property bool wide: Theme.shell.desktopMode && width >= 640
    readonly property real side: wide ? 220 : 0
    property int editIndex: -1
    property var stopwatch: Theme.load("stopwatch", {start:0, elapsed:0, laps:[]})
    property double elapsed: stopwatch.elapsed
    readonly property bool counting: !!(clock.timerState.end || clock.timerState.remaining)
    title: ["Alarmas", Theme.tr("Temporizador"), Theme.tr("Cronómetro")][tab]
    action: tab === 0 ? "plus" : ""
    accent: Theme.options.autoAccent ? Theme.accent : "#ffcc91"
    glassView: tab === 0 ? alarms : null
    offset: tab === 0 ? alarms.offset : 0
    onTriggered: edit(-1)
    function edit(index) {
        editIndex = index
        const alarm = clock.alarms[index]
        const near = new Date(Date.now() + 60000)
        alarmTime.h = alarm ? Number(alarm.time.slice(0,2)) : near.getHours()
        alarmTime.m = alarm ? Number(alarm.time.slice(3)) : near.getMinutes()
        editor.show()
    }
    function saveAlarm() {
        const time = Theme.two(alarmTime.h) + ":" + Theme.two(alarmTime.m)
        const alarms = clock.alarms.slice()
        if (editIndex >= 0) alarms.splice(editIndex,1)
        const unique = alarms.filter(item => item.time !== time)
        unique.push({time:time, enabled:true})
        clock.setAlarms(unique.sort((a,b) => a.time.localeCompare(b.time)))
        editor.dismiss()
    }
    function toggleAlarm(index) {
        const alarms = clock.alarms.slice()
        alarms[index] = Object.assign({}, alarms[index], {enabled: !alarms[index].enabled})
        clock.setAlarms(alarms)
    }
    function format(s) {
        return Theme.two(Math.floor(s / 3600)) + ":" + Theme.two(Math.floor(s / 60) % 60) + ":" + Theme.two(s % 60)
    }
    function updateStopwatch(start, ms, laps) {
        stopwatch = {start:start, elapsed:ms, laps:laps}
        elapsed = ms
        Theme.save("stopwatch", stopwatch)
    }
    function measure() {
        return stopwatch.elapsed + (stopwatch.start ? Date.now() - stopwatch.start : 0)
    }
    function chrono(ms) {
        return format(Math.floor(ms / 1000)) + "," + Theme.two(Math.floor(ms / 10) % 100)
    }
    Timer {
        interval: 40; repeat: true; triggeredOnStart: true
        running: clockPage.foreground && clockPage.tab === 2 && !!clockPage.stopwatch.start
        onTriggered: clockPage.elapsed = clockPage.measure()
    }

    SideBar {
        visible: clockPage.wide; x: 12; y: 8
        accent: clockPage.accent; current: clockPage.tab
        choices: [["alarm","Alarmas"],["clock-countdown","Temporizador"],["timer","Cronómetro"]]
        onPicked: value => clockPage.tab = value
    }
    Item {
        x: clockPage.side + Math.max(0, (parent.width - clockPage.side - width) / 2)
        width: Math.min(clockPage.wide ? 640 : parent.width, parent.width - clockPage.side)
        height: parent.height - (clockPage.tab === 0 || clockPage.wide ? 0 : 88)
        ElasticList {
            id: alarms
            bottomMargin: 96
            visible: clockPage.tab === 0
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
            model: clockPage.clock.alarms
            header: Item {
                width: alarms.width; height: 172
                GlassCard {
                    width: parent.width; height: 156; radius: 32
                    tint: "#fa393230"; tintEnd: "#fa282729"
                    Label {
                        y: 9; anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 64; font.weight: Font.Light
                        text: Qt.formatTime(clockPage.clock.now, "HH:mm")
                    }
                    Label {
                        y: 107; anchors.horizontalCenter: parent.horizontalCenter
                        text: clockPage.clock.now.toLocaleDateString(Theme.locale, Theme.longDate)
                    }
                }
            }
            delegate: GlassCard {
                required property var modelData
                required property int index
                width: alarms.width; height: 88; interactive: true
                onClicked: clockPage.edit(index)
                Column {
                    x: 22; anchors.verticalCenter: parent.verticalCenter
                    Label { text: modelData.time; font.pixelSize: 31; color: modelData.enabled ? Theme.text : Theme.secondary }
                    Label { text: Theme.tr("Todos los días"); font.pixelSize: 12; color: Theme.secondary }
                }
                GlassButton {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    width: 80; height: 44
                    selected: modelData.enabled; accent: clockPage.accent
                    label: modelData.enabled ? Theme.tr("Activa") : Theme.tr("Inactiva"); fontSize: 12
                    onClicked: clockPage.toggleAlarm(index)
                }
            }
            footer: Item {
                width: alarms.width; height: 98
                GlassButton {
                    anchors.centerIn: parent; selected: true; accent: clockPage.accent
                    symbol: "plus"; label: Theme.tr("Nueva alarma"); onClicked: clockPage.edit(-1)
                }
            }
        }
        Column {
            visible: clockPage.tab === 1
            anchors.centerIn: parent; width: parent.width - 40; spacing: 22
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: clockPage.format(clockPage.counting ? clockPage.clock.seconds : duration.duration)
                font.pixelSize: Math.min(58, parent.width / 5.8); font.weight: Font.Light
            }
            TimePicker {
                id: duration
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(336, parent.width); seconds: true
                visible: !clockPage.counting
                Component.onCompleted: setDuration(clockPage.clock.timerState.duration)
            }
            Rectangle {
                width: parent.width; height: 8; radius: 4; color: "#3fffffff"
                visible: clockPage.counting
                Rectangle {
                    width: parent.width * clockPage.clock.seconds / Math.max(1, clockPage.clock.timerState.duration)
                    height: parent.height; radius: 4; color: clockPage.accent
                    Behavior on width { NumberAnimation { duration: 300 } }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                GlassButton {
                    visible: clockPage.counting; symbol: "arrow-counter-clockwise"; label: Theme.tr("Cancelar")
                    onClicked: clockPage.clock.resetTimer()
                }
                GlassButton {
                    selected: true; accent: clockPage.accent
                    enabled: clockPage.counting || duration.duration > 0
                    label: clockPage.clock.timerState.end ? Theme.tr("Pausar") : clockPage.counting ? Theme.tr("Reanudar") : Theme.tr("Iniciar")
                    onClicked: {
                        if (clockPage.clock.timerState.end) clockPage.clock.pauseTimer()
                        else clockPage.clock.startTimer(clockPage.clock.timerState.remaining || duration.duration)
                    }
                }
            }
        }
        Item {
            anchors.fill: parent; visible: clockPage.tab === 2
            Label {
                x: 18; y: 36; width: parent.width - 36; horizontalAlignment: Text.AlignHCenter
                text: clockPage.chrono(clockPage.elapsed)
                font.pixelSize: 54; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 28; font.weight: Font.Light
            }
            Row {
                y: 140; anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
                GlassButton {
                    label: clockPage.stopwatch.start ? Theme.tr("Vuelta") : Theme.tr("Reiniciar")
                    onClicked: {
                        const state = clockPage.stopwatch
                        if (!state.start) clockPage.updateStopwatch(0,0,[])
                        else clockPage.updateStopwatch(state.start, state.elapsed, [clockPage.measure()].concat(state.laps).slice(0,100))
                    }
                }
                GlassButton {
                    selected: true; accent: clockPage.accent; label: clockPage.stopwatch.start ? Theme.tr("Pausar") : Theme.tr("Iniciar")
                    onClicked: clockPage.updateStopwatch(clockPage.stopwatch.start ? 0 : Date.now(), clockPage.measure(), clockPage.stopwatch.laps)
                }
            }
            ElasticList {
                id: laps
                anchors { fill: parent; topMargin: 214; leftMargin: 18; rightMargin: 18 }
                model: clockPage.stopwatch.laps
                delegate: ListRow {
                    required property int index
                    required property double modelData
                    width: laps.width; title: clockPage.chrono(modelData); subtitle: Theme.tr("Vuelta ") + (laps.count - index)
                    symbol: "timer"; trailing: ""; interactive: false
                }
            }
        }
    }
    FloatingTabs {
        visible: !clockPage.wide
        view: clockPage.glassView
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        accent: clockPage.accent; current: clockPage.tab
        choices: [["alarm","Alarmas"],["clock-countdown","Temporizador"],["timer","Cronómetro"]]
        onPicked: value => clockPage.tab = value
    }

    sheets: GlassSheet {
        id: editor
        page: clockPage; title: clockPage.editIndex < 0 ? Theme.tr("Nueva alarma") : Theme.tr("Editar alarma")
        sheetHeight: 370
        TimePicker { id: alarmTime; y: 12; anchors.horizontalCenter: parent.horizontalCenter; width: 220 }
        Row {
            y: 206; anchors.horizontalCenter: parent.horizontalCenter; spacing: 12
            GlassButton {
                visible: clockPage.editIndex >= 0; label: Theme.tr("Eliminar"); ink: Theme.danger
                onClicked: {
                    const alarms = clockPage.clock.alarms.slice()
                    alarms.splice(clockPage.editIndex,1)
                    clockPage.clock.setAlarms(alarms)
                    editor.dismiss()
                }
            }
            GlassButton { label: Theme.tr("Guardar"); symbol: "check"; selected: true; accent: clockPage.accent; onClicked: clockPage.saveAlarm() }
        }
    }
}
