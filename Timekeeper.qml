import QtQuick
import QtMultimedia
import "BeyondUI"

Item {
    id: clock
    visible: false
    property date now: new Date()
    property var alarms: Theme.load("alarms", [])
    property var timerState: Theme.load("timer", { end: 0, remaining: 0, duration: 300 })
    property string ringing: Theme.load("ringing", "")
    property double snooze: Theme.load("snooze", 0)
    property bool resumeMusic: false
    readonly property int seconds: timerState.end
            ? Math.max(0, Math.ceil((timerState.end - now.getTime()) / 1000))
            : timerState.remaining
    signal alert()

    function setAlarms(list) {
        if (Theme.save("alarms", list)) alarms = list
    }
    function setTimer(end, remaining, duration) {
        timerState = {end: end, remaining: remaining, duration: duration}
        Theme.save("timer", timerState)
    }
    function startTimer(seconds) {
        now = new Date()
        setTimer(now.getTime() + seconds * 1000, 0, timerState.remaining ? timerState.duration : seconds)
    }
    function pauseTimer() {
        setTimer(0, Math.max(1, Math.ceil((timerState.end - Date.now()) / 1000)), timerState.duration)
    }
    function resetTimer() { setTimer(0, 0, timerState.duration) }
    function ring(label) {
        if (!ringing && Theme.shell.player.playing) {
            resumeMusic = true
            Theme.shell.player.toggle()
        }
        ringing = label
        Theme.save("ringing", label)
        alert()
    }
    function silence(later) {
        if (later) {
            snooze = Date.now() + 5 * 60 * 1000
            Theme.save("snooze", snooze)
        }
        ringing = ""
        Theme.save("ringing", "")
        if (resumeMusic && !Theme.shell.player.playing) Theme.shell.player.toggle()
        resumeMusic = false
    }
    function tick() {
        now = new Date()
        if (timerState.end && now.getTime() >= timerState.end) {
            resetTimer()
            ring("Temporizador")
        }
        if (snooze && now.getTime() >= snooze) {
            snooze = 0
            Theme.save("snooze", 0)
            ring("Alarma pospuesta")
        }
        const time = Qt.formatTime(now, "HH:mm")
        const date = Qt.formatDate(now, "yyyy-MM-dd")
        const due = alarms.filter(a => a.enabled && a.time === time && a.last !== date)
        if (due.length) {
            setAlarms(alarms.map(a => due.indexOf(a) < 0 ? a : Object.assign({}, a, {last: date})))
            ring("Alarma · " + time)
        }
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: clock.tick() }
    Loader {
        active: !!clock.ringing
        sourceComponent: SoundEffect {
            source: "assets/alarm.wav"
            loops: SoundEffect.Infinite
            volume: 0.85
            Component.onCompleted: play()
        }
    }
}
