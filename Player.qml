import QtQuick
import QtMultimedia
import "BeyondUI"

Item {
    id: player
    visible: false
    property var tracks: []
    property var queue: []
    property int index: -1
    property bool hasSession: false
    property bool repeatOne: false
    property int failures: 0
    readonly property var track: queue[index] || tracks[0] || null
    readonly property bool playing: media.playbackState === MediaPlayer.PlayingState
    readonly property int position: media.position
    readonly property int duration: media.duration
    readonly property real progress: duration > 0 ? position / duration : 0
    readonly property string title: track ? track.title : Theme.tr("Música")
    readonly property string artist: track && track.bundled ? "BeyondOS" : Theme.tr("Biblioteca local")

    function playAt(items, at) {
        if (!items.length || !items[at]) return
        queue = items
        index = at
        hasSession = true
        media.stop()
        media.source = queue[index].url
        media.play()
        Theme.save("lastTrack", track.url)
    }
    function toggle() {
        if (!hasSession) playAt(tracks, Math.max(0, tracks.findIndex(t => t.url === (track || {}).url)))
        else if (playing) media.pause()
        else media.play()
    }
    function skip(direction) {
        const items = queue.length ? queue : tracks
        if (items.length) playAt(items, (Math.max(index, 0) + items.length + direction) % items.length)
    }
    function seek(fraction) {
        if (media.seekable) media.position = Math.round(Math.min(1, Math.max(0, fraction)) * duration)
    }
    function stop() {
        media.stop()
        hasSession = false
    }
    Connections {
        target: library
        function onMediaReady(kind, items) {
            if (kind !== "audio") return
            player.tracks = items
            if (!player.hasSession) {
                const last = Theme.load("lastTrack", "")
                player.queue = items
                player.index = Math.max(0, items.findIndex(t => t.url === last))
            } else if (player.queue.length) {
                const now = (player.queue[player.index] || {}).url
                const at = items.findIndex(t => t.url === now)
                if (at >= 0) { player.queue = items; player.index = at }
            }
        }
    }
    MediaPlayer {
        id: media
        audioOutput: AudioOutput {
            volume: Theme.shell && !Theme.shell.sys.hasVolume ? Theme.shell.sys.volume : 1
        }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.BufferedMedia || mediaStatus === MediaPlayer.LoadedMedia) player.failures = 0
            else if (mediaStatus === MediaPlayer.EndOfMedia)
                Qt.callLater(function() { if (player.hasSession) player.skip(player.repeatOne ? 0 : 1) })
        }
        onErrorOccurred: (error, description) => {
            const items = player.queue.length ? player.queue : player.tracks
            if (player.hasSession && ++player.failures < items.length) {
                Theme.shell.notify("No se pudo reproducir una pista; se omitió.")
                Qt.callLater(function() { if (player.hasSession) player.skip(1) })
            } else {
                player.failures = 0
                player.hasSession = false
                Theme.shell.notify("No se pudo reproducir esta pista.")
            }
        }
    }
}
