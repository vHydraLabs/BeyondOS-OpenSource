import QtQuick
import "../BeyondUI"

// One native reader for every open social network. social_service.py normalises each network's public API.
AppPage {
    id: feed
    property string network
    property string hint
    property var presets: []
    property int picked: 0
    property string source: presets.length ? presets[0].source : ""
    property var rows: []
    property string cursor
    property string info
    property bool loading: false
    property int token: -1
    offset: scroll.contentY
    Component.onCompleted: reload()
    function reload() { rows = []; cursor = ""; fetch("") }
    function fetch(after) {
        loading = true; info = ""
        token = social.load(network, source, after)
    }
    function age(seconds) {
        if (!seconds) return ""
        const s = Math.max(0, Date.now() / 1000 - seconds)
        return s < 3600 ? Math.max(1, Math.floor(s / 60)) + Theme.tr(" min") : s < 86400 ? Math.floor(s / 3600) + " h" : Math.floor(s / 86400) + " d"
    }
    function count(n) { return n >= 10000 ? Math.round(n / 1000) + "k" : n >= 1000 ? (n / 1000).toFixed(1) + "k" : String(n) }
    Connections {
        target: social
        function onPosts(id, list, next, error) {
            if (id !== feed.token) return
            feed.loading = false
            feed.rows = feed.rows.concat(list)
            feed.cursor = next
            feed.info = error
        }
    }
    Column {
        id: top
        x: 16; width: parent.width - 32; spacing: 10
        Segments {
            width: parent.width
            visible: feed.presets.length > 1
            options: feed.presets.map(p => p.label)
            selected: feed.picked
            accent: feed.accent
            onPicked: index => { feed.picked = index; feed.source = feed.presets[index].source; entry.text = ""; feed.reload() }
        }
        GlassField {
            id: entry
            width: parent.width; symbol: "magnifying-glass"; hint: feed.hint
            onAccepted: { feed.picked = -1; feed.source = text; feed.reload() }
        }
    }
    ElasticView {
        id: scroll
        anchors { fill: parent; topMargin: top.height + 16 }
        contentHeight: list.implicitHeight + 36
        Column {
            id: list
            x: 16; width: parent.width - 32; spacing: 10
            Label {
                width: parent.width; visible: !!feed.info; text: Theme.tr(feed.info); color: Theme.secondary
                wrapMode: Text.WordWrap; elide: Text.ElideNone; horizontalAlignment: Text.AlignHCenter
            }
            Repeater {
                model: feed.rows
                GlassCard {
                    id: card
                    required property var modelData
                    width: list.width; radius: 24
                    height: body.implicitHeight + 28
                    Column {
                        id: body
                        x: 14; y: 14; width: parent.width - 28; spacing: 8
                        Row {
                            spacing: 10
                            ChatAvatar { name: card.modelData.name; photo: card.modelData.avatar; width: 38 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Label { text: card.modelData.name; font.weight: Font.DemiBold; width: body.width - 60 }
                                Label {
                                    text: card.modelData.handle + (card.modelData.time ? "  ·  " + feed.age(card.modelData.time) : "")
                                    font.pixelSize: 13; color: Theme.secondary; width: body.width - 60
                                }
                            }
                        }
                        Label {
                            width: parent.width; visible: !!card.modelData.title; text: card.modelData.title
                            font.weight: Font.DemiBold; font.pixelSize: 17; wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                        Label {
                            width: parent.width; visible: !!card.modelData.text; text: card.modelData.text
                            wrapMode: Text.Wrap; elide: Text.ElideNone; maximumLineCount: 14
                        }
                        Image {
                            width: parent.width; visible: !!card.modelData.image
                            height: visible ? Math.min(width * 1.15, status === Image.Ready ? width * implicitHeight / Math.max(1, implicitWidth) : width * 0.6) : 0
                            source: card.modelData.image; asynchronous: true; fillMode: Image.PreserveAspectCrop
                        }
                        Row {
                            spacing: 18
                            Label { text: "♥ " + feed.count(card.modelData.likes); font.pixelSize: 13; color: Theme.secondary }
                            Label { text: "💬 " + feed.count(card.modelData.replies); font.pixelSize: 13; color: Theme.secondary }
                            Label {
                                visible: card.modelData.reposts > 0
                                text: "↻ " + feed.count(card.modelData.reposts); font.pixelSize: 13; color: Theme.secondary
                            }
                        }
                    }
                    interactive: !!modelData.link
                    onClicked: { backend.copyText(modelData.link); feed.info = Theme.tr("Enlace copiado.") }
                }
            }
            GlassButton {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: feed.rows.length > 0 && !!feed.cursor
                label: feed.loading ? Theme.tr("Cargando…") : Theme.tr("Cargar más")
                enabled: !feed.loading
                onClicked: feed.fetch(feed.cursor)
            }
            Label {
                width: parent.width; visible: feed.loading && !feed.rows.length; text: Theme.tr("Cargando…")
                color: Theme.secondary; horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
