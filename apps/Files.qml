import QtQuick
import "../BeyondUI"

AppPage {
    id: files
    title: Theme.tr("Archivos"); action: "arrow-clockwise"; accent: Theme.options.autoAccent ? Theme.accent : "#9cdcff"
    offset: list.offset
    property int tab: 0
    property var folder: ({path:"", parent:"", trail:"Inicio", items:[]})
    property var media: []
    property var selected: null
    property var pendingCopy: null
    property int request: 0
    property bool busy: false
    readonly property var kinds: ["", "image", "audio", "video"]
    readonly property var icons: ({folder:"folder", image:"image", audio:"music-note", text:"file-text", video:"play-circle", file:"file"})
    readonly property var items: tab ? media : folder.items
    readonly property var player: Theme.shell.player
    navigateBack: function() {
        if (pendingCopy && !folder.parent) pendingCopy = null
        else if (tab) chooseTab(0)
        else if (folder.parent) browse(folder.parent)
        else Theme.shell.home()
    }
    onTriggered: reload()
    Component.onCompleted: reload()
    onForegroundChanged: if (foreground && !busy) reload()
    onOpened: payload => {
        if (payload.path) { preview.dismiss(); tab = 0; search.text = ""; browse(payload.path) }
    }
    function reload() {
        if (tab) {
            busy = true
            library.scanMedia(kinds[tab])
        } else browse(folder.path)
    }
    function chooseTab(value) {
        search.text = ""
        files.forceActiveFocus()
        media = []
        tab = value
        list.positionViewAtBeginning()
        reload()
    }
    function browse(path) {
        busy = true
        request = library.browse(path)
    }
    function open(item) {
        if (item.kind === "folder") {
            search.text = ""
            files.forceActiveFocus()
            browse(item.path)
        } else {
            selected = item
            body.text = ""
            if (item.kind === "text") library.textPreview(item.path)
            preview.show()
        }
    }
    function play() {
        if (!selected) return
        if (player.hasSession && player.track.url === selected.url) player.toggle()
        else {
            const audio = items.filter(item => item.kind === "audio")
            player.playAt(audio, audio.findIndex(item => item.url === selected.url))
        }
    }
    Connections {
        target: library
        function onCopied(folder) {
            if (!files.pendingCopy) return
            files.pendingCopy = null
            files.browse(folder)
        }
        function onTextReady(name, text) { if (files.selected && files.selected.path === name) body.text = text }
        function onFolderReady(request, result) {
            if (request !== files.request || files.tab !== 0) return
            files.busy = false
            if (result.error) { Theme.shell.notify(result.error); return }
            if (files.folder.path !== result.path) list.positionViewAtBeginning()
            files.folder = result
        }
        function onMediaReady(kind, items) {
            if (kind !== files.kinds[files.tab]) return
            files.media = items
            files.busy = false
        }
    }

    GlassField {
        id: search
        x: 16; width: parent.width - (files.tab ? 32 : 86); height: 46; symbol: "magnifying-glass"
        hint: Theme.tr("Buscar en ") + Theme.tr(files.tab ? tabs.choices[files.tab][1] : files.folder.trail)
        onAccepted: files.forceActiveFocus()
    }
    GlassButton {
        visible: !files.tab; x: parent.width - 62
        symbol: files.folder.parent ? "arrow-up" : "brain"
        Accessible.name: files.folder.parent ? Theme.tr("Subir carpeta") : Theme.tr("Abrir carpeta con Mind Pilot")
        onClicked: if (files.folder.parent) files.navigateBack(); else Theme.shell.openApp("mind", null, {tab:2, folder:files.folder.path})
        onHeld: if (files.folder.parent) Theme.shell.openApp("mind", null, {tab:2, folder:files.folder.path})
    }
    Label {
        x: 20; y: 57; width: parent.width - 40
        text: files.busy ? Theme.tr("Cargando…") : Theme.tr(files.tab ? tabs.choices[files.tab][1] : files.folder.trail) + "  ·  " + list.count
        font.pixelSize: 13; color: Theme.secondary; elide: Text.ElideLeft
    }
    Row {
        visible: !!files.pendingCopy && !search.input.activeFocus
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        spacing: 8
        GlassButton { symbol: "x"; onClicked: files.pendingCopy = null }
        GlassButton {
            width: parent.width - 54; label: Theme.tr("Guardar copia aquí"); symbol: "floppy-disk"; selected: true
            enabled: !!files.pendingCopy && !files.busy && !!files.folder.path
            onClicked: library.saveCopy(files.pendingCopy.path, files.folder.path)
        }
    }
    ElasticList {
        id: list
        spacing: 0
        anchors { fill: parent; topMargin: 88; leftMargin: 16; rightMargin: 16; bottomMargin: files.pendingCopy ? 84 : 0 }
        bottomMargin: tabs.visible ? 96 : 18
        model: files.items.filter(item => (!files.pendingCopy || item.kind === "folder") && item.name.toLowerCase().includes(search.text.toLowerCase()))
        delegate: GroupedRow {
            required property var modelData
            width: list.width
            title: modelData.kind === "folder" && !files.folder.parent
                ? ({"Downloads":"Descargas", "Documents":"Documentos", "Pictures":"Imágenes", "Music":"Música", "Videos":"Vídeos", "Desktop":"Escritorio", "Movies":"Vídeos"})[modelData.name] || modelData.name
                : modelData.name
            subtitle: (modelData.kind === "folder" ? "" : Theme.fileSize(modelData.size) + " · ") + modelData.date
            symbol: files.icons[modelData.kind]
            ink: modelData.kind === "audio" ? "#ffb5bd" : files.accent
            preview: modelData.kind === "image" ? modelData.url : ""
            onClicked: files.open(modelData)
        }
        Label {
            visible: !files.busy && !list.count
            anchors.centerIn: parent; color: Theme.secondary
            text: search.text ? Theme.tr("Sin coincidencias") : Theme.tr("Sin archivos")
        }
    }
    FloatingTabs {
        id: tabs
        view: list
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        visible: !search.input.activeFocus && !files.pendingCopy
        choices: [["folder","Carpetas"],["image","Fotos"],["music-note","Audio"],["play-circle","Vídeos"]]
        current: files.tab; accent: files.accent
        onPicked: value => files.chooseTab(value)
    }
    sheets: GlassSheet {
        id: preview
        page: files; full: true
        action: item.bundled ? "share-network" : "floppy-disk"
        onTriggered: {
            if (item.bundled) { Theme.shell.openApp("connect", null, {file:item}); return }
            files.pendingCopy = item
            preview.dismiss()
            files.chooseTab(0)
        }
        title: item.name || ""
        readonly property var item: files.selected || ({})
        readonly property string kind: item.kind || ""
        Item {
            anchors.fill: parent; anchors.margins: 18
            anchors.bottomMargin: preview.jsonFile ? 175 : 117
            Image {
                anchors.fill: parent; visible: preview.kind === "image"
                source: visible ? preview.item.url : ""
                fillMode: Image.PreserveAspectFit; autoTransform: true; asynchronous: true
                sourceSize: Qt.size(1024, 1536)
            }
            ElasticView {
                visible: preview.kind === "text"
                anchors.fill: parent
                contentHeight: body.implicitHeight + 32
                Label {
                    id: body
                    width: parent.width
                    elide: Text.ElideNone; wrapMode: Text.Wrap
                }
            }
            Column {
                visible: preview.kind === "audio"; width: parent.width; anchors.centerIn: parent; spacing: 22
                AlbumCover {
                    width: Math.min(parent.width * 0.72, 240); anchors.horizontalCenter: parent.horizontalCenter
                    playing: files.player.playing && files.player.title === preview.item.title
                }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: preview.item.title || ""; font.pixelSize: 22 }
                GlassButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    selected: true; symbol: files.player.playing && files.player.track.url === preview.item.url ? "pause" : "play"
                    label: symbol === "play" ? Theme.tr("Reproducir") : Theme.tr("Pausar")
                    onClicked: files.play()
                }
            }
            Glyph {
                anchors.centerIn: parent; width: 88
                visible: preview.kind === "file" || preview.kind === "video"
                symbol: preview.kind === "video" ? "play-circle" : "file"; ink: files.accent
            }
        }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            spacing: 12
            Row {
                width: parent.width; spacing: 8
                Label {
                    height: 44; width: parent.width - 54; color: Theme.secondary
                    text: preview.kind ? Theme.fileSize(preview.item.size) + " · " + preview.item.date : ""
                }
                GlassButton {
                    height: 44; width: 44; symbol: "share-network"
                    onClicked: Theme.shell.openApp("connect", null, {file:preview.item})
                }
            }
            GlassButton {
                visible: preview.jsonFile
                width: parent.width; symbol: "tiktok-logo"; label: Theme.tr("Leer chats de TikTok")
                onClicked: { Theme.shell.openApp("tiktok", null, {archive:preview.item.path}); preview.dismiss() }
            }
            GlassButton {
                visible: preview.kind === "file" && /\.zip$/i.test(preview.item.name || "")
                width: parent.width; selected: true; accent: files.accent
                label: Theme.tr("Importar fotos y vídeos del ZIP")
                onClicked: Theme.shell.openApp("gallery", null, {archive:preview.item.path})
            }
            GlassButton {
                visible: preview.kind && preview.kind !== "file"
                width: parent.width; selected: true; accent: files.accent
                label: ({image:"Abrir en Galería", audio:"Abrir en Música", text:Theme.tr("Copiar a Notas"), video:"Abrir en Vídeo"})[preview.kind] || ""
                onClicked: {
                    const item = preview.item
                    if (item.kind === "image") Theme.shell.openApp("gallery", null, {photo:item})
                    if (item.kind === "audio") {
                        if (!files.player.hasSession || files.player.track.url !== item.url) files.play()
                        Theme.shell.openApp("music")
                    }
                    if (item.kind === "text") Theme.shell.openApp("notes", null, {title:item.title, body:body.text})
                    if (item.kind === "video") Theme.shell.openApp("video", null, {clip:item})
                    preview.dismiss()
                }
            }
        }
        readonly property bool jsonFile: preview.kind === "text" && /\.json$/i.test(preview.item.name || "")
    }
}
