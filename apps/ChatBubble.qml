import QtQuick
import QtMultimedia
import "../BeyondUI"

Item {
    id: line
    required property string mid
    required property string kind
    required property string body
    required property string reply
    required property string sender
    required property bool mine
    required property int status
    required property string clock
    required property var wave
    required property int seconds
    transformOrigin: mine ? Item.BottomRight : Item.BottomLeft
    required property string mediaUrl
    required property bool starred
    required property string reactions
    required property string own
    required property bool temporary
    required property bool edited
    required property string original
    property bool showOriginal: false
    required property var player
    property color accent: "#63e399"
    property color sentColor: "#075541"
    property int textSize: 16
    property real rounding: 20
    property bool group: false
    readonly property bool voice: kind === "voice" || kind === "audio"
    readonly property bool picture: kind === "photo" || kind === "sticker"
    readonly property bool movie: kind === "video"
    readonly property bool downloadable: voice || picture || movie
    readonly property bool playing: !!mediaUrl && player.source.toString() === mediaUrl
    readonly property bool sticker: kind === "sticker"
    readonly property string caption: body || (voice ? Theme.tr("Nota de voz") : sticker ? Theme.tr("Sticker") : picture ? Theme.tr("Foto") : movie ? Theme.tr("Vídeo") : Theme.tr("Mensaje"))
    readonly property real limit: Math.min(width * 0.84, 460)
    property real swipe: 0
    signal quote(string id, string caption)
    signal expand(string kind, string url)
    signal play(string url)
    signal options(var entry)
    function showOptions() {
        if (!temporary && kind !== "viewOnce" && (!mine || status > 0))
            options({mid:mid, body:body, caption:caption, starred:starred, own:own})
    }
    height: card.height + (reactions ? 21 : 1)

    Glyph {
        width: 24; ink: "#79dda6"; symbol: "arrow-bend-up-left"
        x: card.x - 33; anchors.verticalCenter: parent.verticalCenter
        opacity: Math.min(1, line.swipe / 48)
    }
    GlassCard {
        id: card
        x: (line.mine ? line.width - width : 0) + line.swipe
        radius: line.rounding; shadow: false; highlight: line.sticker ? 0 : 0.09
        width: Math.min(line.limit, Math.max(line.mine ? 102 : 78,
            line.sticker && line.mediaUrl ? 172 : line.downloadable ? 274 : 0, words.implicitWidth + 28, quoted.implicitWidth + 43, name.implicitWidth + 28))
        height: column.implicitHeight + 14
        adaptTint: !Theme.light
        tint: line.sticker && line.mediaUrl ? "transparent" : Theme.light ? (line.mine ? "#d6f5e0" : "#ffffff") : line.mine ? line.sentColor : "#f323282c"
        tintEnd: line.sticker && line.mediaUrl ? "transparent" : Theme.light ? (line.mine ? "#c8eed6" : "#f6f7fa") : line.mine ? Qt.darker(line.sentColor, 1.15) : "#f31f2529"
        Column {
            id: column
            x: 12; y: 7; width: parent.width - 24; spacing: 3
            Label {
                id: name
                visible: !!text; text: line.group && !line.mine ? line.sender : ""
                width: parent.width; color: Theme.light ? Qt.darker(line.accent, 1.9) : line.accent; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            Rectangle {
                width: parent.width; height: quoted.implicitHeight + 15
                radius: 10; visible: !!line.reply; color: Theme.light ? "#14000000" : "#30000000"
                Rectangle { x: 4; y: 5; width: 3; height: parent.height - 10; color: line.accent; radius: 2 }
                Label {
                    id: quoted
                    x: 14; width: parent.width - 21; anchors.verticalCenter: parent.verticalCenter
                    text: line.reply; maximumLineCount: 2; wrapMode: Text.Wrap
                    font.pixelSize: 13; color: Theme.light ? "#3a4a46" : "#d1e5e0"
                }
            }
            GlassButton {
                visible: line.downloadable && !line.mediaUrl
                symbol: "download-simple"; fontSize: 13; label: line.voice ? Theme.tr("Descargar audio") : line.movie ? Theme.tr("Descargar vídeo") : line.sticker ? Theme.tr("Descargar sticker") : Theme.tr("Descargar foto")
                width: parent.width
                onClicked: whatsApp.download(line.mid)
            }
            Loader {
                width: parent.width
                active: !!line.mediaUrl && line.downloadable
                visible: active
                sourceComponent: line.voice ? sound : line.sticker ? stickerImage : line.picture ? photo : video
                Component {
                    id: stickerImage
                    AnimatedImage {
                        source: line.mediaUrl; height: 145; fillMode: Image.PreserveAspectFit
                        cache: false; asynchronous: true
                        paused: !visible || Theme.shell.locked || Theme.shell.currentKey !== "whatsapp"
                    }
                }
                Component {
                    id: sound
                    VoiceWave {
                        levels: line.wave; seconds: line.seconds
                        active: line.playing && line.player.playbackState === MediaPlayer.PlayingState
                        progress: line.playing && line.player.duration > 0 ? line.player.position / line.player.duration : 0
                        onTapped: line.play(line.mediaUrl)
                        onSeek: fraction => { if (line.playing) line.player.position = line.player.duration * fraction }
                    }
                }
                Component {
                    id: photo
                    Image {
                        source: line.mediaUrl; sourceSize: Qt.size(720, 720)
                        fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true
                        height: 180
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: line.expand(line.kind, line.mediaUrl) }
                    }
                }
                Component {
                    id: video
                    GlassButton {
                        label: Theme.tr("Ver vídeo"); symbol: "play-circle"; height: 62
                        onClicked: line.expand(line.kind, line.mediaUrl)
                    }
                }
            }
            Label {
                id: words
                visible: !!text
                text: line.showOriginal && line.original ? line.original : line.body; color: Theme.light ? "#15161a" : "#fbfbfc"; font.pixelSize: line.textSize
                width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone
            }
            Label {
                visible: line.edited
                width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11; font.italic: true; color: Theme.light ? "#5c6a66" : "#b9c9c5"
                text: line.showOriginal ? Theme.tr("Original · mantén pulsado para volver") : Theme.tr("Editado · mantén pulsado para ver el original")
                // Long-press here swaps between the current and the first version.
                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onLongPressed: line.showOriginal = !line.showOriginal
                }
            }
            Row {
                anchors.right: parent.right; spacing: 5
                Glyph { visible: line.starred; symbol: "solid-star"; ink: "#ffdc83"; width: 13 }
                Label { text: line.clock; font.pixelSize: 11; color: Theme.light ? "#5c6a66" : "#b9c9c5" }
                Glyph {
                    visible: line.mine; width: 16
                    ink: line.status < 0 ? "#ffa49b" : line.status === 3 ? (Theme.light ? "#1a8fc4" : "#71d8ff") : (Theme.light ? "#6b7d78" : "#bcd5cf")
                    symbol: line.status < 0 ? "warning-circle" : line.status === 0 ? "clock" : line.status === 1 ? "check" : "checks"
                }
            }
        }
    }

    Rectangle {
        id: reactionChip
        visible: !!line.reactions
        // La reacción salta sobre la burbuja cuando llega o cambia.
        readonly property string value: line.reactions
        onValueChanged: if (value && !Motion.off) reactionPop.restart()
        SequentialAnimation {
            id: reactionPop
            ParallelAnimation {
                NumberAnimation { target: reactionChip; property: "scale"; from: 0.1; to: 1; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 4 }
                NumberAnimation { target: reactionChip; property: "rotation"; from: -35; to: 0; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 2 }
            }
        }
        y: card.height - 6
        width: Math.min(line.width, summary.implicitWidth + 17); height: 26
        radius: 13; color: Theme.light ? "#ffffff" : "#252b2f"; border.color: Theme.light ? "#d5d8de" : "#15191c"; border.width: 1.5
        x: line.mine ? Math.max(0,card.x + card.width - width - 9) : card.x + 9
        Label { id: summary; anchors.centerIn: parent; text: line.reactions; font.pixelSize: 14 }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: line.showOptions() }
    }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
        parent: card
        onLongPressed: line.showOptions()
    }
    DragHandler {
        id: gesture
        target: null
        enabled: line.kind !== "viewOnce" && (!line.mine || line.status > 0)
        yAxis.enabled: false
        xAxis.minimum: 0
        onActiveChanged: if (!active) {
            if (line.swipe >= 48) line.quote(line.mid, line.caption)
            line.swipe = 0
        }
        onTranslationChanged: if (active) line.swipe = Math.max(0, Math.min(78, translation.x * 0.82))
    }
    Behavior on swipe { enabled: !gesture.active; SpringAnimation { spring: 5; damping: 0.37; epsilon: 0.3 } }
}
