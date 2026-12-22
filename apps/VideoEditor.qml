import QtQuick
import QtMultimedia
import "../BeyondUI"

AppPage {
    id: editor
    title: Theme.tr("Vídeo"); action: "plus"; accent: Theme.options.autoAccent ? Theme.accent : "#ffb1a6"; offset: scroll.contentY
    property var movieItem: null
    property var saved: null
    property var sources: []
    property bool collage: false
    property real start: 0
    property real end: 1
    property int speed: 1
    property int rotationSteps: 0
    property bool uhd: false
    property string picking
    property real duration: player.duration / 1000
    readonly property var rates: [0.5,1,1.5,2]
    mindVideo: movieItem ? movieItem.path : ""
    function setClip(item) {
        player.stop()
        movieItem = item
        start = 0
        end = 1
        speed = 1
        rotationSteps = 0
        collage = false
        operation.status = ""
    }
    function pick(type) {
        picking = type
        player.pause()
        chooser.pick(type === "image" ? "image" : "video")
    }
    function run() {
        player.pause()
        if (collage) operation.start("montage", {paths:sources.map(a => a.path),uhd:uhd})
        else operation.start("movie", {path:movieItem.path, start:start*duration, end:end*duration,
                              speed:rates[speed], turn:rotationSteps, uhd:uhd})
    }
    onTriggered: pick(collage ? "video" : "main")
    onForegroundChanged: if (!foreground) player.pause()
    onOpened: data => { if (data.clip) setClip(data.clip) }
    Job {
        id: operation
        onDone: data => {
            editor.saved = data.item
            library.scanMedia("video")
            Theme.shell.notify(data.message)
        }
    }
    MediaPlayer {
        id: player
        audioOutput: AudioOutput {}
        videoOutput: preview
        source: editor.movieItem ? editor.movieItem.url : ""
        playbackRate: editor.rates[editor.speed]
        onPositionChanged: if (duration && position >= duration * editor.end && playbackState === MediaPlayer.PlayingState) {
            pause()
            position = duration * editor.start
        }
        onErrorOccurred: Theme.shell.notify("No se pudo abrir la pista de vídeo.")
    }
    ElasticView {
        id: scroll
        anchors.fill: parent; contentHeight: stack.implicitHeight + 34
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 12
            Segments {
                width: parent.width; options: ["Master Cut","Collage en movimiento"]
                selected: editor.collage ? 1 : 0; accent: editor.accent
                onPicked: i => { player.pause(); editor.collage = i === 1 }
            }
            Rectangle {
                width: parent.width; height: Math.min(300, width*0.72); radius: 28; color: "#0c0c0e"
                visible: !editor.collage
                RotatingStage {
                    anchors.fill: parent; anchors.margins: 6; turns: editor.rotationSteps
                    automatic: false
                    VideoOutput { id: preview; anchors.fill: parent }
                }
                GlassButton {
                    anchors.centerIn: parent; height: 56; tint: "#ad363638"
                    symbol: !editor.movieItem ? "film-strip" : player.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
                    label: editor.movieItem ? "" : Theme.tr("Elegir vídeo")
                    onClicked: {
                        if (!editor.movieItem) editor.pick("main")
                        else if (player.playbackState === MediaPlayer.PlayingState) player.pause()
                        else {
                            if (player.position < editor.start*player.duration || player.position >= editor.end*player.duration)
                                player.position = editor.start * player.duration
                            player.play()
                        }
                    }
                }
            }
            Column {
                width: parent.width; visible: !editor.collage && !!editor.movieItem; spacing: 10
                Row {
                    width: parent.width; spacing: 10
                    Segments {
                        width: parent.width - 66; options: ["0.5×","1×","1.5×","2×"]; selected: editor.speed; accent: editor.accent
                        onPicked: index => editor.speed = index
                    }
                    GlassButton {
                        width: 56; height: 52; symbol: "arrow-clockwise"; Accessible.name: Theme.tr("Girar 90 grados")
                        onClicked: editor.rotationSteps++
                    }
                }
                Repeater {
                    model: ["Inicio","Final"]
                    ControlsSlider {
                        required property string modelData
                        required property int index
                        width: parent.width; symbol: "scissors"; accent: editor.accent
                        label: modelData; value: index ? editor.end : editor.start
                        displayValue: (preview * editor.duration).toFixed(1) + " s"
                        onMoved: amount => {
                            player.pause()
                            if (index) editor.end = Math.max(editor.start + 0.01, amount)
                            else editor.start = Math.min(editor.end - 0.01, amount)
                            player.position = Math.round(player.duration*(index ? editor.end : editor.start))
                        }
                    }
                }
            }
            Column {
                width: parent.width; visible: editor.collage; spacing: 12
                Paragraph { text: Theme.tr("Combina de dos a cuatro fotos, Motion Photos o vídeos en una cuadrícula de seis segundos sin sonido.") }
                GroupCard {
                    Repeater {
                        model: editor.sources
                        ActionRow {
                            required property var modelData
                            required property int index
                            title: modelData.name; symbol: "film-strip"; trailing: "x"
                            preview: modelData.kind === "image" ? modelData.url : ""
                            onClicked: editor.sources = editor.sources.filter((a,i) => i !== index)
                        }
                    }
                }
                Row {
                    width: parent.width; spacing: 9; enabled: editor.sources.length < 4
                    GlassButton { width: (parent.width-9)/2; symbol: "image"; label: Theme.tr("Foto"); onClicked: editor.pick("image") }
                    GlassButton { width: (parent.width-9)/2; symbol: "film-strip"; label: Theme.tr("Vídeo"); onClicked: editor.pick("video") }
                }
            }
            GroupCard {
                ActionRow {
                    title: Theme.tr("Exportar en 4K"); subtitle: Theme.tr("Requiere más tiempo y espacio libre")
                    symbol: "monitor-play"; ink: editor.accent; toggle: true; checked: editor.uhd
                    onClicked: editor.uhd = !checked
                }
                ActionRow {
                    visible: !!editor.saved; title: Theme.tr("Último vídeo exportado"); symbol: "play-circle"
                    ink: editor.accent; onClicked: editor.setClip(editor.saved)
                }
            }
            GlassButton {
                width: parent.width; selected: true; accent: editor.accent
                symbol: operation.busy ? "x" : "download-simple"; label: operation.busy ? Theme.tr("Cancelar") : Theme.tr("Exportar vídeo")
                enabled: operation.busy || (editor.collage ? editor.sources.length >= 2 : player.duration > 0)
                onClicked: if (operation.busy) operation.cancel(); else editor.run()
            }
            Paragraph { visible: !!operation.status; text: operation.status; color: editor.accent }
        }
    }
    sheets: [
        MediaPicker {
            id: chooser; page: editor
            onChosen: item => {
                if (editor.picking === "main") editor.setClip(item)
                else editor.sources = editor.sources.concat([item])
            }
        }
    ]
}
