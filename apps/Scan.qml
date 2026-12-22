import QtQuick
import QtMultimedia
import "../BeyondUI"

AppPage {
    id: scan
    title: Theme.tr("OC"); action: "images-square"; accent: Theme.options.autoAccent ? Theme.accent : "#83e7cc"; offset: view.contentY
    property var image
    property int mode: 0
    property bool live: false
    property bool first: true
    property bool ready: false
    property string cameraState: "Abriendo cámara…"
    property var objects: []
    property var serving: ({})
    property int foodId: 0
    readonly property bool wantsCamera: ready && foreground && !image && !picker.opened && !foods.opened
    onTriggered: picker.pick("image")
    onOpened: payload => { if (payload.photo) select(payload.photo) }
    function select(item) {
        live = false
        operation.cancel()
        objects = []
        image = item
        output.text = ""
        operation.status = ""
    }
    function stopVision() {
        live = false
        if (operation.action === "vision") operation.cancel()
        jobs.submit("releaseVision", {})
    }
    function analyze() {
        if (operation.busy) return
        if (mode === 1) operation.start("ocr", {path:image ? image.path : ""})
        else if (image) operation.start("detect", {path:image.path})
        else {
            live = !live
            first = true
            if (!live) stopVision()
        }
    }
    function calculate(id) {
        if (id) foodId = id
        nutrition.start("food", {id:foodId, grams:weight.text})
    }
    Component.onCompleted: { ready = true; calculate(0) }
    Component.onDestruction: {
        cameraStream.release(cameraView.videoSink)
        jobs.submit("releaseVision", {})
    }
    onWantsCameraChanged: {
        if (wantsCamera) cameraStream.start(cameraView.videoSink, "scan")
        else {
            cameraStream.release(cameraView.videoSink)
            if (live) stopVision()
        }
    }
    onForegroundChanged: if (ready && !foreground) stopVision()
    Connections {
        target: cameraStream
        function onState(message) { if (scan.wantsCamera) scan.cameraState = message }
    }
    Timer {
        interval: 350; repeat: true; triggeredOnStart: true
        running: scan.live && scan.wantsCamera && !scan.cameraState
        onTriggered: if (!operation.busy) {
            operation.start("vision", {first:scan.first})
            scan.first = false
        }
    }
    Job {
        id: operation
        onDone: result => {
            if (action === "ocr") output.text = result.text
            else if (action === "pdf") Theme.shell.notify(result.message)
            else {
                scan.objects = result.objects
                if (scan.mode === 2) {
                    const item = result.objects.find(o => o.food > 0)
                    if (item && item.food !== scan.foodId) scan.calculate(item.food)
                }
            }
        }
        onError: message => { scan.live = false }
    }
    Job {
        id: nutrition
        onDone: result => { scan.serving = result; scan.foodId = result.id }
        onError: message => Theme.shell.notify(message)
    }
    ElasticView {
        id: view
        anchors.fill: parent
        contentHeight: stack.implicitHeight + 32
        Column {
            id: stack
            width: parent.width - 32; x: 16; spacing: 13
            Segments {
                width: parent.width; options: ["Objetos", "Texto", "Comida"]; selected: scan.mode; accent: scan.accent
                onPicked: i => {
                    if (scan.live) scan.stopVision()
                    scan.mode = i
                    scan.objects = []
                    operation.status = ""
                }
            }
            Rectangle {
                width: parent.width; height: Math.min(316, width * 0.76); color: "#101012"; radius: 27
                VideoOutput {
                    id: cameraView
                    visible: scan.wantsCamera && !scan.cameraState
                    anchors.fill: parent; anchors.margins: 8
                    fillMode: VideoOutput.PreserveAspectFit
                }
                Image {
                    id: source
                    anchors.fill: cameraView; fillMode: Image.PreserveAspectFit
                    source: scan.image ? scan.image.url : ""; autoTransform: true; asynchronous: true; sourceSize: Qt.size(1024,1024)
                }
                Item {
                    anchors.centerIn: parent
                    width: scan.image ? source.paintedWidth : cameraView.contentRect.width
                    height: scan.image ? source.paintedHeight : cameraView.contentRect.height
                    visible: scan.mode !== 1
                    Repeater {
                        model: scan.objects
                        Rectangle {
                            required property var modelData
                            x: modelData.x * parent.width; y: modelData.y * parent.height
                            width: modelData.w * parent.width; height: modelData.h * parent.height
                            color: "transparent"; radius: 11; border.width: 2; border.color: scan.accent
                            Rectangle {
                                width: tag.implicitWidth + 14; height: 24; radius: 8; color: scan.accent
                                x: Math.min(0, parent.parent.width - parent.x - width)
                                Label {
                                    id: tag
                                    anchors.centerIn: parent; text: Theme.tr(parent.parent.modelData.label) + " · " + parent.parent.modelData.score + "%"
                                    color: "#162e29"; font.pixelSize: 12; font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }
                Column {
                    anchors.centerIn: parent; visible: !scan.image && !!scan.cameraState; spacing: 13
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: 43; symbol: "scan"; ink: scan.accent }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.tr(scan.cameraState) }
                    GlassButton { label: Theme.tr("Elegir foto"); onClicked: picker.pick("image") }
                }
            }
            Row {
                width: parent.width; spacing: 9
                GlassButton {
                    width: 54; height: 54; symbol: scan.image ? "camera" : "images-square"
                    onClicked: if (scan.image) scan.select(null); else picker.pick("image")
                }
                GlassButton {
                    width: parent.width - 63; height: 54; selected: true; accent: scan.accent
                    symbol: scan.live ? "stop" : scan.mode === 1 ? "text-t" : "scan"
                    label: scan.live ? Theme.tr("Pausar") : scan.mode === 1 ? Theme.tr("Leer texto") : scan.image ? Theme.tr("Examinar foto") : Theme.tr("Escanear en vivo")
                    enabled: scan.live || (!operation.busy && (!!scan.image || !scan.cameraState))
                    onClicked: scan.analyze()
                }
            }
            Paragraph {
                text: operation.status || (scan.mode === 1 ? Theme.tr("Reconoce español e inglés. Puedes corregir el texto antes de exportarlo.") :
                    scan.objects.length ? scan.objects.map(o => Theme.tr(o.label)).join("  ·  ") : Theme.tr("Reconocimiento en el dispositivo. El primer uso descarga el modelo."))
            }
            Column {
                width: parent.width; visible: scan.mode === 1; spacing: 10
                TextBox { id: output; width: parent.width; height: 184; hint: Theme.tr("Texto del documento") }
                Row {
                    width: parent.width; spacing: 8
                    GlassButton {
                        width: (parent.width-8)/2; label: Theme.tr("Traducir"); symbol: "translate"; enabled: !!output.text
                        onClicked: Theme.shell.openApp("translate", null, {text:output.text})
                    }
                    GlassButton {
                        width: (parent.width-8)/2; label: Theme.tr("PDF editable"); symbol: "file-pdf"; enabled: !!output.text && !operation.busy
                        onClicked: operation.start("pdf", {text:output.text, title:Theme.tr("Escaneo OC")})
                    }
                }
            }
            Column {
                visible: scan.mode === 2; width: parent.width; spacing: 12
                GroupCard {
                    ActionRow { title: scan.serving.name || Theme.tr("Elegir alimento"); symbol: "leaf"; ink: scan.accent; onClicked: foods.show() }
                }
                Row {
                    width: parent.width; spacing: 9
                    GlassField {
                        id: weight
                        width: parent.width - 145; hint: Theme.tr("Gramos"); text: "100"; input.inputMethodHints: Qt.ImhFormattedNumbersOnly
                        onAccepted: scan.calculate(0)
                    }
                    GlassButton { width: 136; label: Theme.tr("Calcular"); onClicked: scan.calculate(0) }
                }
                GroupCard {
                    ActionRow { title: Theme.tr("Energía"); value: (scan.serving.kcal || 0) + " kcal"; symbol: "lightning"; ink: "#ffe29a"; trailing: ""; interactive: false }
                    ActionRow { title: Theme.tr("Proteína"); value: (scan.serving.protein || 0) + " g"; trailing: ""; interactive: false }
                    ActionRow { title: Theme.tr("Grasas"); value: (scan.serving.fat || 0) + " g"; trailing: ""; interactive: false }
                    ActionRow { title: Theme.tr("Carbohidratos"); value: (scan.serving.carbs || 0) + " g"; trailing: ""; interactive: false }
                }
                Paragraph { text: Theme.tr("Estimación para ") + (scan.serving.grams || 100) + Theme.tr(" g según USDA FoodData Central. Confirma el alimento y pesa la porción.") }
            }
        }
    }
    sheets: [
        MediaPicker { id: picker; page: scan; onChosen: item => scan.select(item) },
        GlassSheet {
            id: foods; page: scan; full: true; title: Theme.tr("Alimento")
            ElasticList {
                anchors.fill: parent; anchors.margins: 16; spacing: 0
                model: scan.serving.choices || []
                delegate: GroupedRow {
                    required property var modelData
                    title: modelData.name; symbol: "leaf"; ink: scan.accent
                    onClicked: { scan.stopVision(); foods.dismiss(); scan.calculate(modelData.id) }
                }
            }
        }
    ]
}
