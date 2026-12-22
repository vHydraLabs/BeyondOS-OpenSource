import QtQuick
import QtMultimedia
import "../BeyondUI"

AppPage {
    id: camera
    title: Theme.tr("Cámara")
    compact: true
    headerVisible: false
    accent: Theme.options.autoAccent ? Theme.accent : "#ffa057"
    property int inputs: 0
    property real zoom: 1
    property int delay: 0
    property int remaining: 0
    property bool grid: false
    readonly property bool busy: filming || saving || remaining > 0
    function shoot() {
        if (remaining) { remaining = 0; return }
        if (delay && !filming) remaining = delay
        else captureNow()
    }
    function captureNow() {
        if (status || !foreground || saving) return
        const ratio = stage.width / stage.height
        cameraStream.frameSettings(zoom, cover ? (stage.angle % 180 ? 1 / ratio : ratio) : 0, stage.angle / 90)
        if (videoMode) {
            if (filming) { saving = true; cameraStream.finishClip() }
            else { seconds = 0; filming = cameraStream.startClip() }
        } else {
            saving = true
            flash.restart()
            if (!Motion.off) { blink.restart(); flying.throwIt() }
            cameraStream.capture()
        }
    }
    Timer {
        interval: 1000; running: camera.remaining > 0; repeat: true
        onTriggered: if (--camera.remaining === 0) camera.captureNow()
    }
    Connections {
        target: library
        function onMediaReady(kind, items) {
            if (kind === "image") camera.lastShot = items.length && !items[0].bundled ? items[0].url : ""
        }
    }
    property string status: Theme.tr("Abriendo cámara…")
    property string lastShot: ""
    property bool saving: false
    property bool ready: false
    property bool cover: false
    property string forChat
    property bool videoMode: false
    property bool filming: false
    property int seconds: 0
    Timer { interval: 1000; running: camera.filming; repeat: true; onTriggered: camera.seconds++ }
    onOpened: payload => { forChat = payload.forChat || "" }
    Connections {
        target: Theme.shell
        function onCurrentKeyChanged() { if (Theme.shell.currentKey !== "camera") camera.forChat = "" }
    }
    navigateBack: function() {
        if (forChat) Theme.shell.openApp("whatsapp")
        else Theme.shell.home()
    }

    function start() {
        status = "Abriendo cámara…"
        cameraStream.start(view.videoSink, "camera")
    }
    Component.onCompleted: {
        ready = true
        if (library.allowed("photos")) library.scanMedia("image")
        if (foreground) start()
    }
    onForegroundChanged: {
        if (!ready) return
        if (foreground) start()
        else {
            remaining = 0
            if (filming) saving = true
            filming = false
            cameraStream.release(view.videoSink)
        }
    }
    Component.onDestruction: cameraStream.release(view.videoSink)
    Connections {
        target: cameraStream
        function onInputCount(count) { if (camera.foreground) camera.inputs = count }
        function onState(message) { if (camera.foreground) camera.status = message }
        function onFailed(message) { camera.saving = false; camera.filming = false }
        function onMovieSaved(url) {
            if (!camera.saving && !camera.filming) return
            camera.filming = false
            camera.saving = false
            if (camera.foreground && camera.forChat)
                Theme.shell.openApp("whatsapp", null, {chat:camera.forChat, attachment:url, kind:"video"})
            else if (camera.foreground) Theme.shell.notify("Clip guardado en Vídeos")
        }
        function onCaptured(url) {
            if (!camera.saving) return
            camera.saving = false
            if (library.allowed("photos")) camera.lastShot = url
            if (camera.forChat && camera.foreground)
                Theme.shell.openApp("whatsapp", null, {chat:camera.forChat, attachment:url})
            else Theme.shell.notify("Foto guardada en Galería")
        }
    }

    component Lens: GlassButton {
        width: 44; height: 44; iconSize: 21
        tint: "#aa17171a"; clearGlass: true; highlight: 0.31
    }
    Rectangle { anchors.fill: parent; color: "black" }
    Item {
        id: finder
        anchors { fill: parent; topMargin: 60; bottomMargin: 194 }
        RotatingStage {
            id: stage
            anchors.fill: parent
            property real turn: 0
            transform: Rotation { origin.x: stage.width / 2; origin.y: stage.height / 2; axis { x: 0; y: 1; z: 0 } angle: stage.turn }
            SequentialAnimation {
                id: flip
                NumberAnimation { target: stage; property: "turn"; to: 90; duration: Motion.ms(240); easing.type: Easing.InCubic }
                ScriptAction { script: cameraStream.nextInput() }
                PropertyAction { target: stage; property: "turn"; value: -90 }
                NumberAnimation { target: stage; property: "turn"; to: 0; duration: Motion.ms(420); easing.type: Easing.OutBack }
            }
            Item {
                anchors.centerIn: parent
                width: camera.cover || !view.sourceRect.width ? parent.width : Math.min(parent.width, parent.height * view.sourceRect.width / Math.max(1, view.sourceRect.height))
                height: camera.cover || !view.sourceRect.height ? parent.height : Math.min(parent.height, parent.width * view.sourceRect.height / Math.max(1, view.sourceRect.width))
                clip: true
                VideoOutput {
                    id: view
                    anchors.fill: parent
                    scale: camera.zoom
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: !camera.status
                }
                Repeater {
                    model: camera.grid && !camera.status ? 4 : 0
                    Rectangle {
                        required property int index
                        color: "#70ffffff"
                        width: index < 2 ? 1 : parent.width
                        height: index < 2 ? parent.height : 1
                        x: index < 2 ? (1 + index) * parent.width / 3 : 0
                        y: index < 2 ? 0 : (index - 1) * parent.height / 3
                    }
                }
            }
        }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; enabled: !camera.busy; onDoubleTapped: camera.cover = !camera.cover }
        Column {
            width: parent.width - 44; anchors.centerIn: parent; spacing: 14
            visible: !!camera.status
            Glyph { width: 43; anchors.horizontalCenter: parent.horizontalCenter; symbol: "camera"; ink: Theme.secondary }
            Label {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: Theme.tr(camera.status); font.pixelSize: 17; font.weight: Font.Medium
            }
            Lens {
                visible: camera.status !== "Abriendo cámara…"
                anchors.horizontalCenter: parent.horizontalCenter
                width: 148; symbol: "arrow-clockwise"; label: Theme.tr("Reintentar"); onClicked: camera.start()
            }
        }
        Label {
            anchors.centerIn: parent; font.pixelSize: 78; text: camera.remaining || ""
            style: Text.Outline; styleColor: "#99000000"
        }
        Rectangle {
            anchors.fill: parent; color: "white"; opacity: 0
            NumberAnimation on opacity { id: flash; running: false; from: 0.85; to: 0; duration: 240 }
        }
        // Cortinillas del obturador.
        Item {
            id: blades
            anchors.fill: parent
            property real shut: 0
            Rectangle { width: parent.width; height: parent.height * 0.5 * blades.shut; color: "black" }
            Rectangle { width: parent.width; height: parent.height * 0.5 * blades.shut; anchors.bottom: parent.bottom; color: "black" }
        }
        SequentialAnimation {
            id: blink
            NumberAnimation { target: blades; property: "shut"; to: 1; duration: Motion.ms(110); easing.type: Easing.InQuad }
            NumberAnimation { target: blades; property: "shut"; to: 0; duration: Motion.ms(240); easing.type: Easing.OutCubic }
        }
    }
    // Copia del visor que vuela hasta la miniatura de la galería.
    ShaderEffectSource {
        id: flying
        z: 40; visible: t > 0 && t < 1
        property real t: 0
        sourceItem: finder; live: false
        readonly property real targetX: camera.width * 0.17 - 25
        readonly property real targetY: shutter.y + shutter.height / 2 - 25
        x: finder.x + (targetX - finder.x) * t
        y: finder.y + (targetY - finder.y) * t - Math.sin(Math.PI * t) * 90
        width: finder.width + (50 - finder.width) * t
        height: finder.height + (50 - finder.height) * t
        rotation: Math.sin(Math.PI * t) * -14
        function throwIt() { scheduleUpdate(); toss.restart() }
        NumberAnimation { id: toss; target: flying; property: "t"; from: 0.001; to: 1; duration: Motion.ms(680); easing.type: Easing.InOutCubic; onFinished: thumbPop.restart() }
    }
    Row {
        x: 15; y: 8; spacing: 7
        Lens { symbol: "caret-left"; Accessible.name: Theme.tr("Volver"); onClicked: camera.goBack() }
        Lens {
            width: 84; symbol: "timer"; label: camera.delay ? camera.delay + " s" : "Off"
            ink: camera.delay ? camera.accent : "white"; enabled: !camera.busy
            Accessible.name: Theme.tr("Disparo automático")
            onClicked: camera.delay = camera.delay === 0 ? 3 : camera.delay === 3 ? 10 : 0
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 15; y: 8; spacing: 7
        Lens { symbol: "arrow-clockwise"; Accessible.name: Theme.tr("Girar"); enabled: !camera.busy; onClicked: stage.rotateRight() }
        Lens { symbol: "grid-four"; Accessible.name: Theme.tr("Cuadrícula"); ink: camera.grid ? camera.accent : "white"; onClicked: camera.grid = !camera.grid }
    }
    Label {
        visible: camera.videoMode || camera.delay > 0
        anchors { bottom: zoomRow.top; bottomMargin: 8; horizontalCenter: parent.horizontalCenter }
        color: camera.accent; font.pixelSize: 13
        text: camera.filming ? "●  " + Theme.duration(camera.seconds * 1000) :
            camera.videoMode ? Theme.tr("Vídeo sin sonido") : Theme.tr("Temporizador  ·  ") + camera.delay + " s"
    }
    Row {
        id: zoomRow
        anchors { horizontalCenter: parent.horizontalCenter; bottom: shutter.top; bottomMargin: 12 }
        spacing: 6
        Repeater {
            model: [1, 2, 3, 6]
            Lens {
                required property int modelData
                readonly property bool chosen: modelData === camera.zoom
                enabled: !camera.busy
                label: modelData + (chosen ? "×" : ""); fontSize: 14
                ink: chosen ? camera.accent : "white"
                tint: chosen ? "#da222225" : "transparent"; highlight: chosen ? 0.24 : 0
                onClicked: camera.zoom = modelData
            }
        }
    }
    GlassCard {
        id: shutter
        anchors { horizontalCenter: parent.horizontalCenter; bottom: modes.top; bottomMargin: 14 }
        width: 80; height: 80; radius: 40
        interactive: !camera.status && !camera.saving
        tint: "#271b14"; tintEnd: "#472619"; highlight: 0.7
        Accessible.name: camera.remaining ? Theme.tr("Cancelar") : !camera.videoMode ? Theme.tr("Tomar foto") : camera.filming ? Theme.tr("Detener grabación") : Theme.tr("Grabar vídeo sin sonido")
        Rectangle {
            anchors.centerIn: parent; width: camera.filming || camera.remaining ? 32 : 66; height: width
            radius: width < 40 ? 9 : width / 2
            Behavior on width { NumberAnimation { duration: 180 } }
            gradient: Gradient {
                GradientStop { position: 0; color: camera.videoMode ? "#ff6561" : "#ffb755" }
                GradientStop { position: 1; color: camera.videoMode ? "#e33227" : "#ff803c" }
            }
        }
        onClicked: camera.shoot()
    }
    Lens {
        anchors.verticalCenter: shutter.verticalCenter; x: parent.width * 0.17 - width / 2
        width: 50; height: 50; radius: 15
        symbol: camera.lastShot ? "" : "images-square"; enabled: !camera.busy
        id: thumb
        Accessible.name: Theme.tr("Galería")
        NumberAnimation on scale { id: thumbPop; running: false; from: 1.6; to: 1; duration: Motion.ms(520); easing.type: Easing.OutBack; easing.overshoot: 3 }
        Image {
            anchors.centerIn: parent; width: 40; height: 40
            fillMode: Image.PreserveAspectCrop; clip: true; sourceSize: Qt.size(112,112)
            asynchronous: true; source: camera.lastShot
        }
        onClicked: Theme.shell.openApp("gallery")
    }
    Lens {
        anchors.verticalCenter: shutter.verticalCenter; x: parent.width * 0.83 - width / 2
        width: 50; height: 50; enabled: !camera.busy
        symbol: camera.inputs > 1 ? "camera-rotate" : camera.cover ? "arrows-in-simple" : "arrows-out"
        Accessible.name: camera.inputs > 1 ? Theme.tr("Cambiar cámara") : Theme.tr("Cambiar encuadre")
        onClicked: {
            if (camera.inputs > 1) { if (!Motion.off) flip.restart(); else cameraStream.nextInput() }
            else camera.cover = !camera.cover
        }
    }
    Row {
        id: modes
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
        spacing: 2
        Repeater {
            model: ["VÍDEO", "FOTO", "OC"]
            Lens {
                required property string modelData
                required property int index
                readonly property bool chosen: index === (camera.videoMode ? 0 : 1)
                width: 92; label: modelData; fontSize: 13
                enabled: !camera.busy
                tint: chosen ? "#dc202023" : "transparent"; highlight: chosen ? 0.4 : 0
                ink: chosen ? camera.accent : "white"
                onClicked: if (index === 2) Theme.shell.openApp("scan"); else camera.videoMode = !index
            }
        }
    }
}
