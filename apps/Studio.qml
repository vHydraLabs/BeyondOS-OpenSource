import QtQuick
import "../BeyondUI"

AppPage {
    id: studio
    title: Theme.tr("Estudio"); accent: Theme.options.autoAccent ? Theme.accent : "#edafe5"; action: "plus"; offset: scroll.contentY
    property int tab: 0
    property var photo: null
    property var reference: null
    property var layers: []
    property int current: 0
    property string picking: "photo"
    property var saved: null
    property bool erase: false
    readonly property bool collage: tab === 2
    readonly property bool hasInput: collage ? !!layers.length : !!photo
    readonly property var selectedLayer: layers[current] || null
    function pick(purpose) {
        picking = purpose
        picker.pick(purpose === "clip" ? "video" : "image")
    }
    function select(item) {
        photo = item
        mask.strokes = []
        reference = null
        erase = false
        operation.status = ""
        scroll.contentY = 0
    }
    function layout(items) {
        const n = Math.ceil(Math.sqrt(items.length))
        const rows = Math.ceil(items.length / n)
        layers = items.slice(0,9).map((p,i) => Object.assign({}, p, {
            x:(i % n + 0.5)/n, y:(Math.floor(i/n) + 0.5)/rows, size:1/n
        }))
        current = Math.max(0, layers.length - 1)
    }
    function addLayer(item) {
        if (layers.length >= 9) { Theme.shell.notify("Puedes usar hasta nueve capas."); return }
        layers = layers.concat([Object.assign({},item,{x:0.5, y:0.5, size:layers.length ? 0.58 : 1})])
        current = layers.length - 1
    }
    function change(index, diff) {
        const copy = layers.slice()
        copy[index] = Object.assign({}, copy[index], diff)
        layers = copy
        current = index
    }
    function shift(raise) {
        const copy = layers.slice()
        const top = copy.splice(current, 1)[0]
        if (raise) copy.push(top)
        current = Math.max(0, copy.length - 1)
        layers = copy
    }
    function run() {
        if (operation.busy) return
        if (collage) operation.start("collage", {layers:layers})
        else if (tab === 0) operation.start("edit", {path:photo.path, prompt:prompt.text, reference:reference ? reference.path : ""})
        else if (erase) operation.start("erase", {path:photo.path, strokes:mask.strokes})
        else operation.start("cutout", {path:photo.path})
    }
    onTriggered: pick(collage ? "layer" : "photo")
    onOpened: payload => {
        if (operation.busy || !payload.photos || !payload.photos.length) return
        select(payload.photos[0])
        tab = payload.tab || 0
        if (collage) layout(payload.photos)
    }
    property real toolIn: 1
    NumberAnimation { id: toolRun; target: studio; property: "toolIn"; from: 0; to: 1; duration: Motion.ms(480); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot }
    onTabChanged: {
        if (!Motion.off) toolRun.restart()
        scroll.contentY = 0
        if (collage && !layers.length && photo) addLayer(photo)
    }
    Job {
        id: operation
        onDone: result => {
            studio.saved = result.item
            library.scanMedia("image")
            if (studio.foreground) finished.show()
            else Theme.shell.badge("gallery", 1)
        }
    }
    ElasticView {
        id: scroll
        anchors.fill: parent; bottomMargin: 81
        contentHeight: stack.implicitHeight + 24
        Column {
            id: stack
            x: 16; width: parent.width - 32; spacing: 13
            Rectangle {
                id: canvas
                width: parent.width; height: studio.collage ? width : Math.min(318, width*0.75)
                color: "#19191d"; radius: studio.collage ? 0 : 27
                border.width: 1; border.color: "#23ffffff"; clip: true
                InkPad {
                    id: mask
                    visible: !!studio.photo && !studio.collage
                    anchors.centerIn: parent
                    width: Math.min(parent.width-4, (parent.height-4) * aspect)
                    height: width / aspect
                    photo: studio.photo && !studio.collage ? studio.photo.url : ""
                    pen: 29; color: "#b1fc86c9"
                    drawing: studio.tab === 1 && studio.erase && !operation.busy
                }
                Repeater {
                    model: studio.collage ? studio.layers : []
                    Item {
                        id: tile
                        required property int index
                        required property var modelData
                        width: parent.width*modelData.size; height: width
                        x: parent.width*modelData.x-width/2 + (drag.active ? drag.translation.x : 0)
                        y: parent.height*modelData.y-height/2 + (drag.active ? drag.translation.y : 0)
                        Image {
                            anchors.fill: parent; source: tile.modelData.url; autoTransform: true
                            sourceSize: Qt.size(900,900); asynchronous: true; fillMode: Image.PreserveAspectFit
                        }
                        Rectangle {
                            anchors.fill: parent; color: "transparent"; border.color: studio.accent
                            border.width: tile.index === studio.current ? 2 : 0
                        }
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: studio.current = tile.index }
                        DragHandler {
                            id: drag; target: null
                            onActiveChanged: {
                                if (active) { studio.current = tile.index; return }
                                const x = tile.modelData.x + translation.x/canvas.width
                                const y = tile.modelData.y + translation.y/canvas.height
                                studio.change(tile.index, {x:Math.min(1,Math.max(0,x)),y:Math.min(1,Math.max(0,y))})
                            }
                        }
                    }
                }
                Column {
                    visible: !studio.hasInput; anchors.centerIn: parent; spacing: 16
                    Glyph {
                        anchors.horizontalCenter: parent.horizontalCenter; width: 54; ink: studio.accent
                        symbol: studio.collage ? "squares-four" : studio.tab ? "selection-foreground" : "magic-wand"
                    }
                    GlassButton {
                        label: studio.collage ? Theme.tr("Añadir capa") : Theme.tr("Elegir foto"); selected: true; accent: studio.accent
                        onClicked: studio.triggered()
                    }
                }
            }
            Column {
                width: parent.width; visible: studio.tab === 0; spacing: 12
                opacity: Math.min(1, studio.toolIn)
                scale: 0.88 + 0.12 * studio.toolIn
                transform: Translate { y: (1 - studio.toolIn) * Motion.dist(90) }
                Label { x: 4; text: "Photo Agent"; font.pixelSize: 22; font.weight: Font.DemiBold }
                GlassField {
                    id: prompt
                    width: parent.width; hint: Theme.tr("Más luz y menos contraste…"); symbol: "sparkle"
                    onAccepted: if (studio.photo) studio.run()
                }
                Row {
                    width: parent.width; spacing: 7
                    Repeater {
                        model: ["Bolt B&W","Prem Rose","Retrato"]
                        GlassButton {
                            required property string modelData
                            width: (stack.width-14)/3; fontSize: 13
                            label: modelData; selected: prompt.text === modelData; accent: studio.accent
                            onClicked: prompt.text = modelData
                        }
                    }
                }
                GroupCard {
                    ActionRow {
                        title: studio.reference ? Theme.tr("Quitar referencia") : Theme.tr("Copiar luz y color")
                        subtitle: studio.reference ? studio.reference.name : Theme.tr("Elige otra foto como referencia")
                        preview: studio.reference ? studio.reference.url : ""
                        symbol: "palette"; ink: studio.accent; trailing: studio.reference ? "x" : "caret-right"
                        onClicked: if (studio.reference) studio.reference = null; else studio.pick("reference")
                    }
                }
                Paragraph { text: Theme.tr("Puedes combinar luz, color, calidez, nitidez, giro y recorte cuadrado. Se guarda una copia.") }
            }
            Column {
                width: parent.width; visible: studio.tab === 1; spacing: 12
                opacity: Math.min(1, studio.toolIn)
                scale: 0.88 + 0.12 * studio.toolIn
                transform: Translate { y: (1 - studio.toolIn) * Motion.dist(90) }
                Segments {
                    width: parent.width; options: ["Extraer sujeto","Borrador"]; selected: studio.erase ? 1 : 0; accent: studio.accent
                    onPicked: i => { studio.erase = i === 1; mask.strokes = [] }
                }
                Paragraph {
                    text: studio.erase ? Theme.tr("Pinta sobre el objeto para rellenar la zona con LaMa. La primera vez se descarga el modelo.") :
                        "Crea un recorte con fondo transparente o un sticker animado de los primeros tres segundos de un vídeo."
                }
                GlassButton {
                    visible: studio.erase; width: parent.width; symbol: "arrow-counter-clockwise"
                    label: Theme.tr("Deshacer trazo"); enabled: !!mask.strokes.length; onClicked: mask.undo()
                }
                GlassButton {
                    visible: !studio.erase; width: parent.width; symbol: "film-strip"; label: Theme.tr("Crear sticker de vídeo")
                    enabled: !operation.busy; onClicked: studio.pick("clip")
                }
            }
            Column {
                width: parent.width; visible: studio.collage && !!studio.selectedLayer; spacing: 12
                opacity: Math.min(1, studio.toolIn)
                transform: Translate { y: (1 - studio.toolIn) * Motion.dist(90) }
                Row {
                    width: parent.width; spacing: 6
                    GlassButton {
                        symbol: "plus"; width: 48; enabled: studio.layers.length < 9
                        onClicked: studio.pick("layer")
                    }
                    GlassButton {
                        symbol: "squares-four"; width: 48
                        Accessible.name: Theme.tr("Ordenar en cuadrícula")
                        onClicked: studio.layout(studio.layers)
                    }
                    GlassButton {
                        width: parent.width - 162
                        label: Theme.tr("Subir capa ") + (studio.current+1); enabled: studio.current < studio.layers.length - 1
                        onClicked: studio.shift(true)
                    }
                    GlassButton { width: 48; symbol: "trash"; ink: Theme.danger; onClicked: studio.shift(false) }
                }
                ControlsSlider {
                    width: parent.width; label: Theme.tr("Tamaño de la capa"); symbol: "arrows-out"; accent: studio.accent
                    value: studio.selectedLayer ? studio.selectedLayer.size/1.5 : 0.5; minimum: 0.08
                    displayValue: Math.round(preview*150) + " %"
                    onMoved: amount => studio.change(studio.current,{size:amount*1.5})
                }
                Paragraph { text: Theme.tr("Arrastra cada foto dentro del lienzo. Usa el botón de cuadrícula para repartir las capas.") }
            }
            GlassButton {
                width: parent.width; selected: true; accent: studio.accent
                enabled: operation.busy || studio.hasInput
                symbol: operation.busy ? "x" : "download-simple"
                label: operation.busy ? Theme.tr("Cancelar") : studio.collage ? Theme.tr("Guardar collage") :
                    studio.tab === 0 ? Theme.tr("Aplicar edición") : studio.erase ? Theme.tr("Borrar selección") : Theme.tr("Guardar recorte")
                onClicked: if (operation.busy) operation.cancel(); else studio.run()
            }
            Paragraph { visible: !!operation.status; text: operation.status; color: studio.accent }
        }
    }
    FloatingTabs {
        view: scroll
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
        width: parent.width - 32; current: studio.tab; accent: studio.accent
        choices: [["magic-wand","Editar"],["selection-foreground","Recorte"],["squares-four","Collage"]]
        onPicked: index => studio.tab = index
    }
    sheets: [
        MediaPicker {
            id: picker; page: studio
            onChosen: item => {
                if (studio.picking === "reference") studio.reference = item
                else if (studio.picking === "layer") studio.addLayer(item)
                else if (studio.picking === "clip") operation.start("sticker", {path:item.path})
                else studio.select(item)
            }
        },
        GlassSheet {
            id: finished; page: studio; title: Theme.tr("Guardado en Galería"); sheetHeight: 492
            Compare {
                width: parent.width - 32; x: 16; height: parent.height - 66
                before: finished.opened && studio.photo && !studio.collage ? studio.photo.url : ""
                after: finished.opened && studio.saved && !studio.saved.name.endsWith(".webp") ? studio.saved.url : ""
            }
            AnimatedImage {
                width: parent.width - 32; x: 16; height: parent.height - 66
                source: finished.opened && studio.saved && studio.saved.name.endsWith(".webp") ? studio.saved.url : ""
                playing: finished.opened && studio.foreground
                fillMode: Image.PreserveAspectFit; asynchronous: true
            }
            Row {
                x: 16; width: parent.width - 32; anchors.bottom: parent.bottom; spacing: 8
                GlassButton {
                    width: (parent.width-8)/2; label: Theme.tr("Seguir editando")
                    onClicked: { finished.dismiss(); studio.select(studio.saved); studio.tab = 0 }
                }
                GlassButton {
                    width: (parent.width-8)/2; label: Theme.tr("Galería"); selected: true; accent: studio.accent
                    onClicked: { finished.dismiss(); Theme.shell.openApp("gallery", null, {photo:studio.saved}) }
                }
            }
        }
    ]
}
