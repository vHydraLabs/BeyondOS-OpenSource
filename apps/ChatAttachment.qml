import QtQuick
import QtMultimedia
import "../BeyondUI"

GlassSheet {
    id: sheet
    property string kind
    property string path
    property bool previewOnly: false
    property bool saving: false
    readonly property bool movie: kind === "video"
    signal sendFile(string path, string kind, string text)
    signal sendEdited(string text, var image)
    full: true
    title: previewOnly ? (movie ? Theme.tr("Vídeo") : Theme.tr("Foto")) : (movie ? Theme.tr("Enviar vídeo") : Theme.tr("Editar foto"))
    function preview(source, type, readOnly, from) {
        path = source
        kind = type
        previewOnly = readOnly
        caption.text = ""
        pad.strokes = []
        saving = false
        show(from)
    }
    onClosing: { moviePlayer.stop(); path = "" }
    onVisibleChanged: if (!visible) moviePlayer.stop()
    Connections {
        target: sheet.page
        function onForegroundChanged() { if (!sheet.page.foreground) moviePlayer.pause() }
    }
    Item {
        x: 14; width: parent.width - 28
        height: Math.max(1, parent.height - (sheet.previewOnly ? 0 : sheet.movie ? 70 : 124))
        InkPad {
            id: pad
            visible: !sheet.movie
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height * aspect)
            height: width / aspect
            photo: !sheet.movie && sheet.opened ? sheet.path : ""
            drawing: !sheet.previewOnly && photoReady
        }
        MediaPlayer {
            id: moviePlayer
            videoOutput: screen
            audioOutput: AudioOutput {}
            source: sheet.opened && sheet.movie ? sheet.path : ""
        }
        VideoOutput { id: screen; anchors.fill: parent; visible: sheet.movie }
        GlassButton {
            visible: sheet.movie
            anchors.centerIn: parent; width: 62; height: 62
            symbol: moviePlayer.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
            onClicked: moviePlayer.playbackState === MediaPlayer.PlayingState ? moviePlayer.pause() : moviePlayer.play()
        }
    }
    InkTools {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 70 }
        visible: !sheet.movie && !sheet.previewOnly
        pad: pad
        scale: Math.min(1, (parent.width - 20) / implicitWidth)
    }
    Row {
        visible: !sheet.previewOnly
        x: 14; width: parent.width - 28; spacing: 10
        anchors.bottom: parent.bottom
        GlassField { id: caption; width: parent.width - 60; hint: Theme.tr("Añadir comentario"); input.maximumLength: 1024 }
        GlassButton {
            symbol: "paper-plane-tilt"; selected: true; accent: "#8eebb5"; width: 49; height: 49
            enabled: !sheet.saving && (sheet.movie || pad.photoReady)
            Accessible.name: Theme.tr("Enviar")
            onClicked: {
                sheet.saving = true
                if (!sheet.movie && pad.strokes.length > 0) {
                    const started = pad.capture(function(image) {
                        if (sheet.opened && sheet.page.foreground) sheet.sendEdited(caption.text, image)
                    })
                    if (!started) sheet.saving = false
                } else sheet.sendFile(sheet.path, sheet.kind, caption.text)
            }
        }
    }
}
