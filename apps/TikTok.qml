import QtQuick
import QtMultimedia
import "../BeyondUI"

AppPage {
    id: feedPage
    title: "TikTok"; headerVisible: false
    property int region: Theme.load("videoRegion",0)
    Keys.onUpPressed: if (watching && !discussion.opened) step(-1)
    Keys.onDownPressed: if (watching && !discussion.opened) step(1)
    Keys.onSpacePressed: if (watching && clip) paused = !paused
    property int position: 0
    property var clips: []
    property bool initialSelection: false
    property bool paging: false
    property bool more: true
    property bool waitingNext: false
    property bool loading: false
    property string localUrl: ""
    property var rejected: ({})
    readonly property var player: videoPlayer
    property var comments: []
    property var archive: []
    property var thread: null
    property int feedToken: 0
    property int commentToken: 0
    property int commentCursor: 0
    property int archiveToken: 0
    property string feedInfo
    property string commentInfo
    property string inboxInfo
    property bool muted: false
    property bool paused: false
    property bool failed: false
    property int skipped: 0
    property int resolveToken: 0
    property var collection: Theme.load("videoMarks", [])
    property var follows: Theme.load("videoAuthors", [])
    property var pinnedClips: Theme.load("authorVideos", [])
    readonly property var clip: clips[position] || null
    readonly property string activeId: clip ? clip.key : ""
    readonly property var mark: collection.find(item => item.key === activeId) || ({})
    readonly property bool following: !!clip && follows.includes(clip.author)
    readonly property string link: clip ? "https://www.tiktok.com/@" + encodeURIComponent(clip.author) + "/video/" + activeId : ""
    // Comments and volume controls do not interrupt playback. A deliberate pause
    // remains independent of interruptions and of the media backend's state.
    readonly property bool watching: (foreground || (Theme.shell.currentKey === "tiktok" &&
        Theme.shell.cc > 0 && !Theme.shell.panel && !Theme.shell.locked && !Theme.shell.sleeping)) &&
        !messages.opened && !threadView.opened && !browser.opened && !Theme.shell.clock.ringing && !whatsApp.incomingCall
    readonly property bool playing: watching && !paused && !failed && !!localUrl
    keepAwake: playing && player.playbackState === MediaPlayer.PlayingState
    function clipInfo() {
        return {key: activeId, author: clip.author, name: clip.name, description: clip.description.slice(0,140)}
    }
    function unmark(key, kind) {
        collection = collection.map(r => {
            if (r.key !== key) return r
            const row = Object.assign({}, r)
            row[kind] = false
            return row
        }).filter(row => row.saved || row.liked)
        Theme.save("videoMarks", collection)
    }
    function bookmark(kind, force = false) {
        if (!clip) return
        const row = Object.assign(clipInfo(), {liked: !!mark.liked, saved: !!mark.saved})
        row[kind] = force || !row[kind]
        const items = collection.filter(item => item.key !== activeId)
        if (row.saved || row.liked) items.unshift(row)
        collection = items.slice(0, 250)
        Theme.save("videoMarks", collection)
        if (kind === "saved") Theme.shell.notify(row.saved ? Theme.tr("Guardado en este dispositivo") : Theme.tr("Quitado de Guardados"))
    }
    function follow() {
        if (!clip) return
        if (following) { unfollow(clip.author); return }
        follows = [clip.author].concat(follows).slice(0, 150)
        pinnedClips = [clipInfo()].concat(pinnedClips.filter(row => follows.includes(row.author))).slice(0,150)
        Theme.save("videoAuthors", follows)
        Theme.save("authorVideos", pinnedClips)
        Theme.shell.notify("Añadido a Siguiendo en este dispositivo")
    }
    function unfollow(name) {
        follows = follows.filter(author => author !== name)
        pinnedClips = pinnedClips.filter(row => row.author !== name)
        Theme.save("videoAuthors", follows)
        Theme.save("authorVideos", pinnedClips)
        Theme.shell.notify("Quitado de Siguiendo")
    }
    function openVideo(key) {
        const at = clips.findIndex(item => item.key === key)
        browser.dismiss()
        if (at >= 0 && !rejected[key]) {
            position = at
            initialSelection = false
            failed = paused = false
            return
        }
        feedToken = 0
        paging = waitingNext = initialSelection = false
        resolveToken = tikTok.resolve(key)
    }
    function chooseRegion(index) {
        browser.dismiss()
        feedToken = resolveToken = 0
        if (index !== region) {
            clips = []
            region = index
            Theme.save("videoRegion", index)
            reload(false)
        } else reload()
    }
    function showComments() {
        if (!clip) return
        comments = []
        commentCursor = 0
        commentInfo = "Cargando comentarios…"
        commentToken = tikTok.comments(activeId)
        discussion.show()
    }
    function share() {
        if (clip) sharing.show()
    }
    function libraryPage(mode) { browser.browse(mode) }
    function inbox() { messages.show() }
    function retry() {
        if (!clip) { reload(); return }
        const key = activeId
        localUrl = ""
        tikTok.invalidate(key)
        rejected[key] = true
        failed = false
        loading = true
        openVideo(key)
    }
    function countText(n) {
        return n >= 1000000 ? (n/1000000).toFixed(1).replace(".",",") + " M" : n >= 1000 ? (n/1000).toFixed(1).replace(".",",") + Theme.tr(" mil") : String(n)
    }
    function reload(fresh = true) {
        if (feedToken || resolveToken) return
        more = true
        paging = false
        waitingNext = false
        if (!clip) feedInfo = "Buscando vídeos…"
        feedToken = tikTok.feed(region, fresh)
    }
    function nextIndex(i) {
        while (i < clips.length && rejected[clips[i].key]) ++i
        return i
    }
    function step(delta) {
        if (!clip || resolveToken) return
        initialSelection = false
        let dest = position + delta
        while (clips[dest] && rejected[clips[dest].key]) dest += delta
        if (dest < 0) return
        if (dest >= clips.length) {
            if (feedToken && !paging) return
            waitingNext = true
            if (!feedToken) { more = true; loadMore() }
            return
        }
        waitingNext = false
        failed = false
        paused = false
        if (dest > 42) {
            clips = clips.slice(15)
            position = dest - 15
            const bad = ({})
            for (const item of clips) if (rejected[item.key]) bad[item.key] = true
            rejected = bad
        } else position = dest
        stage.arrive(delta)
    }
    function loadMore() {
        if (!foreground || feedToken || resolveToken || !more) return
        paging = true
        feedToken = tikTok.feed(region, true)
    }
    function prepare() {
        if (resolveToken) return
        if (!clip || !watching) { tikTok.prepare("", ""); return }
        const next = nextIndex(position + 1)
        const ahead = !paused && clips[next]
        const extra = ahead && Theme.profile !== "economy" && clips[nextIndex(next + 1)]
        const url = tikTok.prepare(failed ? "" : clip.key, ahead ? ahead.key : "", extra ? extra.key : "")
        if (url) initialSelection = false
        if (!localUrl && !failed) {
            loading = !url
            if (url) localUrl = url
        }
        if (next >= clips.length - 2 && !paging) loadMore()
    }
    function sync() {
        if (!localUrl || player.source.toString() !== localUrl) return
        if (playing) {
            if (player.mediaStatus === MediaPlayer.EndOfMedia) player.position = 0
            if (player.playbackState !== MediaPlayer.PlayingState) player.play()
            if (!muted && player.hasAudio && Theme.shell.player.playing) Theme.shell.player.toggle()
        } else if (player.playbackState === MediaPlayer.PlayingState) player.pause()
    }
    property bool mounted: false
    Timer { id: prepareTick; interval: 0; onTriggered: feedPage.prepare() }
    Timer { id: playTick; interval: 0; onTriggered: feedPage.sync() }
    onPlayingChanged: if (mounted) playTick.restart()
    onPausedChanged: if (mounted) prepareTick.restart()
    onLocalUrlChanged: if (mounted) playTick.restart()
    onMutedChanged: if (mounted) playTick.restart()
    onActiveIdChanged: {
        recover.attempts = 0
        recover.stop()
        if (mounted) { stage.reset(); stalled.retried = false }
        localUrl = ""
        player.stop()
        loading = !!clip
        prepareTick.restart()
    }
    Component.onCompleted: {
        mounted = true
        if (foreground) reload(false)
    }
    onWatchingChanged: if (mounted) prepareTick.restart()
    onForegroundChanged: {
        if (!mounted) return
        if (foreground && !clips.length && !feedToken && !feedInfo) reload(false)
        else prepareTick.restart()
    }
    onOpened: payload => {
        if (payload.videoId) {
            for (const sheet of [discussion,sharing,messages,threadView,browser]) if (sheet.opened) sheet.dismiss()
            openVideo(payload.videoId)
        }
        if (payload.archive) {
            archive = []
            inboxInfo = "Leyendo el archivo local…"
            archiveToken = tikTok.archive(payload.archive)
            messages.show()
        }
    }
    Component.onDestruction: { mounted = false; if (tikTok) tikTok.close() }
    Connections {
        target: tikTok
        function onVideos(token, items, error) {
            if (token === feedPage.resolveToken) {
                feedPage.resolveToken = 0
                if (!items.length) {
                    if (feedPage.loading && feedPage.rejected[feedPage.activeId]) {
                        feedPage.failed = true
                        feedPage.loading = false
                    }
                    Theme.shell.notify(error)
                    if (!feedPage.clip) feedPage.reload(false)
                    else prepareTick.restart()
                    return
                }
                const item = items[0]
                delete feedPage.rejected[item.key]
                feedPage.clips = [item].concat(feedPage.clips.filter(row => row.key !== item.key)).slice(0,60)
                feedPage.position = 0
                feedPage.paused = feedPage.failed = false
                feedPage.feedInfo = ""
                prepareTick.restart()
                return
            }
            if (token !== feedPage.feedToken) return
            feedPage.feedToken = 0
            if (feedPage.paging) {
                const added = items.filter(c => !feedPage.clips.some(old => old.key === c.key))
                feedPage.more = added.length > 0
                feedPage.paging = false
                if (added.length) {
                    feedPage.clips = feedPage.clips.concat(added)
                    if (feedPage.waitingNext) feedPage.step(1)
                    else feedPage.prepare()
                } else if (feedPage.waitingNext) {
                    feedPage.waitingNext = false
                    Theme.shell.notify(error || "Sin vídeos nuevos. Probá otra región.")
                }
                return
            }
            if (error && feedPage.clip) { Theme.shell.notify(error); return }
            feedPage.feedInfo = error
            feedPage.rejected = ({})
            feedPage.failed = false
            feedPage.paused = false
            feedPage.skipped = 0
            feedPage.initialSelection = !feedPage.clip
            feedPage.position = 0
            feedPage.clips = items
            prepareTick.restart()
        }
        function onReady(key, url) {
            if (!feedPage.watching || !feedPage.clip || feedPage.resolveToken) return
            // On cold start the first playable of the two downloads wins.
            // A deliberate swipe always preserves the requested order.
            if (url && feedPage.initialSelection && !feedPage.localUrl && key !== feedPage.activeId) {
                const rows = feedPage.clips.slice()
                const at = rows.findIndex(row => row.key === key)
                if (at < 1) return
                rows.unshift(rows.splice(at, 1)[0])
                feedPage.initialSelection = false
                feedPage.clips = rows
                return
            }
            if (!url) feedPage.rejected[key] = true
            if (feedPage.activeId === key) {
                if (url) feedPage.initialSelection = false
                feedPage.loading = false
                feedPage.failed = !url
                feedPage.localUrl = url
                if (url) prepareTick.restart()
            } else if (!url) {
                feedPage.prepare()
            }
        }
        function onReplies(token, page, error) {
            if (token !== feedPage.commentToken) return
            feedPage.commentToken = 0
            if (feedPage.comments.length && error) {
                Theme.shell.notify("No se cargaron más comentarios. Podés reintentar.")
                return
            }
            feedPage.commentInfo = error
            const rows = (page.rows || []).filter(row => !feedPage.comments.some(previous => previous.id === row.id))
            feedPage.commentCursor = rows.length && feedPage.comments.length < 300 ? page.cursor || 0 : 0
            discussion.append(rows)
        }
        function onInbox(token, items, error) {
            if (token !== feedPage.archiveToken) return
            feedPage.archive = items
            feedPage.inboxInfo = error
        }
    }
    MediaPlayer {
        id: videoPlayer
        source: feedPage.localUrl
        objectName: "publicVideo"
        videoOutput: stage.output
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput {
            muted: feedPage.muted || !feedPage.playing
            volume: Theme.shell && !Theme.shell.sys.hasVolume ? Theme.shell.sys.volume : 1
        }
        onHasAudioChanged: if (hasAudio) playTick.restart()
        onPositionChanged: if (feedPage.playing) {
            recover.attempts = 0
            stalled.retried = false
            stalled.restart()
        }
        onErrorOccurred: {
            if (feedPage.clip && source.toString() === feedPage.localUrl && feedPage.localUrl) {
                feedPage.failed = true
                feedPage.rejected[feedPage.activeId] = true
            }
        }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia || mediaStatus === MediaPlayer.LoadedMedia)
                playTick.restart()
            if (mediaStatus === MediaPlayer.BufferedMedia) feedPage.skipped = 0
        }
        onPlaybackStateChanged: {
            if (playbackState !== MediaPlayer.PlayingState && feedPage.playing) recover.restart()
        }
    }
    Timer {
        id: recover; interval: 280
        property int attempts: 0
        onTriggered: {
            if (!feedPage.playing || videoPlayer.playbackState === MediaPlayer.PlayingState) return
            if (++attempts <= 3) feedPage.sync()
            else feedPage.failed = true
        }
    }
    // Detect missing position updates, not repeated positions sampled on a loop.
    Timer {
        id: stalled
        interval: 6200
        running: feedPage.playing
        property bool retried: false
        onTriggered: {
            if (!feedPage.playing) return
            if (retried) { feedPage.failed = true; return }
            retried = true
            const resume = videoPlayer.position
            videoPlayer.pause()
            if (videoPlayer.seekable) videoPlayer.position = resume
            playTick.restart()
            restart()
        }
    }
    Timer {
        interval: 550
        running: feedPage.failed && feedPage.watching && !feedPage.paused && !discussion.opened &&
                 !sharing.opened && feedPage.skipped < 3 && feedPage.nextIndex(feedPage.position + 1) < feedPage.clips.length
        onTriggered: { feedPage.skipped++; feedPage.step(1) }
    }

    TikTokStage {
        id: stage; anchors.fill: parent; feed: feedPage
        commentsOpen: discussion.opened
        onDismissComments: discussion.dismiss()
    }
    sheets: [
        TikTokComments { id: discussion; feed: feedPage },
        TikTokLibrary { id: browser; page: feedPage; feed: feedPage },
        GlassSheet {
            id: sharing; page: feedPage; title: Theme.tr("Compartir"); sheetHeight: 260
            GroupCard {
                x: 15; width: parent.width - 30
                ActionRow {
                    tile: true; symbol: "whatsapp-logo"; title: Theme.tr("Compartir por WhatsApp"); ink: "#59dc85"
                    onClicked: {
                        sharing.dismiss()
                        Theme.shell.openApp("whatsapp", null, {shareText:feedPage.link})
                    }
                }
                ActionRow {
                    tile: true; symbol: "copy"; title: Theme.tr("Copiar enlace"); ink: "#79d4ff"
                    onClicked: { backend.copyText(feedPage.link); sharing.dismiss(); Theme.shell.notify("Enlace copiado") }
                }
            }
        },
        GlassSheet {
            id: messages; page: feedPage; full: true; title: Theme.tr("Chats guardados")
            action: feedPage.archive.length ? "x" : ""
            onTriggered: { feedPage.archive = []; feedPage.thread = null }
            Column {
                anchors.centerIn: parent; width: parent.width - 48; spacing: 17; visible: !feedPage.archive.length
                Paragraph { text: feedPage.inboxInfo || Theme.tr("Puedes leer una copia local de tus mensajes de TikTok. En Archivos, selecciona tu exportación JSON y toca «Leer chats de TikTok». Los chats son de solo lectura.") }
                GlassButton { width: parent.width; symbol: "folder"; label: Theme.tr("Abrir Archivos"); onClicked: Theme.shell.openApp("files") }
            }
            ElasticList {
                visible: !!feedPage.archive.length
                anchors.fill: parent; anchors.margins: 16; model: feedPage.archive
                delegate: GroupedRow {
                    required property var modelData
                    width: ListView.view.width; title: modelData.name; symbol: "chats"
                    subtitle: modelData.messages.length + Theme.tr(" mensajes · copia local")
                    onClicked: { feedPage.thread = modelData; threadView.show() }
                }
            }
        },
        GlassSheet {
            id: threadView; page: feedPage; full: true; title: feedPage.thread ? feedPage.thread.name : ""
            TikTokThread { model: feedPage.thread ? feedPage.thread.messages : [] }
        }
    ]
}
