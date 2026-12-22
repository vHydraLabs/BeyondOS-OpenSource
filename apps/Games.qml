import QtQuick
import "../BeyondUI"

AppPage {
    id: games
    title: Theme.tr("Juegos"); action: "camera"; offset: scroll.contentY
    property bool esports: Theme.load("esports", false)
    property var entries: []
    property int score: Theme.load("pulseBest", 0)
    property int phase: 0
    property double startTime: 0
    property string result: ""
    property int trial: 0
    accent: esports ? "#c5f96d" : "#b8afff"
    function reset() { delay.stop(); phase = 0 }
    function tap() {
        if (phase === 0) {
            phase = 1
            result = ""
            delay.interval = Math.round(1500 + Math.random()*2800)
            delay.start()
        } else if (phase === 1) {
            result = "Te adelantaste"
            reset()
        } else {
            const ms = Date.now()-startTime
            result = ms + " ms"
            trial++
            if (!score || ms < score) { score = ms; Theme.save("pulseBest", ms) }
            reset()
        }
    }
    function screenshot() {
        const screen = games
        const longSide = 2048
        const size = Qt.size(Math.round(longSide*screen.width/screen.height), longSide)
        if (!screen.grabToImage(res => library.saveDrawing(res.image), size))
            Theme.shell.notify("No se pudo obtener la captura.")
    }
    onTriggered: screenshot()
    onForegroundChanged: if (!foreground) reset()
    Timer {
        id: delay
        onTriggered: { games.phase = 2; games.startTime = Date.now() }
    }
    Component.onCompleted: backend.refreshApps()
    Connections {
        target: backend
        function onAppsReady(list) { games.entries = list.filter(a => a.game) }
    }
    ElasticView {
        id: scroll
        anchors.fill: parent; contentHeight: stack.implicitHeight + 30
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 15
            GroupCard {
                ActionRow {
                    title: Theme.tr("Tema Esports"); symbol: "game-controller"; ink: games.accent; toggle: true; checked: games.esports
                    onClicked: { games.esports = !games.esports; Theme.save("esports", games.esports) }
                }
            }
            GlassCard {
                width: parent.width; height: 321
                tint: games.esports ? "#ed212d20" : "#f1373157"
                tintEnd: "#ed24242b"
                Label { x: 22; y: 18; text: Theme.tr("Pulso"); font.pixelSize: 26; font.weight: Font.DemiBold }
                Label {
                    anchors { right: parent.right; rightMargin: 22 }
                    y: 25; font.pixelSize: 14; text: games.score ? Theme.tr("Récord · ") + games.score + " ms" : Theme.tr("Reflejos"); color: games.accent
                }
                Rectangle {
                    id: target
                    y: 75; anchors.horizontalCenter: parent.horizontalCenter; width: 155; height: 155; radius: 78
                    color: games.phase === 2 ? games.accent : games.phase === 1 ? "#e38979" : "#20ffffff"
                    border.width: 2; border.color: games.phase ? "transparent" : games.accent
                    scale: tap.pressed ? 0.96 : games.phase === 2 ? 1.08 : 1
                    Behavior on scale { SpringAnimation { spring: 6; damping: 0.32; epsilon: 0.001 } }
                    Label {
                        anchors.centerIn: parent
                        text: games.phase === 1 ? Theme.tr("Espera") : games.phase === 2 ? Theme.tr("¡Ahora!") : games.result || Theme.tr("Iniciar")
                        font.pixelSize: text.length > 9 ? 16 : 23; font.weight: Font.DemiBold
                        color: games.phase ? "#132118" : "white"
                    }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: tap; onTapped: games.tap() }
                }
                Paragraph {
                    x: 22; width: parent.width - 44; y: 250
                    horizontalAlignment: Text.AlignHCenter
                    text: games.phase === 0 && games.result ? Theme.tr("Toca para volver a jugar.") : Theme.tr("Toca el círculo en cuanto cambie de color. Evita adelantarte.")
                }
            }
            GroupCard {
                ActionRow {
                    title: Theme.tr("Captura 2K"); symbol: "camera"; ink: games.accent
                    subtitle: Theme.tr("Guarda la partida en Galería"); onClicked: games.screenshot()
                }
                Repeater {
                    model: games.entries
                    ActionRow {
                        required property var modelData
                        title: modelData.name; symbol: "game-controller"; ink: games.accent
                        onClicked: Theme.shell.launchExternal(modelData, Qt.point(width/2, height/2))
                    }
                }
            }
        }
    }
}
