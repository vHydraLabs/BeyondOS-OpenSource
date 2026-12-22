import QtQuick
import "../BeyondUI"

GlassSheet {
    id: tray
    title: Theme.tr("Mis stickers")
    sheetHeight: 548
    property int tab: 0
    readonly property bool syncing: opened && page.foreground
    property string picked
    property string previewUrl
    property var collection: []
    property var cached: ({})
    property bool loaded: false
    signal reuse(string key)
    onSyncingChanged: {
        whatsApp.stickerShelf(syncing)
        if (!syncing) { collection = []; cached = ({}); personal.clear(); loaded = false }
    }
    onOpenedChanged: if (opened) tab = 0
    onTabChanged: refresh()
    function refresh() {
        personal.clear()
        picked = ""
        previewUrl = ""
        if (tab === 4) return
        for (const item of collection) {
            if ((tab === 1 && !item.favorite) || (tab === 2 && !item.recent) || (tab === 3 && !item.chat)) continue
            personal.append({code:item.key, favorite:item.favorite, thumb:item.source || cached[item.key] || "", failed:false})
        }
    }
    ListModel { id: personal }
    Connections {
        target: whatsApp
        function onStickersReady(entries) {
            if (!tray.syncing) return
            tray.collection = entries
            tray.loaded = true
            tray.refresh()
        }
        function onStickerPreview(key, url) {
            if (!tray.syncing) return
            if (url) tray.cached[key] = url
            for (let i=0; i<personal.count; i++) {
                if (personal.get(i).code !== key) continue
                personal.setProperty(i,"thumb",url)
                personal.setProperty(i,"failed",!url)
                break
            }
        }
    }
    property bool busy
    property bool rendering: false
    property int selected: 0
    property string custom
    property int generation: 0
    signal browse()
    signal send(string path, var image)
    onClosing: { ++generation; rendering = false; custom = ""; picked = ""; previewUrl = "" }
    readonly property var pack: [
        ["¡Hola!", "#97ebbc", -9], ["JA JA", "#ffd565", 8], ["¡Sí!", "#8bdcff", -7],
        ["¡Vamos!", "#ffa8cc", 8], ["Gracias", "#bba8ff", -8], ["¿Qué?", "#ff9477", 9],
        ["Dale", "#f0eb91", -9], ["¡Genial!", "#8bdfda", 6]
    ]
    component Stamp: Item {
        required property var design
        height: width
        Rectangle {
            width: parent.width * 0.88; height: width * 0.76
            anchors.centerIn: parent; radius: width * 0.33
            rotation: parent.design[2]
            color: parent.design[1]; border.width: width * 0.045; border.color: "white"
            Rectangle {
                x: parent.width * 0.24; y: parent.height * 0.81
                width: parent.width * 0.21; height: width; rotation: 45
                color: parent.color; border.width: parent.border.width; border.color: "white"
            }
            Rectangle {
                x: parent.width * 0.19; y: parent.height * 0.6
                width: parent.width * 0.34; height: parent.height * 0.32
                color: parent.color
            }
            Label {
                anchors.centerIn: parent
                width: parent.width * 0.82; horizontalAlignment: Text.AlignHCenter
                text: parent.parent.design[0]; color: "#202032"
                font.weight: Font.ExtraBold; font.pixelSize: Math.max(10, width * 0.47)
                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 8
            }
        }
    }
    Segments {
        id: tabs
        x: 12; width: parent.width - 24
        options: ["Todos", "Favoritos", "Recientes", "Chats", "Crear"]; selected: tray.tab
        accent: "#8eebb5"; onPicked: index => tray.tab = index
    }
    Item {
        visible: tray.tab !== 4
        anchors { top: tabs.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
        GridView {
            id: grid
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footer.top; bottomMargin: 9 }
            clip: true; cellWidth: width / 4; cellHeight: cellWidth
            boundsBehavior: Flickable.DragAndOvershootBounds
            model: personal; cacheBuffer: 0
            delegate: GlassCard {
                required property string code
                required property string thumb
                required property bool favorite
                required property bool failed
                width: grid.cellWidth - 6; height: width
                tint: tray.picked === code ? "#35735f" : "#ff38383b"
                interactive: true; radius: 19; shadow: false
                Component.onCompleted: if (!thumb && tray.syncing && !failed) whatsApp.fetchSticker(code)
                Image {
                    anchors.fill: parent; anchors.margins: 5
                    source: thumb; asynchronous: true; sourceSize: Qt.size(180,180); fillMode: Image.PreserveAspectFit
                }
                Glyph {
                    visible: !thumb; anchors.centerIn: parent
                    symbol: failed ? "arrow-clockwise" : "cloud-arrow-down"; ink: Theme.secondary
                }
                Glyph { x: 4; y: 5; width: 17; symbol: "star"; ink: "#ffd373"; visible: favorite }
                onClicked: {
                    if (!thumb) { whatsApp.fetchSticker(code); return }
                    tray.picked = code
                    tray.previewUrl = thumb
                }
            }
            Paragraph {
                visible: !personal.count; anchors.centerIn: parent; width: parent.width - 24
                horizontalAlignment: Text.AlignHCenter
                text: !tray.loaded ? Theme.tr("Buscando tus stickers…") :
                    "No hay stickers sincronizados en esta sección. Desde el celular, envíate un sticker a tu propio chat y búscalo en Chats."
            }
        }
        Row {
            id: footer
            anchors.bottom: parent.bottom; width: parent.width; height: 68; spacing: 12
            AnimatedImage {
                source: tray.previewUrl; width: 68; height: 68; cache: false
                fillMode: Image.PreserveAspectFit; asynchronous: true; paused: !tray.syncing
            }
            GlassButton {
                width: parent.width - 80; anchors.verticalCenter: parent.verticalCenter
                selected: !!tray.picked; label: tray.picked ? Theme.tr("Enviar sticker") : Theme.tr("Elige un sticker")
                accent: "#8eebb5"; enabled: !!tray.picked && !tray.busy
                onClicked: tray.reuse(tray.picked)
            }
        }
    }
    Column {
        visible: tray.tab === 4
        width: parent.width - 32; x: 16; y: 63; spacing: 12
        Item {
            width: parent.width; height: 152
            Stamp {
                id: preview
                anchors.centerIn: parent; width: parent.height; design: tray.pack[tray.selected]
                visible: !tray.custom
            }
            Image {
                id: chosen
                visible: !!tray.custom; source: tray.custom
                anchors.fill: parent; sourceSize: Qt.size(512,512)
                autoTransform: true; asynchronous: true; fillMode: Image.PreserveAspectFit
            }
        }
        ElasticList {
            width: parent.width; height: 80; orientation: ListView.Horizontal; spacing: 7
            model: tray.pack
            delegate: GlassCard {
                required property int index
                required property var modelData
                width: 78; height: width; radius: 21; interactive: true
                tint: !tray.custom && tray.selected === index ? "#506cd6a3" : Theme.control
                onClicked: { tray.custom = ""; tray.selected = index }
                Stamp { width: 72; anchors.centerIn: parent; design: modelData }
            }
        }
        GlassButton {
            width: parent.width; label: Theme.tr("Crear desde Galería"); symbol: "images-square"
            enabled: !tray.busy && !tray.rendering
            onClicked: tray.browse()
        }
        GlassButton {
            width: parent.width; selected: true; label: Theme.tr("Enviar sticker"); symbol: "paper-plane-tilt"
            accent: "#8eebb5"; enabled: !tray.busy && !tray.rendering && (!tray.custom || chosen.status === Image.Ready)
            onClicked: {
                if (tray.custom) { tray.send(tray.custom, null); return }
                const token = tray.generation
                tray.rendering = preview.grabToImage(result => {
                    if (tray.generation !== token) return
                    tray.rendering = false
                    if (tray.opened && !tray.busy) tray.send("", result.image)
                }, Qt.size(512,512))
            }
        }
    }
}
