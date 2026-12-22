import QtQuick
import "../BeyondUI"

AppPage {
    id: gallery
    title: Theme.tr("Galería"); action: "cloud"
    accent: Theme.options.autoAccent ? Theme.accent : "#f5bcda"
    offset: grid.contentY
    property var photos: []
    property var favorites: Theme.load("favorites", [])
    property var selection: []
    property int tab: 0
    property int position: 0
    property var outsidePhoto: null
    property bool importing: false
    property string archive: ""
    property string importStatus: ""
    property string album
    readonly property var visiblePhotos: photos.filter(p => tab === 0 || (tab === 1 ? favorites.includes(p.url) :
                                                         tab === 2 ? p.imported : p.path.startsWith(album + "/")))
    readonly property var current: outsidePhoto || visiblePhotos[position] || null
    readonly property string currentUrl: current ? current.url : ""
    onCurrentUrlChanged: { stage.turns = 0; zoom.scale = 1 }
    onTriggered: cloud.show()
    onForegroundChanged: if (foreground) library.scanMedia("image")
    Component.onCompleted: library.scanMedia("image")
    onOpened: payload => {
        if (payload.album) {
            viewer.dismiss()
            album = payload.album
            tab = 3
            library.scanMedia("image")
        }
        if (payload.archive) { archive = payload.archive; importStatus = ""; cloud.show() }
        if (payload.photo) {
            outsidePhoto = payload.photo
            viewer.show()
        }
    }
    function toggle(list, element) {
        return list.includes(element) ? list.filter(x => x !== element) : list.concat([element])
    }
    function view(index, from) {
        position = index
        outsidePhoto = null
        viewer.show(from)
    }
    function select(photo) {
        if (selection.indexOf(photo.url) < 0 && selection.length >= 9) {
            Theme.shell.notify("Puedes seleccionar hasta 9 fotos.")
            return
        }
        selection = toggle(selection, photo.url)
    }
    Connections {
        target: library
        function onMediaReady(kind, items) {
            if (kind !== "image") return
            const url = gallery.outsidePhoto ? "" : gallery.currentUrl
            gallery.photos = items
            if (url) {
                const index = gallery.visiblePhotos.findIndex(p => p.url === url)
                if (index >= 0) gallery.position = index
            }
        }
        function onPhotoAdded(url) { library.scanMedia("image") }
    }
    Connections {
        target: googlePhotos
        function onStatus(text) { gallery.importStatus = text }
        function onFinished(text) {
            gallery.importing = false
            gallery.importStatus = text
            library.scanMedia("image")
        }
    }
    Segments {
        id: filter
        x: 16; width: parent.width - 32
        options: gallery.album ? ["Fotos","Favoritas","Google Fotos","Álbum"] : ["Fotos", "Favoritas", "Google Fotos"]
        selected: gallery.tab; accent: gallery.accent
        onPicked: index => { gallery.tab = index; grid.positionViewAtBeginning() }
    }
    GridView {
        id: grid
        readonly property Item edges: ScrollEdges { view: grid }
        anchors { fill: parent; topMargin: 62; leftMargin: 10; rightMargin: 10; bottomMargin: 76 }
        cellWidth: width / 3; cellHeight: cellWidth
        boundsBehavior: Flickable.DragAndOvershootBounds
        clip: true
        model: gallery.visiblePhotos
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            width: grid.cellWidth; height: width
            Appear { id: enter; index: tile.index; step: 45; distance: 90; duration: 560 }
            opacity: enter.opacity; scale: enter.scale
            transform: Translate { y: enter.offset }
            GlassCard {
                anchors.fill: parent; anchors.margins: 5; radius: 20
                property bool selected: gallery.selection.includes(tile.modelData.url)
                tint: selected ? gallery.accent : Theme.surface
                interactive: true
                onClicked: if (gallery.selection.length) gallery.select(tile.modelData); else gallery.view(tile.index, tile)
                onHeld: gallery.select(tile.modelData)
                Image {
                    anchors.fill: parent; anchors.margins: 7; clip: true
                    source: tile.modelData.url; sourceSize: Qt.size(320, 320)
                    autoTransform: true; asynchronous: true; fillMode: Image.PreserveAspectCrop
                }
                Rectangle {
                    visible: parent.selected || gallery.favorites.includes(tile.modelData.url)
                    x: 9; y: 9; width: 28; height: 28; radius: 14; color: "#bd122337"
                    Glyph { anchors.centerIn: parent; width: 18; symbol: parent.parent.selected ? "check" : "heart"; ink: gallery.accent }
                }
            }
        }
        Label {
            visible: !grid.count; anchors.centerIn: parent; color: Theme.secondary
            text: gallery.tab === 1 ? Theme.tr("Sin favoritas") : Theme.tr("Sin fotos importadas")
        }
    }
    Row {
        x: 16; width: parent.width - 32; spacing: 10
        anchors { bottom: parent.bottom; bottomMargin: 13 }
        GlassButton {
            width: parent.width - 66; height: 52; selected: true; accent: gallery.accent
            symbol: gallery.selection.length ? "squares-four" : "cloud"
            label: gallery.selection.length ? Theme.tr("Crear collage · ") + gallery.selection.length : Theme.tr("Importar de Google Fotos")
            onClicked: {
                if (!gallery.selection.length) { cloud.show(); return }
                const chosen = gallery.photos.filter(p => gallery.selection.includes(p.url))
                Theme.shell.openApp("studio", null, {photos:chosen, tab:2})
                gallery.selection = []
            }
        }
        GlassButton {
            width: 56; height: 52; symbol: gallery.selection.length ? "x" : "camera"
            onClicked: if (gallery.selection.length) gallery.selection = []; else Theme.shell.openApp("camera")
        }
    }

    sheets: [
        GlassSheet {
            id: viewer
            page: gallery; full: true
            title: gallery.current ? gallery.current.name : ""
            action: "arrow-clockwise"
            onTriggered: stage.rotateRight()
            onClosing: { zoom.scale = 1; stage.turns = 0 }
            RotatingStage {
                id: stage
                anchors.fill: parent; anchors.bottomMargin: 106
                Image {
                    id: zoom
                    anchors.fill: parent; fillMode: Image.PreserveAspectFit; autoTransform: true
                    sourceSize: Qt.size(1600, 2100); asynchronous: true
                    source: viewer.visible && gallery.current ? gallery.current.url : ""
                    Behavior on scale { enabled: !pinch.active; SpringAnimation { spring: 4; damping: 0.3; epsilon: 0.002 } }
                    // La foto se arrastra con el dedo: de lado pasa, hacia abajo se achica y se cierra.
                    property real dx: 0
                    property real dy: 0
                    Behavior on dx { enabled: !swipe.active; SpringAnimation { spring: 4; damping: 0.32; epsilon: 0.3 } }
                    Behavior on dy { enabled: !swipe.active; SpringAnimation { spring: 4; damping: 0.32; epsilon: 0.3 } }
                    transform: [
                        Scale { origin.x: zoom.width / 2; origin.y: zoom.height / 2; xScale: 1 - Math.min(0.45, Math.max(0, zoom.dy) / 700); yScale: xScale },
                        Translate { x: zoom.dx; y: zoom.dy }
                    ]
                    PinchHandler { id: pinch; minimumScale: 1; maximumScale: 4 }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onDoubleTapped: zoom.scale = zoom.scale > 1 ? 1 : 2 }
                    NumberAnimation { id: slideIn; target: zoom; property: "dx"; to: 0; duration: Motion.ms(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
                    DragHandler {
                        id: swipe
                        target: null
                        enabled: zoom.scale <= 1.01
                        property point distance
                        onTranslationChanged: if (active) {
                            distance = Qt.point(translation.x, translation.y)
                            const down = distance.y > Math.abs(distance.x)
                            zoom.dx = down || gallery.visiblePhotos.length > 1 && !gallery.outsidePhoto ? distance.x : distance.x * 0.2
                            zoom.dy = down ? distance.y : 0
                        }
                        onActiveChanged: {
                            if (active) { distance = Qt.point(0, 0); return }
                            if (zoom.dy > 110) { viewer.dismiss(); zoom.dx = 0; zoom.dy = 0; return }
                            const next = gallery.position + (distance.x < 0 ? 1 : -1)
                            zoom.dy = 0
                            if (Math.abs(distance.x) > 60 && !gallery.outsidePhoto && next >= 0 && next < gallery.visiblePhotos.length) {
                                const side = distance.x < 0 ? 1 : -1
                                gallery.position = next
                                slideIn.from = side * zoom.width
                                slideIn.restart()
                            } else zoom.dx = 0
                        }
                    }
                }
            }
            Column {
                width: parent.width; anchors.bottom: parent.bottom; spacing: 14
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: gallery.current ? (gallery.current.bundled ? Theme.tr("Fondo de BeyondOS") : gallery.current.date) + " · " + Theme.fileSize(gallery.current.size) : ""
                    font.pixelSize: 13; color: Theme.secondary
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 9
                    GlassButton {
                        symbol: "heart"; accent: gallery.accent
                        selected: gallery.current ? gallery.favorites.includes(gallery.current.url) : false
                        onClicked: {
                            gallery.favorites = gallery.toggle(gallery.favorites, gallery.current.url)
                            Theme.save("favorites", gallery.favorites)
                            if (gallery.tab === 1) viewer.dismiss()
                        }
                    }
                    GlassButton {
                        symbol: "sliders-horizontal"; label: Theme.tr("Editar")
                        onClicked: Theme.shell.openApp("studio", null, {photos:[gallery.current], tab:0})
                    }
                    GlassButton {
                        symbol: "note-pencil"
                        onClicked: Theme.shell.openApp("notes", null, {photo:gallery.current.url})
                    }
                    GlassButton {
                        symbol: "image"; Accessible.name: Theme.tr("Usar como fondo")
                        onClicked: {
                            Theme.configure({wallpaper: gallery.current.bundled && gallery.current.name === "wallpaper.jpg" ? "" : gallery.current.url})
                            Theme.shell.notify("Fondo actualizado")
                        }
                    }
                    GlassButton {
                        visible: !!gallery.current && !gallery.current.bundled
                        symbol: "trash-simple"; ink: Theme.danger
                        onClicked: remove.show()
                    }
                }
            }
        },
        GlassSheet {
            id: remove
            page: gallery; title: Theme.tr("Eliminar foto"); sheetHeight: 270
            Column {
                width: parent.width - 36; x: 18; spacing: 10
                Label { width: parent.width; text: gallery.current ? gallery.current.name : ""; color: Theme.secondary }
                GlassButton {
                    width: parent.width; label: Theme.tr("Mover a la papelera local"); symbol: "trash-simple"; ink: Theme.danger
                    onClicked: {
                        const item = gallery.current
                        remove.dismiss(); viewer.dismiss()
                        if (item) library.trashPhoto(item.path)
                    }
                }
                GlassButton {
                    visible: !!gallery.current && !!gallery.current.imported
                    width: parent.width; label: Theme.tr("Gestionar borrado en Google Fotos"); symbol: "cloud"; fontSize: 14
                    onClicked: backend.browser("https://photos.google.com/")
                }
            }
        },
        GlassSheet {
            id: cloud
            page: gallery; title: Theme.tr("Google Fotos"); sheetHeight: 438
            readonly property bool available: googlePhotos.configured()
            onClosing: if (!gallery.importing) gallery.archive = ""
            Column {
                x: 18; width: parent.width - 36; spacing: 15
                Label {
                    width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone
                    color: Theme.secondary; lineHeight: 1.12
                    text: gallery.importStatus || (gallery.archive || googlePhotos.hasArchive()
                        ? Theme.tr("Guarda una copia local de las fotos y vídeos del ZIP. Los originales se conservan en Google Fotos.")
                        : cloud.available
                        ? Theme.tr("Elige las fotos y vídeos que quieras guardar en BeyondOS. Google te pedirá permiso en el navegador.")
                        : "Para importar, activa Google Photos Picker API y guarda el cliente OAuth de escritorio en ~/.config/BeyondOS/google-client.json. En Docker, vuelve a iniciar web.sh.")
                }
                GlassButton {
                    visible: gallery.importing || cloud.available; width: parent.width
                    label: gallery.importing ? Theme.tr("Cancelar") : Theme.tr("Seleccionar en Google Fotos")
                    selected: true; accent: gallery.accent
                    onClicked: {
                        if (gallery.importing) googlePhotos.stop()
                        else { gallery.importing = true; googlePhotos.start() }
                    }
                }
                GlassButton {
                    visible: !gallery.importing
                    width: parent.width; symbol: "download-simple"
                    label: gallery.archive || googlePhotos.hasArchive() ? Theme.tr("Importar ZIP de Google Fotos") : Theme.tr("Buscar ZIP en Archivos")
                    onClicked: {
                        if (!gallery.archive && !googlePhotos.hasArchive()) {
                            cloud.dismiss(); Theme.shell.openApp("files"); return
                        }
                        gallery.importing = true
                        googlePhotos.importZip(gallery.archive)
                    }
                }
                GlassButton {
                    width: parent.width; symbol: "globe"; label: Theme.tr("Abrir Google Fotos")
                    onClicked: backend.browser("https://photos.google.com/")
                }
            }
        }
    ]
}
