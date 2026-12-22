import QtQuick
import "../BeyondUI"

// Native Spotify client over the official Web API (PKCE). See spotify_service.py.
AppPage {
    id: page
    title: "Spotify"; accent: "#3be477"
    property int tab: 0
    property var now: null
    property var lists: []
    property var found: []
    property string info
    property var calls: ({})
    offset: scroll.contentY
    function ask(method, path, body, done) {
        const id = spotify.api(method, path, body || "")
        if (done) calls[id] = done
    }
    function playlists() { ask("GET", "/me/playlists?limit=40", "", (v, e) => { info = e; lists = v && v.items ? v.items : [] }) }
    function refresh() {
        ask("GET", "/me/player", "", (v, e) => { info = e; now = v && v.item ? v : null })
    }
    function command(method, path, body) { ask(method, path, body, (v, e) => { info = e; settle.restart() }) }
    function play(body) { command("PUT", "/me/player/play", JSON.stringify(body)) }
    function look(text) {
        if (!text.trim()) return
        ask("GET", "/search?type=track&limit=20&q=" + encodeURIComponent(text.trim()), "", (v, e) => {
            info = e; found = v && v.tracks ? v.tracks.items : []
        })
    }
    function art(images) { return images && images.length ? images[0].url : "" }
    Connections {
        target: spotify
        function onResult(token, value, error) {
            const done = page.calls[token]
            delete page.calls[token]
            if (done) done(value, error)
        }
        function onChanged() { if (spotify.connected) { page.refresh(); page.playlists() } }
    }
    Component.onCompleted: if (spotify.connected) { refresh(); playlists() }
    Timer { id: settle; interval: 450; onTriggered: page.refresh() }
    Timer { interval: 4000; repeat: true; running: page.foreground && spotify.connected && page.tab === 0; onTriggered: page.refresh() }

    ElasticView {
        id: scroll
        anchors.fill: parent
        contentHeight: deck.implicitHeight + 36
        Column {
            id: deck
            x: 16; width: parent.width - 32; spacing: 12

            // 1. Setup: the user brings their own (free) Spotify developer app
            Column {
                width: parent.width; spacing: 12; visible: !spotify.clientId
                Label {
                    width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Theme.secondary
                    text: Theme.tr("Crea una app en developer.spotify.com, añade esta URI de redirección y pega su Client ID:") + "\n" + spotify.redirectUri
                }
                GlassField { id: clientField; width: parent.width; hint: "Client ID"; onAccepted: spotify.setClientId(text) }
                GlassButton { label: Theme.tr("Guardar"); accent: page.accent; onClicked: spotify.setClientId(clientField.text) }
            }

            // 2. Sign in (opens the system browser once, as OAuth requires)
            Column {
                width: parent.width; spacing: 12; visible: !!spotify.clientId && !spotify.connected
                Label {
                    width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Theme.secondary
                    text: Theme.tr("Inicia sesión una vez. Se abrirá el navegador del sistema solo para autorizar.")
                }
                GlassButton { label: Theme.tr("Conectar con Spotify"); accent: page.accent; selected: true; onClicked: spotify.login() }
                GlassButton { label: Theme.tr("Cambiar Client ID"); onClicked: spotify.forget() }
            }

            // 3. Connected
            Column {
                width: parent.width; spacing: 12; visible: spotify.connected
                Segments {
                    width: parent.width; options: ["Ahora", "Listas", "Buscar"]; selected: page.tab; accent: page.accent
                    onPicked: index => { page.tab = index; if (index === 1) page.playlists() }
                }
                Column {
                    width: parent.width; spacing: 10; visible: page.tab === 0
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width, 280); height: width
                        visible: !!page.now
                        source: page.now ? page.art(page.now.item.album.images) : ""
                        asynchronous: true; fillMode: Image.PreserveAspectCrop
                    }
                    Label {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 24; font.weight: Font.DemiBold
                        text: page.now ? page.now.item.name : Theme.tr("Nada en reproducción")
                    }
                    Label {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.secondary
                        text: page.now ? page.now.item.artists.map(a => a.name).join(", ") + (page.now.device ? "  ·  " + page.now.device.name : "") : ""
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
                        GlassButton { symbol: "skip-back"; onClicked: page.command("POST", "/me/player/previous") }
                        GlassButton {
                            symbol: page.now && page.now.is_playing ? "pause" : "play"; selected: true; accent: page.accent
                            onClicked: page.command("PUT", page.now && page.now.is_playing ? "/me/player/pause" : "/me/player/play")
                        }
                        GlassButton { symbol: "skip-forward"; onClicked: page.command("POST", "/me/player/next") }
                    }
                }
                Column {
                    width: parent.width; spacing: 8; visible: page.tab === 1
                    Repeater {
                        model: page.lists
                        ListRow {
                            required property var modelData
                            width: parent.width
                            title: modelData.name; subtitle: modelData.owner ? modelData.owner.display_name : ""
                            onClicked: page.play({context_uri: modelData.uri})
                        }
                    }
                }
                Column {
                    width: parent.width; spacing: 8; visible: page.tab === 2
                    GlassField { width: parent.width; symbol: "magnifying-glass"; hint: Theme.tr("Canciones"); onAccepted: page.look(text) }
                    Repeater {
                        model: page.found
                        ListRow {
                            required property var modelData
                            width: parent.width
                            title: modelData.name; subtitle: modelData.artists.map(a => a.name).join(", ")
                            onClicked: page.play({uris: [modelData.uri]})
                        }
                    }
                }
                GlassButton { label: Theme.tr("Cerrar sesión"); onClicked: { spotify.logout(); page.now = null } }
            }
            Label {
                width: parent.width; visible: !!page.info; text: Theme.tr(page.info); color: Theme.danger
                wrapMode: Text.WordWrap; elide: Text.ElideNone; horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
