import QtQuick
import "../BeyondUI"
import "../apps/Catalog.js" as Catalog

// Escritorio: íconos y ventanas flotantes. La barra y los menús viven en DesktopShell.
Item {
    id: stage
    required property var shell
    readonly property alias frames: frames
    // Franja que ocupa la barra flotante.
    readonly property real reserved: 80
    readonly property size clientSize: Qt.size(Math.min(960, width - 80), Math.min(620, height - reserved - 90))
    property int stack: 0
    property string selected: ""
    property string snapHint: ""
    property var places: Theme.load("desktopWindows", {})
    // En PC: los programas de Linux (Firefox primero) y Ajustes del sistema.
    readonly property var programs: shell.desktop.programs.slice().sort((a, b) => (/firefox/i.test(b.id) - /firefox/i.test(a.id)) || a.name.localeCompare(b.name))
    readonly property var own: shell.desktopApps.map(key => Catalog.find(key))
    readonly property var icons: programs.concat(own)
    function match(appId) {
        const id = (appId || "").toLowerCase()
        return id ? programs.find(p => p.id.toLowerCase() === id || p.id.toLowerCase().endsWith("." + id)) || null : null
    }
    function savePlace(key, rect) {
        if (key.indexOf("wayland-") === 0) return
        const next = Object.assign({}, places)
        next[key] = rect
        places = next
        Theme.save("desktopWindows", next)
    }
    // La ventana visible de más arriba pasa a ser la activa.
    function focusTop() {
        let best = -1, z = -1
        for (let i = 0; i < frames.count; ++i) {
            const frame = frames.itemAt(i)
            if (frame && !frame.minimized && frame.order > z) { z = frame.order; best = i }
        }
        if (best >= 0) shell.activate(best)
        else { shell.current = -1; shell.scene.forceActiveFocus() }
    }
    function minimizeCurrent() {
        const frame = shell.current >= 0 ? frames.itemAt(shell.current) : null
        if (!frame) return
        frame.minimized = true
        focusTop()
    }
    function minimizeAll() {
        for (let i = 0; i < frames.count; ++i) if (frames.itemAt(i)) frames.itemAt(i).minimized = true
        shell.current = -1
        shell.scene.forceActiveFocus()
    }
    function cycle() {
        if (!frames.count) return
        let best = -1, z = Infinity
        for (let i = 0; i < frames.count; ++i) {
            const frame = frames.itemAt(i)
            if (frame && frame.order < z) { z = frame.order; best = i }
        }
        if (best >= 0) shell.activate(best)
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            stage.selected = ""
            stage.shell.dismissFlyouts()
            stage.shell.scene.forceActiveFocus()
            menu.visible = mouse.button === Qt.RightButton
            if (menu.visible) {
                menu.x = Math.min(mouse.x, stage.width - menu.width - 8)
                menu.y = Math.min(mouse.y, stage.height - stage.reserved - menu.height)
            }
        }
    }

    Flow {
        x: 16; y: 16; spacing: 8
        height: stage.height - stage.reserved - 16; flow: Flow.TopToBottom
        Repeater {
            model: stage.icons
            Item {
                id: shortcut
                required property var modelData
                readonly property string id: modelData.key || modelData.id
                width: 92; height: 96
                Rectangle {
                    anchors.fill: parent; radius: 24
                    color: stage.selected === shortcut.id ? "#38ffffff" : over.hovered ? "#1cffffff" : "transparent"
                }
                ProgramIcon { y: 8; width: 54; anchors.horizontalCenter: parent.horizontalCenter; app: shortcut.modelData; now: stage.shell.clock.now }
                LaunchBar { y: 63; anchors.horizontalCenter: parent.horizontalCenter; shell: stage.shell; key: shortcut.id }
                Label {
                    y: 68; width: parent.width; horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 12; color: "white"; style: Text.Raised; styleColor: "#a0000000"
                    text: Theme.tr(shortcut.modelData.name)
                }
                HoverHandler { id: over }
                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: (event, button) => {
                        stage.selected = shortcut.id
                        if (tapCount !== 2) return
                        if (shortcut.modelData.key) stage.shell.openApp(shortcut.modelData.key)
                        else stage.shell.launchExternal(shortcut.modelData, shortcut.mapToItem(null, 46, 40))
                    }
                }
            }
        }
    }

    Repeater {
        id: frames
        model: stage.shell.desktopMode ? stage.shell.tasks : null
        delegate: Item {
            id: frame
            required property int index
            required property var client
            required property string fileName
            required property string appKey
            required property string title
            required property real fromX
            required property real fromY

            // Interfaz que BeyondWindow espera de cualquier marco de app.
            readonly property alias view: loader.item
            readonly property bool moving: openness.running
            readonly property real progress: openness.value
            property var pending: null
            function land() {}
            function holdDrag() {}
            function focusApp() { if (loader.item) loader.item.forceActiveFocus() }
            function deliver(data) {
                if (loader.item) loader.item.opened(data)
                else pending = data
            }
            function requestClose() { if (client && client.toplevel) client.toplevel.sendClose() }
            function present() { minimized = false; order = ++stage.stack }

            property int order: 0
            property bool minimized: false
            property bool maximized: false
            property string snapped: ""
            property rect free: Qt.rect(0, 0, 440, 700)
            readonly property bool active: stage.shell.current === index
            readonly property var program: client && client.toplevel ? stage.match(client.toplevel.appId) : null
            readonly property string heading: !client ? Theme.tr(title)
                : client.toplevel && client.toplevel.title ? client.toplevel.title : program ? program.name : title
            readonly property real areaHeight: stage.height - stage.reserved
            readonly property rect target: maximized ? Qt.rect(0, 0, stage.width, areaHeight)
                : snapped === "left" ? Qt.rect(8, 8, stage.width / 2 - 12, areaHeight - 8)
                : snapped === "right" ? Qt.rect(stage.width / 2 + 4, 8, stage.width / 2 - 12, areaHeight - 8)
                : free

            // Hasta que se mueva a mano, se recoloca si el escritorio cambia de tamaño
            // (al pasar de móvil a escritorio la ventana real tarda un instante en crecer).
            property bool userPlaced: false
            property int cascade: 0
            function place() {
                if (userPlaced) return
                const stored = stage.places[appKey]
                const saved = stored && stored.width >= 640 ? stored : null
                const w = Math.max(360, Math.min(saved ? saved.width : 960, stage.width - 24))
                const h = Math.max(420, Math.min(saved ? saved.height : 640, areaHeight - 16))
                free = Qt.rect(Math.max(8, Math.min(stage.width - w - 8, saved ? saved.x : (stage.width - w) / 2 + cascade)),
                               Math.max(8, Math.min(areaHeight - h, saved ? saved.y : (areaHeight - h) / 2 + cascade)), w, h)
            }
            function keep() {
                userPlaced = true
                stage.savePlace(appKey, {x: free.x, y: free.y, width: free.width, height: free.height})
            }
            Connections {
                target: stage
                function onWidthChanged() { frame.place() }
                function onHeightChanged() { frame.place() }
            }
            Component.onCompleted: {
                cascade = (stage.stack % 6) * 30
                place()
                order = ++stage.stack
                openness.value = 1
                if (fileName) loader.source = "../apps/" + fileName + ".qml"
                else loader.sourceComponent = stage.shell.surfaceComponent
            }
            function restore(px) {
                if (!maximized && !snapped) return
                const ratio = px / width
                maximized = false
                snapped = ""
                free = Qt.rect(Math.max(0, target.x + px - free.width * ratio), 0, free.width, free.height)
            }

            x: target.x; y: target.y; width: target.width; height: target.height
            z: order
            visible: opacity > 0.01
            enabled: !minimized && !stage.shell.locked && !stage.shell.sleeping
            QtObject {
                id: openness
                property real value: 0
                property bool running: false
                Behavior on value { enabled: !Motion.off; NumberAnimation { duration: Motion.ms(280); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
            }
            property real shown: minimized ? 0 : openness.value
            Behavior on shown { enabled: !Motion.off; NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
            opacity: Math.min(1, shown * 1.3)
            // Al minimizar la ventana cae hacia la barra.
            transform: [
                Scale { origin.x: frame.width / 2; origin.y: frame.height; xScale: 0.86 + 0.14 * frame.shown; yScale: xScale },
                Translate { y: (1 - frame.shown) * (frame.minimized ? Math.max(40, stage.height - frame.y - frame.height) : 24) }
            ]

            BorderImage {
                visible: !frame.maximized && Theme.profile !== "economy"
                anchors.fill: parent; anchors.margins: -20
                border { left: 40; right: 40; top: 40; bottom: 40 }
                source: "image://icon/shadow:96:96:20"
                opacity: frame.active ? 0.75 : 0.4
            }
            Item {
                id: chrome
                anchors.fill: parent
                layer.enabled: !frame.client && !frame.maximized && Theme.profile !== "economy"
                layer.smooth: true
                layer.effect: ShaderEffect {
                    property size size: Qt.size(chrome.width, chrome.height)
                    property real radius: 26
                    fragmentShader: "../roundcard.frag.qsb"
                }
                Rectangle { anchors.fill: parent; color: Theme.background }
                MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }
                Loader {
                    id: loader
                    property var client: frame.client
                    property int position: frame.index
                    y: bar.height; width: parent.width; height: parent.height - bar.height
                    clip: !frame.client
                    asynchronous: !!frame.fileName
                    onLoaded: {
                        if (item.appKey !== undefined) item.appKey = frame.appKey
                        if (frame.fileName) stage.shell.launchDone(frame.appKey)
                        if (frame.active) frame.focusApp()
                        if (frame.pending) { item.opened(frame.pending); frame.pending = null }
                        if (frame.client) resize.restart()
                    }
                    onStatusChanged: if (status === Loader.Error) {
                        stage.shell.notify("No se pudo abrir la aplicación.")
                        Qt.callLater(function() { if (frame.index >= 0) stage.shell.forget(frame.index) })
                    }
                    onWidthChanged: if (frame.client) resize.restart()
                    onHeightChanged: if (frame.client) resize.restart()
                }
                Timer {
                    id: resize; interval: 600
                    onTriggered: if (frame.client && frame.client.toplevel)
                        frame.client.toplevel.sendMaximized(Qt.size(loader.width, loader.height))
                }
                Rectangle {
                    id: bar
                    width: parent.width; height: 40
                    color: Theme.light ? (frame.active ? "#f8f8fb" : "#ececf1") : (frame.active ? "#232327" : "#19191c")
                    MouseArea {
                        id: move
                        anchors.fill: parent
                        property point grab
                        onPressed: mouse => grab = Qt.point(mouse.x, mouse.y)
                        onDoubleClicked: { frame.snapped = ""; frame.maximized = !frame.maximized }
                        onPositionChanged: mouse => {
                            if (!pressed || Math.abs(mouse.x - grab.x) + Math.abs(mouse.y - grab.y) < 3 && !stage.snapHint) return
                            if (frame.maximized || frame.snapped) {
                                frame.restore(mouse.x)
                                grab = Qt.point(mapToItem(frame, mouse.x, mouse.y).x, grab.y)
                                return
                            }
                            const nx = frame.free.x + mouse.x - grab.x
                            const ny = Math.max(0, Math.min(frame.areaHeight - 40, frame.free.y + mouse.y - grab.y))
                            frame.free = Qt.rect(Math.max(60 - frame.width, Math.min(stage.width - 60, nx)), ny, frame.free.width, frame.free.height)
                            const at = mapToItem(stage, mouse.x, mouse.y)
                            stage.snapHint = at.y < 6 ? "max" : at.x < 6 ? "left" : at.x > stage.width - 6 ? "right" : ""
                        }
                        onReleased: {
                            if (stage.snapHint === "max") frame.maximized = true
                            else if (stage.snapHint) frame.snapped = stage.snapHint
                            else if (!frame.maximized && !frame.snapped) frame.keep()
                            stage.snapHint = ""
                        }
                    }
                    Row {
                        x: 14; height: parent.height; spacing: 9
                        ProgramIcon {
                            visible: !!frame.fileName || !!frame.program
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; app: frame.program || Catalog.find(frame.appKey) || Catalog.find("settings")
                        }
                        Label {
                            height: parent.height; width: Math.min(implicitWidth, bar.width - 190)
                            font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text
                            opacity: frame.active ? 1 : 0.6
                            text: frame.heading
                        }
                    }
                    Row {
                        anchors.right: parent.right; height: parent.height
                        Repeater {
                            model: ["minus", "square", "x"]
                            Rectangle {
                                id: button
                                required property string modelData
                                width: 46; height: bar.height
                                color: !spot.containsMouse ? "transparent" : modelData === "x" ? "#e5484d" : Theme.light ? "#14000000" : "#1fffffff"
                                // El icono de maximizar es un contorno: no hay glifo cuadrado.
                                Glyph {
                                    visible: button.modelData !== "square"
                                    anchors.centerIn: parent; width: 15; symbol: visible ? button.modelData : ""
                                    ink: spot.containsMouse && button.modelData === "x" ? "white" : Theme.text
                                }
                                Rectangle {
                                    visible: button.modelData === "square"
                                    anchors.centerIn: parent; width: 11; height: 11; radius: frame.maximized ? 4 : 2
                                    color: "transparent"; border.color: Theme.text; border.width: 1.4
                                }
                                MouseArea {
                                    id: spot
                                    anchors.fill: parent; hoverEnabled: true
                                    onClicked: {
                                        if (button.modelData === "x") stage.shell.closeApp(frame.index)
                                        else if (button.modelData === "square") { frame.snapped = ""; frame.maximized = !frame.maximized }
                                        else { frame.minimized = true; stage.focusTop() }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                anchors.fill: parent; color: "transparent"; radius: frame.maximized || frame.client ? 0 : 26
                border.color: frame.active ? "#4dffffff" : "#22ffffff"; border.width: 1
            }
            // Traer al frente sin quitarle el clic a la app.
            PointHandler {
                acceptedButtons: Qt.AllButtons
                onActiveChanged: if (active) {
                    stage.shell.dismissFlyouts()
                    if (!frame.active) stage.shell.activate(frame.index)
                }
            }
            // Bordes para cambiar el tamaño: [izquierda, derecha, abajo].
            Repeater {
                model: [[0, 1, 0], [1, 0, 0], [0, 0, 1], [0, 1, 1], [1, 0, 1]]
                MouseArea {
                    required property var modelData
                    readonly property bool west: !!modelData[0]
                    readonly property bool east: !!modelData[1]
                    readonly property bool south: !!modelData[2]
                    readonly property bool corner: south && (west || east)
                    property point grab
                    property rect start
                    visible: !frame.maximized && !frame.snapped
                    x: west ? -4 : east && corner ? frame.width - 12 : east ? frame.width - 4 : 12
                    y: corner ? frame.height - 12 : south ? frame.height - 4 : 40
                    width: corner ? 16 : south ? frame.width - 24 : 8
                    height: corner ? 16 : south ? 8 : frame.height - 52
                    z: corner ? 2 : 1
                    hoverEnabled: true; preventStealing: true
                    cursorShape: corner ? (east ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : south ? Qt.SizeVerCursor : Qt.SizeHorCursor
                    onPressed: mouse => {
                        stage.shell.activate(frame.index)
                        grab = mapToItem(stage, mouse.x, mouse.y)
                        start = frame.free
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        const at = mapToItem(stage, mouse.x, mouse.y)
                        const dx = at.x - grab.x, dy = at.y - grab.y
                        const w = Math.max(360, start.width + (east ? dx : west ? -dx : 0))
                        const h = Math.max(420, Math.min(frame.areaHeight - start.y, start.height + (south ? dy : 0)))
                        frame.free = Qt.rect(west ? start.x + start.width - w : start.x, start.y, w, h)
                    }
                    onReleased: frame.keep()
                }
            }
        }
    }

    // Vista previa del acople.
    Rectangle {
        visible: !!stage.snapHint; z: 100000
        x: stage.snapHint === "right" ? stage.width / 2 + 4 : 8; y: 8
        width: stage.snapHint === "max" ? stage.width - 16 : stage.width / 2 - 12
        height: stage.height - stage.reserved - 8
        radius: 26; color: "#26ffffff"; border.color: Theme.accent; border.width: 2
    }

    GlassCard {
        id: menu
        visible: false; z: 100001
        width: 210; height: 92; radius: 24; tint: "#e61c1c20"
        Column {
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: [["Personalizar", "paint-brush"], ["Ajustes", "gear-six"]]
                Rectangle {
                    id: entry
                    required property var modelData
                    width: parent.width; height: 40; radius: 20
                    color: pick.containsMouse ? "#24ffffff" : "transparent"
                    Glyph { x: 12; y: 11; width: 18; symbol: entry.modelData[1]; ink: "white" }
                    Label { x: 42; height: parent.height; color: "white"; font.pixelSize: 13; text: Theme.tr(entry.modelData[0]) }
                    MouseArea {
                        id: pick
                        anchors.fill: parent; hoverEnabled: true
                        onClicked: {
                            menu.visible = false
                            stage.shell.openApp("settings", null, entry.modelData[0] === "Personalizar" ? {style: true} : null)
                        }
                    }
                }
            }
        }
    }
}
