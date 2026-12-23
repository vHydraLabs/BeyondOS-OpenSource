import QtQuick
import QtQuick.Window
import "BeyondUI"
import "apps/Catalog.js" as Catalog
import "desktop"

Window {
    id: win
    // Un solo BeyondOS: con ventana de tamaño teléfono es móvil; con tamaño de PC es escritorio.
    readonly property bool desktopMode: width >= 900 && height >= 500 && width > height
    // --desktop solo cambia el tamaño inicial.
    readonly property bool startWide: typeof formFactor === "string" && formFactor === "desktop"
    onDesktopModeChanged: {
        dismissFlyouts()
        switchRun.stop(); switchX = 0; switchPeek = -1; backPull = 0; dragging = false
        current = -1
        presentation = null
        // En PC no hay apps de móvil: se cierran; quedan Ajustes y los programas de Linux.
        if (desktopMode)
            for (let i = running.count - 1; i >= 0; --i)
                if (!allowed(running.get(i).appKey) && !running.get(i).client) running.remove(i)
    }
    readonly property var desktopApps: ["clock", "weather", "calendar", "notes", "tasks", "settings"]
    function allowed(key) { return !desktopMode || desktopApps.indexOf(key) >= 0 }
    width: startWide ? 1280 : 420; height: startWide ? 800 : 860
    minimumWidth: 320; minimumHeight: 420
    readonly property size clientSize: desktopMode && desktopStage.item ? desktopStage.item.clientSize : Qt.size(width, height - 66)
    readonly property alias scene: scene
    function dismissFlyouts() { panel = ""; wifiOpen = false; openCC(false) }
    visible: true
    color: Theme.background
    title: "BeyondOS"
    property Component surfaceComponent
    property int current: -1
    property point origin: Qt.point(width / 2, height / 2)
    property int serial: 0
    property var surfaceTimes: []
    property real cc: 0
    property bool ccDrag: false
    property real drag: 0
    property bool dragging: false
    property real dragVelocity: 0
    property Item presentation: null
    property bool wifiOpen: false
    // True while the window is being resized, so size-driven positions jump instead of sliding.
    property bool resizing: false
    onWidthChanged: { resizing = true; resizeTimer.restart() }
    onHeightChanged: { resizing = true; resizeTimer.restart(); if (input) revealTimer.restart() }
    Timer { id: resizeTimer; interval: 180; onTriggered: win.resizing = false }
    property string panel: ""
    property string freshApp  // app recién instalada: aterriza en el inicio
    // Gestos de navegación: cambio lateral entre apps y gesto atrás con vista previa.
    property real switchX: 0
    property int switchPeek: -1
    property real backPull: 0
    property point lastTouch: Qt.point(width / 2, height / 2)
    NumberAnimation {
        id: switchRun; target: win; property: "switchX"
        duration: Motion.ms(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized
        property int commit: -1
        onFinished: {
            const next = commit
            commit = -1
            if (next >= 0 && next < running.count) {
                const frame = currentPage.itemAt(next)
                if (frame) frame.land()
                win.current = next
                win.presentation = frame
                if (frame) frame.focusApp()
            }
            win.switchX = 0
            win.switchPeek = -1
        }
    }
    NumberAnimation { id: backRun; target: win; property: "backPull"; to: 0; duration: Motion.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
    function finishSwitch(velocity) {
        if (switchPeek < 0) { switchRun.commit = -1; switchRun.to = 0; switchRun.restart(); return }
        const go = Math.abs(switchX) > width * 0.26 || Math.abs(velocity) > 650 && velocity * switchX > 0
        switchRun.commit = go ? switchPeek : -1
        switchRun.to = go ? (switchX > 0 ? 1 : -1) * (width + 18) : 0
        switchRun.restart()
    }
    function dismissPanel() { panel = ""; scene.forceActiveFocus() }
    function showPanel(name) {
        if (locked || sleeping) return
        messageVisible = false
        note = ""
        openCC(false)
        wifiOpen = false
        scene.forceActiveFocus()
        panel = name
    }
    property int idle: 0
    property string bat: ""
    property string note: ""
    property var alerts: Theme.load("systemAlerts", [])
    property var inbox: Theme.options.alerts ? whatsApp.inbox : []
    onInboxChanged: {
        lastChat = (messageVisible && inbox.find(row => row.chat === lastChat.chat)) || inbox[0] || {}
        if (!inbox.length) messageVisible = false
    }
    function saveAlerts(items) {
        alerts = items.slice(0,32)
        Theme.save("systemAlerts", alerts)
    }
    function postAlert(app, title, text) {
        if (!Theme.options.alerts) return
        const prior = alerts.find(item => item.app === app)
        saveAlerts([{app:app, title:title, text:text, stamp:Date.now(), count:prior ? prior.count + 1 : 1}]
                   .concat(alerts.filter(item => item.app !== app)))
    }
    property var lastChat: ({})
    property bool messageVisible: false
    property var wx: Theme.load("weather", {})
    property var agenda: Theme.load("agenda", [])
    property var memories: Theme.load("memories", []).slice(0, 200)
    property int recording: 0
    property int captureTask: 0
    property bool devicePin: device.protected()
    readonly property var users: typeof accounts !== "undefined" && accounts.available ? accounts : null
    // En PC manda la contraseña de la cuenta de Linux; sin cuentas, el PIN.
    readonly property bool pinEnabled: desktopMode && users ? users.secured : devicePin
    property var rates: Theme.load("rates", {values:{}, updated:0})
    property bool ratesUnavailable: false
    property bool aod: (desktopMode ? Theme.options.aodPc : Theme.options.aod) && idle === 2
    property var badges: ({})
    function badge(key, count) {
        const updated = Object.assign({}, badges)
        updated[key] = count
        badges = updated
    }
    property bool fetching: false
    property string weatherError: ""
    property var sys: Object.assign({wifi: false, bluetooth: false, saver: false, volume: 0.7, light: 1},
                                    Theme.load("levels", {}))
    readonly property bool locked: lockScreen.locked
    readonly property bool sleeping: idle === 2
    readonly property alias player: music
    readonly property alias clock: timekeeper
    readonly property alias desktop: launcher
    readonly property alias tasks: running
    readonly property var currentPage: desktopMode && desktopStage.item ? desktopStage.item.frames : frames
    readonly property string currentKey: current >= 0 && current < running.count ? running.get(current).appKey : ""
    readonly property var input: !desktopMode && activeFocusItem && activeFocusItem.enabled && activeFocusItem.visible && !activeFocusItem.readOnly && typeof activeFocusItem.insert === "function" && typeof activeFocusItem.remove === "function" && !locked && !sleeping && cc < 0.01 ? activeFocusItem : null

    FontLoader { source: "assets/fonts/PlusJakartaSans-Regular.ttf" }
    FontLoader { source: "assets/fonts/PlusJakartaSans-Light.ttf" }
    FontLoader { source: "assets/fonts/PlusJakartaSans-Medium.ttf" }
    FontLoader { source: "assets/fonts/PlusJakartaSans-SemiBold.ttf" }
    Binding { target: Theme; property: "shell"; value: win }
    Binding { target: Theme; property: "texture"; value: wallTexture }
    ListModel { id: running; dynamicRoles: true }
    Timekeeper { id: timekeeper; onAlert: { win.wake(); win.openCC(false); win.postAlert("clock", "Reloj", ringing) } }
    Player { id: music }

    // Revelado circular: foto de lo viejo encima, se aplica el cambio y el hueco crece desde el dedo.
    property var pendingChange: null
    property var snapshotRef: null
    function revealChange(change) {
        if (Motion.off || boot.visible || pendingChange || revealRun.running) { change(); return }
        pendingChange = change
        const center = lastTouch
        const ok = contentItem.grabToImage(function(result) {
            win.snapshotRef = result
            snapshot.source = result.url
            revealLayer.center = center
            revealLayer.progress = 0.0001
            const apply = win.pendingChange
            win.pendingChange = null
            apply()
            revealRun.restart()
        })
        if (!ok) { pendingChange = null; change() }
    }
    // Salida del sistema (apagar, suspender): la pantalla se cierra en un círculo sobre el logo.
    property var departAction: null
    function depart(kind, action) {
        departText.text = Theme.tr(kind === "off" ? "Apagando…" : "Suspendiendo…")
        departAction = action || null
        departure.restart()
    }
    function powerOff() { depart("off", function() { backend.powerOff() }) }

    function notify(text) {
        if (locked || sleeping) return
        messageVisible = false
        note = Theme.tr(text)
        noteTimer.restart()
    }
    function keep(result) {
        const entry = Object.assign({}, result, {saved:Date.now()})
        const list = [entry].concat(memories).slice(0, 200)
        if (Theme.save("memories", list)) {
            memories = list
            if (currentKey !== "mind") badge("mind", (badges.mind || 0) + 1)
            return true
        }
        return false
    }
    function remember() {
        if (captureTask || locked || panel || sleeping || wifiOpen || input || cc || currentKey === "settings") return
        const frame = current >= 0 ? currentPage.itemAt(current) : null
        const video = frame && frame.view && frame.view.mindVideo
        if (video) {
            captureTask = jobs.submit("rememberVideo", {path:video})
            if (captureTask) notify("Transcribiendo vídeo…")
            return
        }
        const key = currentKey
        const title = current >= 0 ? running.get(current).title : Theme.tr("Inicio")
        const content = frame && frame.view ? frame.view : launcher
        captureTask = -1
        if (!content.grabToImage(function(result) {
            captureTask = (!locked && !sleeping && currentKey === key) ? jobs.rememberImage(result.image, title) : 0
            if (captureTask) notify("Leyendo la pantalla…")
        })) captureTask = 0
    }
    Connections {
        target: jobs
        function onCompleted(key, operation, result) {
            if (key === win.captureTask) {
                win.captureTask = 0
                if (win.keep(result) && !win.locked) win.notify("Resumen guardado en Mind Space")
            }
        }
        function onFailed(key, message) {
            if (key === win.captureTask) {
                win.captureTask = 0
                if (!win.locked) win.notify(message)
            }
        }
    }
    readonly property string language: Theme.lang
    onLanguageChanged: weather(wx.query || "")
    function weather(city) {
        weatherError = ""
        fetching = true
        backend.fetchWeather(city, Theme.lang)
    }
    property string hudKind: "volume"
    property real hudValue: 0
    function showHud(kind, value) {
        hudKind = kind
        hudValue = value
        if (cc < 0.02 && !locked && !sleeping) hudTimer.restart()
    }
    Timer { id: hudTimer; interval: 1500 }
    function setLevel(key, value) {
        const state = Object.assign({}, sys)
        state[key] = value
        sys = state
        Theme.save("levels", {light: sys.light, volume: sys.volume})
        if (key === "light") backend.brightness(value)
        else if (sys.hasVolume) backend.volume(value)
    }
    function flip(key) {
        const state = Object.assign({}, sys)
        if (key === "saver" && !state.hasPower) {
            Theme.profile = Theme.profile === "economy" ? "balanced" : "economy"
            Theme.save("graphics", Theme.profile)
            return
        }
        state[key] = !state[key]
        sys = state
        backend.toggle(key, state[key])
    }
    function openCC(on) {
        cc = on ? 1 : 0
        if (on) {
            panel = ""
            scene.forceActiveFocus()
            backend.refreshStatus()
        }
    }
    function wake() {
        if (idle) { idle = 0; backend.brightness(sys.light) }
        dim.restart()
        off.stop()
    }
    function sleepNow() {
        dim.stop(); off.stop()
        idle = 2; lockNow()
        backend.brightness(aod ? 0.01 : 0)
    }
    // Asleep: only a double tap wakes the screen. Dimmed or awake: any touch counts as activity.
    property double lastTap: 0
    function touch() {
        if (idle !== 2 || desktopMode) { wake(); return }
        const now = Date.now()
        if (now - lastTap < 450) { lastTap = 0; wake() } else lastTap = now
    }
    function home() {
        if (desktopMode) {
            const minimize = !panel && !wifiOpen && !cc
            dismissFlyouts()
            if (minimize && desktopStage.item) desktopStage.item.minimizeCurrent()
            return
        }
        if (current < 0 && !panel && !launcher.folder && !launcher.editing && !cc && !wifiOpen) launcher.go(0)
        panel = ""
        if (current >= 0 && !dragging && presentation && presentation.progress >= 0.999)
            alignIcon()
        scene.forceActiveFocus()
        launcher.closeTools()
        wifiOpen = false
        openCC(false)
        current = -1
    }
    function alignIcon() {
        if (current < 0 || !running.get(current).fileName) return
        const rect = launcher.iconRect(currentKey)
        if (rect) {
            running.setProperty(current, "fromX", rect.x + rect.width / 2)
            running.setProperty(current, "fromY", rect.y + rect.height / 2)
            running.setProperty(current, "iconSide", rect.width)
        }
    }
    function suspend() {
        depart("suspend", function() { win.lockNow(); backend.suspend() })
    }
    onLockedChanged: {
        if (locked) {
            panel = ""
            note = ""
            messageVisible = false
            if (music.playing && Theme.options.pauseLocked) music.toggle()
            if (recording) jobs.finish(recording)
        } else {
            backend.refreshStatus()
            backend.refreshBattery()
            if (whatsApp.state.phase === "offline") whatsApp.link("")
        }
    }
    function lockNow() {
        win.openCC(false)
        wifiOpen = false
        scene.forceActiveFocus()
        lockScreen.locked = true
    }
    function activate(index) {
        if (index < 0 || index >= running.count || locked) return
        panel = ""
        scene.forceActiveFocus()
        const from = panel === "" ? Qt.point(width / 2, height / 2) : null
        current = index
        const frame = currentPage.itemAt(index)
        if (frame && desktopMode) frame.present()
        if (frame) {
            presentation = frame
            frame.focusApp()
            if (from) Motion.impulse(Qt.point(frame.fromX, frame.fromY), 1)
        }
    }
    function openApp(key, point, payload, iconSide) {
        const app = Catalog.find(key)
        if (!app || !allowed(key)) return
        if ((key === "files" && !library.allowed("files")) || (key === "gallery" && !library.allowed("photos"))) {
            if (!locked) notify("Activá el acceso en Ajustes → Permisos.")
            return
        }
        if (locked && pinEnabled) return
        launcher.closeTools()
        if (key === "whatsapp") messageVisible = false
        else badge(key, 0)
        lockScreen.locked = false
        openCC(false)
        wifiOpen = false
        const from = point || Qt.point(width / 2, height / 2)
        for (let i = 0; i < running.count; ++i) {
            if (running.get(i).appKey !== key) continue
            if (point) {
                running.setProperty(i, "fromX", point.x)
                running.setProperty(i, "fromY", point.y)
                running.setProperty(i, "iconSide", iconSide || 0)
            }
            activate(i)
            if (payload) currentPage.itemAt(i).deliver(payload)
            return
        }
        if (desktopMode) launchStart(key)
        running.append({appKey: key, title: app.name, fileName: app.file,
                        fromX: from.x, fromY: from.y, iconSide: iconSide || 0, client: null})
        activate(running.count - 1)
        if (payload) currentPage.itemAt(current).deliver(payload)
    }
    // Qué se está abriendo (PC): avanza despacio y se completa cuando la ventana ya está.
    property string launching: ""
    property real launchProgress: 0
    NumberAnimation { id: launchRun; target: win; property: "launchProgress"; from: 0; to: 0.9; duration: 6000; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: launchEnd
        NumberAnimation { target: win; property: "launchProgress"; to: 1; duration: 450; easing.type: Easing.InOutQuad }
        PauseAnimation { duration: 150 }
        ScriptAction { script: win.launching = "" }
    }
    // Si el programa nunca abre ventana, la barra no se queda para siempre.
    Timer { id: launchLimit; interval: 20000; onTriggered: win.launching = "" }
    function launchStart(key) {
        launchEnd.stop(); launching = key; launchRun.restart(); launchLimit.restart()
    }
    function launchDone(key) {
        if (!launching || key !== launching) return
        launchRun.stop(); launchLimit.stop(); launchEnd.restart()
    }
    function launchExternal(app, point) {
        launchStart(app.id)
        origin = point
        backend.launch(app.exec)
    }
    function addSurface(surface) {
        const now = Date.now()
        surfaceTimes = surfaceTimes.filter(t => now - t < 3500).concat([now])
        if (surfaceTimes.length === 4 && !locked && Theme.options.alerts)
            notify("Se abrieron varias ventanas seguidas. Revísalas en Ajustes → Aplicaciones.")
        running.append({appKey: "wayland-" + (++serial), title: "App", fileName: "",
                        fromX: origin.x, fromY: origin.y, iconSide: 0, client: surface})
        if (launching && !Catalog.find(launching)) launchDone(launching)
        activate(running.count - 1)
    }
    function forget(index) {
        if (index < 0 || index >= running.count) return
        if (desktopMode) {
            if (index === current) { current = -1; presentation = null }
            else if (current > index) --current
            running.remove(index)
            desktopStage.item.focusTop()
            return
        }
        if (index === current && panel === "tasks") { current = -1; presentation = null }
        else if (index === current) home()
        else if (current > index) --current
        running.remove(index)
    }
    function closeApp(index) {
        const app = running.get(index)
        if (app.client) {
            const frame = currentPage.itemAt(index)
            if (frame) frame.requestClose()
        }
        else forget(index)
    }

    readonly property string paperUrl: Theme.options.wallpaper
    readonly property string snapshot: "file:///tmp/beyondos-paper.png"
    property bool grabbed: false
    // Colours come from what is really on screen (wallpaper + adaptive tint), not just the image file.
    function sampleAccent() {
        grabbed = wall.grabToImage(r => { r.saveToFile("/tmp/beyondos-paper.png"); device.requestPalette(snapshot) }, Qt.size(48, 96))
        if (!grabbed) device.requestPalette(paperUrl)
    }
    Timer { id: sampler; interval: 700; onTriggered: win.sampleAccent() }
    onPaperUrlChanged: sampler.restart()
    Connections { target: wall; function onTextureInvalidated() { sampler.restart() } }
    Connections {
        target: device
        function onPaletteReady(url, colors) {
            if (colors.length > 3 && url === (win.grabbed ? win.snapshot : win.paperUrl)) Theme.lumaGrid = colors.slice(3)
            if (!Theme.options.autoAccent || !colors.length || url !== (win.grabbed ? win.snapshot : win.paperUrl)) return
            if (Theme.options.accent !== colors[0]) Theme.configure({accent: colors[0]})
        }
    }
    Component.onCompleted: { sampler.restart(); backend.refreshStatus(); badge("whatsapp", whatsApp.unread) }
    Connections {
        target: whatsApp
        function onUnreadChanged() {
            win.badge("whatsapp", whatsApp.unread)
            if (!whatsApp.unread) { win.messageVisible = false; win.lastChat = {} }
        }
        function onNotification(item) {
            if (!Theme.options.alerts) return
            win.lastChat = item
            if (win.locked || win.sleeping || win.panel === "notices") return
            win.note = ""
            win.messageVisible = true
            hideMessage.restart()
        }
    }
    Timer { id: hideMessage; interval: 4500; onTriggered: win.messageVisible = false }
    Connections {
        target: device
        function onPinChanged(value) { win.devicePin = value }
        function onRates(data) {
            win.rates = data
            win.ratesUnavailable = false
            Theme.save("rates", data)
        }
        function onRatesFailed() { win.ratesUnavailable = true }
    }
    Connections {
        target: library
        function onAccessChanged(key, allowed) {
            if (allowed) return
            for (let i = running.count - 1; i >= 0; --i) {
                const app = running.get(i).appKey
                if ((key === "photos" && app === "gallery") || (key === "files" && app === "files"))
                    win.closeApp(i)
            }
        }
        function onCopied(folder) { win.postAlert("files", "Archivos", "Copia guardada") }
        function onPhotoAdded(url) {
            win.postAlert("gallery","Galería","Nueva imagen guardada")
            if (win.currentKey !== "gallery") win.badge("gallery", (win.badges.gallery || 0) + 1)
        }
    }
    Connections {
        target: cameraStream
        function onMovieSaved(url) { win.postAlert("files","Archivos","Vídeo guardado en Vídeos") }
    }
    Timer {
        interval: 300000; running: !win.sleeping && (Theme.options.exchange > 0 || win.currentKey === "calc")
        repeat: true; triggeredOnStart: true
        onTriggered: device.fetchRates()
    }
    Connections {
        target: Qt.application
        // Qt 6.4 must clear focus before destroying a focused child's window.
        function onAboutToQuit() {
            scene.forceActiveFocus()
            win.current = -1
            win.presentation = null
            running.clear()
            scene.focus = false
            win.contentItem.focus = false
        }
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationSuspended) win.lockNow()
            else if (Qt.application.state === Qt.ApplicationActive && !win.sleeping) backend.refreshStatus()
        }
    }
    Connections {
        target: backend
        function onBatteryReady(value) {
            const before = parseInt(win.bat)
            const level = parseInt(value)
            if ((before > 15 && level <= 15) || (before > 5 && level <= 5))
                win.postAlert("settings", "Batería baja", "Queda " + level + " % de batería")
            win.bat = value
        }
        function onStatusChanged(status) {
            if (win.idle && status.hasLight) status.light = win.sys.light
            if (status.hasVolume && win.sys.hasVolume && Math.abs(status.volume - win.sys.volume) > 0.009)
                win.showHud("volume", status.volume)
            win.sys = Object.assign({}, win.sys, status)
        }
        function onMessage(text) { win.notify(text) }
        function onWeather(data) {
            win.wx = data
            win.fetching = false
            Theme.save("weather", data)
        }
        function onWeatherFailed(text) { win.weatherError = text; win.fetching = false }
    }
    Timer { id: noteTimer; interval: 3800; onTriggered: win.note = "" }
    Timer { interval: 1800000; running: !win.sleeping; repeat: true; triggeredOnStart: true; onTriggered: win.weather(win.wx.query || "") }
    Timer { interval: 30000; running: !win.sleeping; repeat: true; triggeredOnStart: true; onTriggered: { backend.refreshBattery(); backend.refreshStatus() } }
    Timer {
        id: dim; interval: win.desktopMode ? 300000 : 45000; running: true
        onTriggered: {
            const frame = win.current >= 0 ? currentPage.itemAt(win.current) : null
            if ((!win.locked && (win.currentKey === "camera" || (frame && frame.view && frame.view.keepAwake)))
                    || timekeeper.ringing) { restart(); return }
            win.idle = 1; backend.brightness(0.1); off.start()
        }
    }
    Timer {
        id: off; interval: 15000
        onTriggered: {
            win.idle = 2; win.lockNow()
            backend.brightness(win.aod ? 0.01 : 0)
        }
    }
    Behavior on cc { enabled: !win.ccDrag; SpringAnimation { spring: 3.5; damping: 0.34; epsilon: 0.001 } }

    Item {
        id: scene
        anchors.fill: parent
        focus: true
        visible: !win.locked || (!win.pinEnabled && lockScreen.y < 0)

        MountainPaper {
            id: wall
            anchors.fill: parent
            shell: win
            filter: Theme.options.lockClock.filter || 0
            blurAmount: Theme.options.lockClock.blur === undefined ? 0.6 : Theme.options.lockClock.blur
            zoom: 1 + 0.035 * win.cc + 0.045 * launcher.progress + 0.018 * Math.abs(launcher.position - launcher.page)
        }
        GlassTexture { id: wallTexture; scene: wall; zoom: wall.zoom; wallpaper: true }

        HomeScreen {
            id: launcher
            anchors.fill: parent
            shell: win
            // Hidden while locked (only wallpaper + blur show under the sliding lock sheet); appears on unlock with its arrival animation.
            visible: !win.locked && !win.desktopMode
            clockReveal: lockScreen.locked ? 0 : lockScreen.flyActive ? lockScreen.handoff : 1
        }
        // Mientras se arrastra atrás o de lado, el inicio asoma detrás de la app.
        // iOS 26: while an app opens or closes, the home screen turns into a soft, darker blur behind it.
        GlassTexture { id: homeBlur; scene: launcher; reduction: 5 }
        Item {
            id: homeVeil
            property bool stale: true
            anchors.fill: parent
            visible: launcher.progress > 0.002
            scale: 1 - 0.08 * launcher.progress
            Connections {
                target: launcher
                function onProgressChanged() {
                    if (launcher.progress <= 0.0005) homeVeil.stale = true
                    else if (homeVeil.stale) { homeVeil.stale = false; homeBlur.refresh() }
                }
            }
            ShaderEffect {
                anchors.fill: parent
                property var source: homeBlur
                opacity: Math.min(1, launcher.progress * 2.4)
            }
            Rectangle { anchors.fill: parent; color: "black"; opacity: 0.3 * Math.min(1, launcher.progress * 1.6) }
        }

        Repeater {
            id: frames
            model: win.desktopMode ? null : running
            delegate: Item {
                id: frame
                required property int index
                required property var client
                required property string fileName
                required property string appKey
                required property real fromX
                required property real fromY
                required property real iconSide
                property bool shown: win.current === index
                readonly property bool peek: win.switchPeek === index
                readonly property bool moving: spring.moving
                readonly property real progress: peek ? 1 : spring.travel
                function land() { spring.jump(1) }
                property bool wasOpen: false
                onProgressChanged: {
                    if (shown && progress > 0.9) wasOpen = true
                    // Cayó en su ícono: empuja a los vecinos.
                    else if (!shown && wasOpen && progress < 0.12) {
                        wasOpen = false
                        Motion.impulse(Qt.point(fromX, fromY), 0.75)
                    }
                }
                readonly property real back: shown ? win.backPull : 0
                readonly property real slideX: shown ? win.switchX
                    : peek ? win.switchX - (win.switchX > 0 ? 1 : -1) * (scene.width + 18) : 0
                readonly property real away: Math.min(1, Math.abs(win.switchX) / 90) * (shown || peek ? 1 : 0)
                readonly property real phase: Math.min(1, Math.max(0, progress))
                readonly property real side: iconSide || Math.min(width, height) * 0.15
                readonly property real cover: Math.max(0, Math.min(1, (phase - 0.07) / 0.29))
                readonly property bool morph: !!fileName && iconSide > 0
                LaunchSpring { id: spring; bounce: Theme.options.bounce; calm: Theme.options.reduceMotion }
                function holdDrag() { spring.follow(win.drag, 0) }
                onShownChanged: if (!shown || spring.travel < 0.999) spring.settle(shown ? 1 : 0)
                Connections {
                    target: win
                    enabled: frame.shown
                    function onDraggingChanged() {
                        if (win.dragging) spring.grab()
                        else spring.settle(1)
                    }
                    function onDragChanged() {
                        if (win.dragging) spring.follow(win.drag, win.dragVelocity)
                    }
                }
                property var pending: null
                readonly property alias view: loader.item
                function requestClose() {
                    if (!client || !client.toplevel) return
                    closeTimeout.restart()
                    client.toplevel.sendClose()
                }
                Timer {
                    id: closeTimeout; interval: 4500
                    onTriggered: if (frame.client) {
                        win.postAlert("settings", "Aplicaciones", "Una ventana sigue abierta tras pedirle el cierre.")
                        win.notify("La ventana sigue abierta. Podés volver a intentar el cierre.")
                    }
                }
                function focusApp() {
                    if (loader.item && shown) loader.item.forceActiveFocus()
                }
                function deliver(data) {
                    if (loader.item) loader.item.opened(data)
                    else pending = data
                }
                width: scene.width; height: scene.height
                readonly property bool genie: !!client && !Motion.reduced && !Motion.lowQuality
                readonly property real towardIcon: genie ? 0 : Math.max(0, 1 - phase - 0.60 * spring.lift)
                x: towardIcon * (fromX - width / 2) + slideX + back * width * 0.16
                y: towardIcon * (fromY - height / 2) - height * (0.11 * phase * towardIcon + 0.15 * spring.lift)
                transform: [
                    Scale {
                        origin.x: frame.width / 2; origin.y: frame.height / 2
                        xScale: 1 - 0.1 * frame.away - 0.14 * frame.back
                        yScale: xScale
                    },
                    Scale {
                        id: windowScale
                        origin.x: frame.width / 2; origin.y: frame.height / 2
                        xScale: frame.genie ? 1 : Math.max(0.01, frame.progress + (1 - frame.phase) * frame.side / Math.max(1, frame.width)
                                         + 0.17 * frame.phase * (1 - frame.phase))
                        yScale: frame.genie ? 1 : Math.max(0.01, frame.progress + (1 - frame.phase) * frame.side / Math.max(1, frame.height))
                    },
                    // iOS 26 "liquid" card: anchored at the icon's side, the far edge swings in perspective mid-flight.
                    Rotation {
                        origin.x: frame.width * (fromX < frame.width / 2 ? 0 : 1); origin.y: frame.height / 2
                        axis { x: 0; y: 1; z: 0 }
                        angle: Motion.reduced || !frame.morph ? 0 : (fromX < frame.width / 2 ? -1 : 1) * 42 * Motion.amount * frame.phase * (1 - frame.phase)
                    }
                ]
                opacity: morph || client ? 1 : Math.min(1, phase * 4)
                // Esquinas redondeadas y malla líquida: la tarjeta se curva con la velocidad.
                // Los programas de Linux usan la misma malla con más gelatina y efecto genio.
                property real jelly: Math.max(-1, Math.min(1, spring.speed / 4))
                readonly property real wobbly: client || Motion.style === "desktop" ? 2.6 : 1
                readonly property bool bending: !Motion.reduced && !Motion.lowQuality && (spring.moving || win.dragging || win.switchX !== 0)
                readonly property bool rounding: Motion.quality !== "low"
                    && (spring.moving || phase < 0.999 || away > 0.001 || back > 0.001) || !!client && spring.moving
                readonly property real cornerOnScreen: {
                    const t = Math.min(1, phase / 0.3)
                    const open = (side * 0.29) * (1 - t) + 54 * t
                    const k = Math.max(0, (phase - 0.9) / 0.1)
                    return Math.max(open * (1 - k * k * (3 - 2 * k)), 48 * Math.max(away, Math.min(1, back * 3)))
                }
                layer.enabled: rounding || bending
                layer.smooth: true
                layer.effect: ShaderEffect {
                    mesh: GridMesh { resolution: Motion.lowQuality ? Qt.size(8, 12) : Qt.size(18, 30) }
                    property size size: Qt.size(frame.width, frame.height)
                    property real radius: Math.min(Math.min(frame.width, frame.height) / 2,
                        frame.cornerOnScreen / Math.max(0.02, Math.min(windowScale.xScale, windowScale.yScale)))
                    property point lag: frame.bending ? Qt.point(
                        (win.switchX !== 0 ? Math.max(-1, Math.min(1, win.switchX / frame.width)) * 26 : 0) * frame.wobbly,
                        frame.jelly * -34 * frame.wobbly * Motion.amount) : Qt.point(0, 0)
                    property real genie: frame.client && !Motion.reduced ? 1 - frame.phase : 0
                    property point target: Qt.point(frame.fromX, frame.fromY)
                    property real ripple: frame.client && frame.bending ? Math.abs(frame.jelly) * 7 : 0
                    property real phase: frame.progress * 9
                    vertexShader: "warp.vert.qsb"
                    fragmentShader: "warp.frag.qsb"
                }
                visible: shown || peek || progress > 0.001 || spring.moving
                enabled: shown && !win.panel && !win.locked && !win.sleeping && !win.wifiOpen && win.cc < 0.05
                z: shown ? 2 : 1
                Rectangle {
                    anchors.fill: parent
                    opacity: frame.morph ? frame.cover : 1
                    color: Theme.background
                }
                Loader {
                    id: launchIcon
                    anchors.centerIn: parent
                    z: 1
                    active: frame.visible && !!frame.fileName && (loader.status === Loader.Loading ||
                        (frame.morph && frame.cover < 1))
                    readonly property real compression: 1 + 3 * Math.min(0, frame.progress)
                    transform: Scale {
                        origin.x: frame.side / 2; origin.y: frame.side / 2
                        xScale: (1 + 0.45 * frame.phase) / windowScale.xScale
                        yScale: (1 + 0.45 * frame.phase) * launchIcon.compression / windowScale.yScale
                    }
                    opacity: loader.status === Loader.Loading ? 1 : 1 - frame.cover
                    sourceComponent: SquircleIcon {
                        app: Catalog.find(frame.appKey); shadow: false; source: Theme.texture
                        width: frame.side
                    }
                }
                Loader {
                    id: loader
                    opacity: frame.morph ? frame.cover : 1
                    property var client: frame.client
                    property int position: frame.index
                    y: 36 - (frame.shown ? win.lift : 0); width: parent.width
                    height: parent.height - 66 - (frame.shown && !win.wifiOpen && !win.panel ? keys.inset : 0)
                    // A page may bleed its backdrop under the status bar (e.g. Clima), which clipping would cut off
                    clip: !(item && item.backdropBleed > 0)
                    asynchronous: !!frame.fileName
                    Component.onCompleted: {
                        if (frame.fileName) source = "apps/" + frame.fileName + ".qml"
                        else sourceComponent = win.surfaceComponent
                    }
                    onLoaded: {
                        // Pages shared by several apps (WebApp) learn which one they were opened as.
                        if (item.appKey !== undefined) item.appKey = frame.appKey
                        frame.focusApp()
                        if (frame.pending) {
                            item.opened(frame.pending)
                            frame.pending = null
                        }
                    }
                    onStatusChanged: if (status === Loader.Error) {
                        win.notify("No se pudo abrir la aplicación.")
                        Qt.callLater(function() { if (frame.index >= 0) win.forget(frame.index) })
                    }
                }
            }
        }
        Loader {
            id: desktopStage
            anchors.fill: parent
            active: win.desktopMode
            visible: !win.locked
            sourceComponent: DesktopStage { shell: win }
        }
    }
    Loader {
        anchors.fill: parent
        active: win.desktopMode && !!desktopStage.item
        visible: !win.locked
        sourceComponent: DesktopShell { shell: win; stage: desktopStage.item }
    }

    Item {
        id: statusBar
        visible: !win.desktopMode
        enabled: !win.panel && !win.locked
        width: parent.width; height: 36
        Label {
            x: 22; height: parent.height; font.pixelSize: 14; font.weight: Font.DemiBold
            visible: win.current >= 0
            text: Qt.formatTime(timekeeper.now, "HH:mm")
        }
        Row {
            x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 5
            visible: win.current < 0 && !win.locked && !win.panel && !music.hasSession &&
                     win.alerts.length + win.inbox.length > 0
            Glyph { width: 16; symbol: "bell" }
            Label { font.pixelSize: 12; font.weight: Font.DemiBold; text: win.alerts.length + win.inbox.length }
        }
        Row {
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 7
            Glyph {
                visible: win.sys.wifi; width: 18; symbol: "wifi-high"
                onVisibleChanged: if (visible && !Motion.off) wifiPop.restart()
                NumberAnimation on scale { id: wifiPop; running: false; from: 2.4; to: 1; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 3 }
            }
            Glyph {
                visible: !!win.sys.bluetooth; width: 16; symbol: "bluetooth"
                onVisibleChanged: if (visible && !Motion.off) btPop.restart()
                NumberAnimation on scale { id: btPop; running: false; from: 2.4; to: 1; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 3 }
            }
            Rectangle {
                visible: !!win.bat
                width: 30; height: 15; radius: 5; color: "#57ffffff"
                Rectangle {
                    width: Math.max(3,parent.width * (parseInt(win.bat) || 0) / 100); height: parent.height; radius: 5
                    color: win.sys.charging ? "#6dee8a" : "white"
                    Behavior on width { SpringAnimation { spring: 3; damping: 0.3 } }
                    // Cargando: un destello recorre la batería.
                    Rectangle {
                        visible: !!win.sys.charging && !Motion.reduced
                        width: 8; height: parent.height; radius: 4; color: "#d0ffffff"
                        NumberAnimation on x { running: !!win.sys.charging && !Motion.reduced && !win.sleeping; loops: Animation.Infinite; from: -8; to: 30; duration: 1300 }
                    }
                }
                Rectangle { x: parent.width + 1; y: 5; width: 2; height: 5; radius: 1; color: "#99ffffff" }
                Label {
                    anchors.centerIn: parent; font.pixelSize: 10; font.weight: Font.DemiBold
                    text: win.bat.split(" ")[0]; color: "#161619"
                }
            }
        }
        DragHandler {
            target: null
            onActiveChanged: {
                win.ccDrag = active
                if (active) backend.refreshStatus()
                else win.openCC(win.cc > 0.25)
            }
            onTranslationChanged: if (active) win.cc = Math.max(0, Math.min(1, translation.y / 300))
        }
        TapHandler {
            onTapped: event => {
                if (event.position.x < 75 && win.current < 0 && !music.hasSession && win.alerts.length + win.inbox.length)
                    win.showPanel("notices")
                else win.openCC(true)
            }
        }
    }

    property real dockRight: 0
    GlassTexture { id: networkBlur; scene: scene; reduction: 2.5 }
    onWifiOpenChanged: if (wifiOpen && desktopMode) networkBlur.refresh()
    NetworkPanel {
        id: networks
        shell: win
        width: win.desktopMode ? 372 : parent.width
        height: win.desktopMode ? Math.min(540, parent.height - 108) : parent.height - 66 - (win.wifiOpen ? keys.inset : 0)
        glass: win.desktopMode ? networkBlur : null
        glassArea: Qt.vector4d(x / win.width, y / win.height, width / win.width, height / win.height)
        // Animate the open/closed state, not the position: resizing the window must never slide the panel.
        property real openness: win.wifiOpen ? 1 : 0
        Behavior on openness { NumberAnimation { duration: Motion.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
        y: win.desktopMode ? parent.height - 84 - height + 40 * (1 - openness) : 36
        x: win.desktopMode ? Math.max(12, (win.dockRight || parent.width - 12) - width) : parent.width * (1 - openness)
        opacity: win.desktopMode ? openness : 1
        visible: openness > 0.001
        scale: 0.9 + 0.1 * openness
        transformOrigin: Item.Right
    }
    ControlCenter { anchors.fill: parent; scene: scene; shell: win; visible: !win.desktopMode && win.cc > 0.01 }
    PanelHost {
        anchors.fill: parent; anchors.topMargin: 36; anchors.bottomMargin: 30
        open: !win.desktopMode && win.panel === "tasks"; motion: "none"
        sourceComponent: TaskSwitcher { shell: win }
    }
    PanelHost {
        anchors.fill: parent; anchors.topMargin: 36; anchors.bottomMargin: 30 + keys.inset
        open: !win.desktopMode && win.panel === "notices"; motion: "drop"
        sourceComponent: NoticeCenter { shell: win }
    }
    PanelHost {
        id: finderHost
        anchors.fill: parent
        property bool drawer: false
        open: !win.desktopMode && (win.panel === "search" || win.panel === "drawer")
        onOpenChanged: if (open) drawer = win.panel === "drawer"
        motion: drawer ? "sheet" : "drop"
        sourceComponent: HomeSearch { drawer: finderHost.drawer; shell: win; desktop: launcher; desktopScene: scene; inset: keys.inset }
    }
    // Gesto atrás desde el borde izquierdo: se ve el destino antes de soltar y se puede cancelar.
    Item {
        id: backEdge
        y: 36; width: 18; height: parent.height - 66
        enabled: !win.desktopMode && win.current >= 0 && !win.locked && !win.panel && !win.cc && !win.wifiOpen && !win.sleeping
        property var sheetTarget: null
        DragHandler {
            id: backDrag
            target: null; yAxis.enabled: false
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            property real speed: 0
            property real amount: 0
            onActiveChanged: {
                const frame = win.current >= 0 ? currentPage.itemAt(win.current) : null
                const view = frame ? frame.view : null
                if (active) {
                    backRun.stop(); speed = 0; amount = 0
                    backEdge.sheetTarget = view && view.topSheet ? view.topSheet() : null
                    return
                }
                const go = amount > 0.32 || amount > 0.06 && speed > 600
                const sheet = backEdge.sheetTarget
                backEdge.sheetTarget = null
                if (go) {
                    if (view && view.goBack) view.goBack()
                    else win.home()
                }
                if (sheet) { if (!go) sheet.pull = 0 }
                backRun.restart()
            }
            onTranslationChanged: if (active) {
                speed = centroid.velocity.x
                amount = Math.max(0, Math.min(1, translation.x / (win.width * 0.7)))
                if (backEdge.sheetTarget) backEdge.sheetTarget.pull = amount
                else win.backPull = amount
                backBlob.at = centroid.position.y
            }
        }
    }
    // La gota que se estira desde el borde mientras se arrastra atrás.
    Rectangle {
        id: backBlob
        property real at: 0
        readonly property real amount: backDrag.active ? backDrag.amount : 0
        visible: opacity > 0.01
        opacity: Math.min(1, amount * 5)
        x: -width * 0.55 + amount * 34; y: backEdge.y + at - height / 2
        width: 46 + 26 * amount; height: 70 - 22 * amount; radius: width / 2
        color: amount > 0.32 ? Theme.accent : "#d0202026"
        Glyph { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 6; width: 20; symbol: "caret-left"; ink: backBlob.amount > 0.32 ? "#111721" : "white" }
    }
    // Único teclado del sistema. «inset» es lo que las pantallas dejan libre para él.
    Loader {
        id: keys
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 30 }
        readonly property real full: Math.round(Math.min(win.width * 0.70, Math.max(170, win.height * 0.47)))
        readonly property real inset: win.input ? full : 0
        height: full
        property real raise: win.input ? 1 : 0
        Behavior on raise {
            enabled: !Motion.off
            NumberAnimation { duration: Motion.ms(win.input ? 340 : 240); easing.type: Easing.BezierSpline; easing.bezierCurve: win.input ? Motion.decelerate : Motion.emphasized }
        }
        visible: raise > 0.001
        transform: Translate { y: (1 - keys.raise) * (keys.full + 30) }
        active: visible || loaded
        property bool loaded: false
        onLoaded: loaded = true
        sourceComponent: TouchKeyboard {
            target: win.input
            bottomInset: 30
            onDone: {
                const field = win.input
                scene.forceActiveFocus()
                if (field && typeof field.accepted === "function") field.accepted()
            }
            onSubmit: if (win.input && typeof win.input.accepted === "function") win.input.accepted()
        }
    }
    // El teclado nunca tapa el campo: primero se desplaza la lista que lo contiene y,
    // si no alcanza, sube la app lo que falte.
    property real lift: 0
    function reveal() {
        const field = input
        if (!field) { lift = 0; return }
        const caret = field.cursorRectangle
        for (let view = field.parent; view; view = view.parent) {
            if (view.contentY === undefined || view.contentHeight === undefined || !view.contentItem) continue
            const top = field.mapToItem(view, 0, caret.y).y
            const over = top + caret.height + 16 - view.height
            if (over > 0) view.contentY = Math.max(view.contentY, Math.min(view.contentY + over, view.contentHeight - view.height))
        }
        const bottom = field.mapToItem(null, 0, caret.y + caret.height).y + lift
        lift = Math.max(0, Math.min(keys.inset, bottom + 14 - (height - 30 - keys.inset)))
    }
    onInputChanged: { if (!input) lift = 0; else revealTimer.restart() }
    Timer { id: revealTimer; interval: 60; onTriggered: win.reveal() }
    Connections {
        target: win.input
        ignoreUnknownSignals: true
        function onCursorRectangleChanged() { revealTimer.restart() }
    }

    Item {
        anchors.bottom: parent.bottom; width: parent.width; height: 30
        visible: !win.desktopMode
        Rectangle { anchors.centerIn: parent; width: 134; height: 5; radius: 3; color: win.input && Theme.light ? "#111111" : "white" }
        DragHandler {
            target: null
            property real last: 0
            property double lastSample: 0
            property string mode: ""
            property real speedX: 0
            onTranslationChanged: if (active) {
                if (!mode && Math.max(Math.abs(translation.x), Math.abs(translation.y)) > 8) {
                    mode = Math.abs(translation.x) > Math.abs(translation.y) * 1.3 && win.current >= 0 && !win.panel ? "switch" : "home"
                    if (mode === "home") {
                        if (win.presentation && win.presentation.progress >= 0.999) win.alignIcon()
                        win.dragVelocity = 0
                        win.dragging = true
                    } else { switchRun.stop(); switchRun.commit = -1 }
                }
                if (mode === "switch") {
                    speedX = centroid.velocity.x
                    const next = win.current + (translation.x > 0 ? -1 : 1)
                    const there = next >= 0 && next < running.count
                    win.switchPeek = there ? next : -1
                    win.switchX = there ? translation.x : translation.x * 0.22
                    return
                }
                if (mode !== "home") return
                last = -translation.y
                lastSample = Date.now()
                win.dragVelocity = Math.max(-4, Math.min(4, -centroid.velocity.y / 400))
                win.drag = Math.max(0, Math.min(1, last / 400))
            }
            onActiveChanged: {
                if (active) {
                    mode = ""
                    last = 0
                    speedX = 0
                    return
                }
                if (mode === "switch") { win.finishSwitch(speedX); mode = ""; return }
                if (mode !== "home") return
                mode = ""
                if (Date.now() - lastSample > 90) {
                    win.dragVelocity = 0
                    if (win.presentation && win.current >= 0) win.presentation.holdDrag()
                }
                if (last > 90 || (last > 35 && win.dragVelocity > 1.8)) win.home()
                win.dragging = false
                win.drag = 0
                win.dragVelocity = 0
            }
        }
        TapHandler {
            property bool held: false
            onPressedChanged: if (pressed) held = false
            onTapped: if (!held) { if (win.panel) win.dismissPanel(); else win.home() }
            onLongPressed: { held = true; win.showPanel("tasks") }
        }
    }

    NowPlaying {
        player: music
        anchors { top: parent.top; topMargin: 5; horizontalCenter: parent.horizontalCenter }
        visible: !win.desktopMode && !win.panel && music.hasSession && !win.locked && win.cc < 0.1 && win.current < 0 && !win.wifiOpen && !win.note && !win.messageVisible
        compact: true
        canDismiss: true
        width: parent.width - 96
        onJump: win.openApp("music")
    }
    Island {
        id: banner
        width: parent.width
        open: win.messageVisible && !win.panel && !win.locked && Theme.options.alerts
        cardWidth: parent.width - 36; cardHeight: 76
        onDismissed: win.messageVisible = false
        onExpanded: win.openApp("whatsapp", null, {chat: win.lastChat.chat})
        MessageIsland {
            anchors.fill: parent
            message: win.lastChat
            tint: "transparent"; highlight: 0.2; shadow: false
            onClicked: win.openApp("whatsapp", null, {chat:pressedChat})
        }
    }
    LockScreen {
        id: lockScreen
        booting: boot.visible
        shell: win
        homeClock: launcher.clockCenter
        homeFontPx: launcher.clockFontPx
        homeSize: launcher.clockSize
        onShortcut: (key, point) => win.openApp(key, point, key === "whatsapp" ? {chat:win.lastChat.chat} : null)
    }
    GlassCard {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: whatsApp.incomingCall && Theme.options.alerts && !win.sleeping
        y: 9; width: Math.min(390, parent.width - 26); height: 74
        tint: "#d5000000"; radius: 28
        Glyph { x: 16; y: 22; width: 30; symbol: "phone"; ink: "#8eebb5" }
        Column {
            x: 58; y: 15; width: parent.width - 114; spacing: 3
            Label { width: parent.width; text: Theme.tr("Llamada de WhatsApp"); font.weight: Font.Bold }
            Label {
                width: parent.width; font.pixelSize: 12; color: Theme.secondary
                text: Theme.tr("Responde en tu teléfono")
            }
        }
        GlassButton {
            x: parent.width - 54; y: 15; width: 44; height: 44
            symbol: "x"; Accessible.name: Theme.tr("Ocultar aviso")
            onClicked: whatsApp.dismissCall()
        }
    }
    DragHandler {
        minimumPointCount: 3; maximumPointCount: 3
        enabled: !win.desktopMode && !win.locked && !win.cc && !win.wifiOpen && !win.panel
        target: null
        property bool captured: false
        onActiveChanged: if (active) captured = false
        onTranslationChanged: if (active && !captured && translation.y < -90 && Math.abs(translation.x) < 80) {
            captured = true
            Qt.callLater(win.remember)
        }
    }
    Rectangle {
        anchors.right: parent.right; anchors.rightMargin: 6; y: 12
        width: 11; height: 11; radius: 6; color: "#ff614c"; visible: win.recording > 0
        TapHandler { margin: 8; onTapped: jobs.finish(win.recording) }
    }

    // Indicador líquido de volumen / brillo.
    Rectangle {
        id: hud
        property real shown: hudTimer.running ? 1 : 0
        Behavior on shown { enabled: !Motion.off; SpringAnimation { spring: 4; damping: 0.28; epsilon: 0.002 } }
        visible: shown > 0.01
        x: parent.width - 16 - width + (1 - shown) * 90; y: parent.height * 0.24
        width: 46; height: 190; radius: 23; color: "#d8141418"; clip: true
        Rectangle {
            width: parent.width; radius: 23; color: Theme.accent
            height: Math.max(width, parent.height * win.hudValue)
            anchors.bottom: parent.bottom
            Behavior on height { SpringAnimation { spring: 3.4; damping: 0.2; epsilon: 0.3 } }
        }
        Glyph { width: 22; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; symbol: win.hudKind === "light" ? "sun" : "speaker-high"; ink: "#111721" }
    }
    Rectangle {
        anchors.fill: parent; color: "black"; visible: opacity > 0
        opacity: Math.max([0, 0.6, win.aod ? 0 : 1][win.idle], win.sys.hasLight ? 0 : (1 - win.sys.light) * 0.72)
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    // Con ratón y teclado, moverlos o escribir cuenta como actividad.
    HoverHandler { enabled: win.desktopMode && win.idle < 2; onPointChanged: win.wake() }
    Connections {
        target: win.desktopMode ? win.activeFocusItem : null
        ignoreUnknownSignals: true
        function onTextChanged() { win.wake() }
    }
    PointHandler {
        onActiveChanged: {
            if (!active) return
            win.lastTouch = point.position
            if (win.idle === 0) win.wake()
        }
    }
    MouseArea { anchors.fill: parent; enabled: win.idle > 0; onPressed: win.touch() }

    Island {
        id: noteIsland
        width: parent.width
        property string text: ""
        readonly property string latest: win.note
        onLatestChanged: if (latest) text = latest
        open: !!win.note
        cardWidth: parent.width - 40
        cardHeight: msg.implicitHeight + 28
        onDismissed: win.note = ""
        Label {
            id: msg
            anchors.centerIn: parent; width: parent.width - 32
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap; text: noteIsland.text; color: "white"
            TapHandler { onTapped: win.note = "" }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "#ab000000"; visible: !!timekeeper.ringing
        MouseArea { anchors.fill: parent }
        GlassCard {
            id: alarmCard
            anchors.centerIn: parent; width: parent.width - 44; height: 196
            tint: "#ae000000"
            Appear { id: alarmIn; armed: !!timekeeper.ringing; distance: 260; duration: 560 }
            opacity: alarmIn.opacity
            anchors.verticalCenterOffset: alarmIn.offset
            Glyph { y: 22; anchors.horizontalCenter: parent.horizontalCenter; symbol: "bell-ringing"; width: 38; ink: Theme.accent }
            Label { y: 70; anchors.horizontalCenter: parent.horizontalCenter; text: timekeeper.ringing; font.pixelSize: 22 }
            Row {
                y: 124; anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                GlassButton { label: Theme.tr("Posponer 5 min"); onClicked: timekeeper.silence(true) }
                GlassButton { label: Theme.tr("Detener"); selected: true; onClicked: timekeeper.silence(false) }
            }
        }
    }
    // Calidad automática: mide cuadros solo mientras algo se mueve y baja un escalón si no llegan.
    FrameAnimation {
        id: meter
        readonly property bool busy: win.dragging || win.switchX !== 0 || win.cc > 0 && win.cc < 1 || revealRun.running
            || !!win.presentation && win.presentation.moving
        running: !win.sleeping && (Theme.options.motionFps || busy && Motion.qualitySetting === "auto")
        property int slow: 0
        property int seen: 0
        onTriggered: {
            if (!busy || currentFrame < 4) return
            seen++
            if (frameTime > 0.028) slow++
            if (seen < 90) return
            if (slow > 30) Motion.measured = Motion.measured === "high" ? "medium" : "low"
            seen = 0; slow = 0
        }
    }
    Rectangle {
        visible: !!Theme.options.motionFps
        z: 99900; x: 8; y: 38; width: fps.implicitWidth + 16; height: 26; radius: 13; color: "#c0000000"
        Label { id: fps; anchors.centerIn: parent; color: "#7dffb0"; font.pixelSize: 12; text: Math.round(1 / Math.max(0.001, meter.smoothFrameTime)) + " fps · " + Motion.quality }
    }
    Image { id: snapshot; visible: false; asynchronous: false; cache: false; width: win.width; height: win.height }
    ShaderEffect {
        id: revealLayer
        anchors.fill: parent; z: 99000
        visible: revealRun.running || progress > 0 && progress < 1
        property var source: snapshot
        property size size: Qt.size(width, height)
        property point center
        property real progress: 0
        property real dots: Motion.style === "nothing" ? 1 : 0
        property color rim: Theme.accent
        fragmentShader: "reveal.frag.qsb"
        NumberAnimation {
            id: revealRun; target: revealLayer; property: "progress"; from: 0.001; to: 1
            duration: Motion.ms(820); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.55, 0.05, 0.2, 1.0, 1.0, 1.0]
            onFinished: { snapshot.source = ""; win.snapshotRef = null; revealLayer.progress = 0 }
        }
    }
    // Apagar / suspender: la pantalla se cierra en un círculo.
    Item {
        id: departure
        anchors.fill: parent; z: 99500
        visible: close > 0
        property real close: 0
        function restart() { leave.restart() }
        MouseArea { anchors.fill: parent; enabled: departure.visible }
        Rectangle { id: night; anchors.fill: parent; color: "black"; visible: false }
        ShaderEffectSource { id: nightTexture; sourceItem: night; visible: false; hideSource: true; live: false; textureSize: Qt.size(4, 4) }
        ShaderEffect {
            anchors.fill: parent
            property var source: nightTexture
            property size size: Qt.size(width, height)
            property point center: Qt.point(width / 2, height / 2)
            property real progress: Math.max(0.0001, 1 - departure.close)
            property real dots: Motion.style === "nothing" ? 1 : 0
            property color rim: Theme.accent
            fragmentShader: "reveal.frag.qsb"
        }
        Column {
            anchors.centerIn: parent; spacing: 18
            opacity: Math.max(0, departure.close * 3 - 2)
            scale: 0.7 + 0.3 * departure.close
            BeyondLogo { size: 130; anchors.horizontalCenter: parent.horizontalCenter }
            Label { id: departText; anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.pixelSize: 16 }
        }
        SequentialAnimation {
            id: leave
            NumberAnimation { target: departure; property: "close"; from: 0; to: 1; duration: Motion.ms(720); easing.type: Easing.InOutCubic }
            PauseAnimation { duration: Motion.ms(650) }
            ScriptAction { script: { const act = win.departAction; win.departAction = null; if (act) act() } }
            PauseAnimation { duration: 700 }
            // Si el equipo no se apagó (vista previa), la pantalla vuelve a abrirse.
            NumberAnimation { target: departure; property: "close"; to: 0; duration: Motion.ms(520); easing.type: Easing.OutCubic }
        }
    }
    // Arranque: solo el nombre. Una luz suave lo recorre y la pantalla se funde
    // con la de bloqueo, que entra en cascada. Dura lo mismo que antes: 8 s.
    FontLoader { id: bootFont; source: "assets/fonts/boot/Outfit-BeyondBoot.ttf" }
    Item {
        id: boot
        anchors.fill: parent; z: 100000
        property real t: 0
        property real open: 0
        readonly property int nameSize: Math.round(Math.min(width, height) * 0.135)
        visible: open < 1
        opacity: 1 - open
        MouseArea { anchors.fill: parent; enabled: boot.visible }
        Rectangle { anchors.fill: parent; color: "black" }
        BeyondLogo {
            anchors.centerIn: parent
            visible: win.desktopMode
            size: boot.nameSize * 2
            opacity: bootTitle.opacity
            scale: bootTitle.scale
            layer.enabled: visible && !Motion.reduced && boot.visible
            layer.smooth: true
            layer.effect: ShaderEffect {
                property real sweep: -0.4 + 1.8 * bootTitle.pass
                fragmentShader: "shine.frag.qsb"
            }
        }
        Text {
            id: bootTitle
            objectName: "bootTitle"
            visible: !win.desktopMode
            anchors.centerIn: parent
            text: "BeyondOS"; textFormat: Text.PlainText
            color: "#f7f7f8"
            font.family: bootFont.name
            font.pixelSize: boot.nameSize
            font.letterSpacing: boot.nameSize * 0.012
            opacity: Math.min(1, boot.t / 0.14)
            scale: 1 + 0.03 * boot.open * Motion.amount
            // Dos pasadas de luz; con movimiento reducido el texto queda quieto.
            readonly property real pass: Math.max(0, Math.min(1, boot.t < 0.5 ? (boot.t - 0.1) / 0.36 : (boot.t - 0.56) / 0.36))
            layer.enabled: visible && !Motion.reduced && boot.visible
            layer.smooth: true
            layer.effect: ShaderEffect {
                property real sweep: -0.4 + 1.8 * bootTitle.pass
                fragmentShader: "shine.frag.qsb"
            }
        }
        // Precompila todas las apps durante el boot (sin instanciarlas); los Loader reutilizan la caché de tipos.
        property var warm: []
        property int warmIndex: 0
        function warmNext() {
            if (warmIndex >= Catalog.apps.length) return
            const c = Qt.createComponent("apps/" + Catalog.apps[warmIndex++].file + ".qml", Component.Asynchronous)
            warm.push(c)
            if (c.status === Component.Loading) c.statusChanged.connect(warmNext)
            else Qt.callLater(warmNext)
        }
        Timer { interval: 400; running: true; onTriggered: boot.warmNext() }
        Component.onCompleted: if (win.users && win.users.startUnlocked()) {
            bootRun.stop(); boot.open = 1; lockScreen.locked = false
        }
        SequentialAnimation {
            id: bootRun
            running: true
            NumberAnimation { target: boot; property: "t"; from: 0; to: 1; duration: 7100; easing.type: Easing.Linear }
            ScriptAction { script: lockScreen.greet() }
            NumberAnimation { target: boot; property: "open"; from: 0; to: 1; duration: Math.max(200, Motion.ms(900)); easing.type: Easing.InOutSine }
        }
    }
}
