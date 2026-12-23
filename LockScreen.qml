import QtQuick
import "BeyondUI"
import "desktop"

Item {
    id: lock
    required property var shell
    property bool locked: true
    property bool booting: false
    property real lift: 0
    property bool dragging: false
    property real easedLift: lift
    Behavior on easedLift { enabled: !lock.dragging; NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
    property bool torch: false
    // Entrada en cascada del bloqueo: reloj desde delante, widgets y atajos desde abajo.
    property real intro: 1
    NumberAnimation { id: introRun; target: lock; property: "intro"; from: 0; to: 1; duration: Math.max(1, Motion.ms(1300)) }
    function greet() { if (!Motion.off) introRun.restart() }
    function part(delay) { return Motion.back(Math.max(0, Math.min(1, (intro - delay) / 0.55)), 2.2) }
    property bool entering: false
    property real pinProgress: entering ? 1 : 0
    Behavior on pinProgress {
        NumberAnimation { duration: lock.entering ? 390 : 280; easing.type: Easing.OutCubic }
    }
    property bool editing: false
    // Lock-screen editor, step 1: wallpaper gallery ("Collections"); step 2: the editor (editing). picker = open bottom sheet.
    property bool gallery: false
    property string picker: ""
    property string lastPicker: ""
    readonly property string pickerKey: picker || lastPicker
    onPickerChanged: if (picker) lastPicker = picker; else pickerHold.restart()
    onGalleryChanged: if (!gallery) galleryHold.restart()
    Timer { id: galleryHold; interval: 460 }
    Timer { id: pickerHold; interval: 400 }
    property bool widgetEditing: false
    // Lock-to-home flight of the clock
    property point homeClock: Qt.point(0, 0)
    property real homeFontPx: 100
    property size homeSize: Qt.size(0, 0)
    property real fly: 0
    // 0 = normal lock screen, 1 = Always-On Display (black, clock centred). Animates both ways.
    property real aodLevel: shell.aod ? 1 : 0
    Behavior on aodLevel { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
    property bool flyActive: false
    readonly property real handoff: Math.max(0, Math.min(1, (fly - 0.3) / 0.65))
    NumberAnimation {
        id: flight
        target: lock; property: "fly"; from: 0; to: 1; duration: 1300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.32, 0.72, 0.18, 1.0, 1.0, 1.0]
        onFinished: lock.flyActive = false
    }
    function rowStart(slots) {
        const w = slots * 64 + (slots - 1) * 12
        return Math.max(12, Math.min(lock.width - w - 12, clockFace.centerX - w / 2))
    }
    readonly property var widgetDefs: ({
        weather: {icon: Theme.weatherIcon(lock.wx.code), app: "weather", name: "Clima"},
        battery: {icon: "battery-high", app: "settings", name: "Batería"},
        calc: {icon: "calculator", app: "calc", name: "Calc"},
        clock: {icon: "alarm", app: "clock", name: "Reloj"}
    })
    readonly property var widgetKeys: ["weather", "battery", "calc", "clock"]
    readonly property var widgets: (Theme.options.lockWidgets || widgetKeys).filter(k => widgetKeys.indexOf(k) >= 0)
    readonly property var missingWidgets: widgetKeys.filter(k => widgets.indexOf(k) < 0)
    readonly property var shortcutDefs: ({
        torch: {symbol: "sun", name: "Linterna"}, camera: {symbol: "camera", name: "Cámara", app: "camera"},
        calc: {symbol: "calculator", name: "Calculadora", app: "calc"}, clock: {symbol: "alarm", name: "Reloj", app: "clock"},
        weather: {symbol: "cloud-sun", name: "Clima", app: "weather"}, music: {symbol: "music-notes", name: "Música", app: "music"},
        whatsapp: {symbol: "whatsapp-logo", name: "WhatsApp", app: "whatsapp"}, notes: {symbol: "note-pencil", name: "Notas", app: "notes"},
        gallery: {symbol: "images-square", name: "Galería", app: "gallery"}
    })
    readonly property var shortcuts: Theme.options.lockShortcuts || ["torch", "camera"]
    function setShortcut(index, key) { const list = shortcuts.slice(); list[index] = key; Theme.configure({lockShortcuts: list}) }
    readonly property var dateFormats: ["ddd, MMM d", "dddd, d MMMM", "d MMM yyyy", "dd/MM", "dddd", ""]
    readonly property string dateFormat: dateFormats[Math.min(dateFormats.length - 1, Theme.options.dateFormat || 0)]
    readonly property var pickerModel: pickerKey === "font" ? clockFace.styles.map((st, i) => ({key: String(i), label: Theme.tr(st[0]), symbol: "text-t"}))
        : pickerKey === "widgets" ? widgetKeys.map(k => ({key: k, label: Theme.tr(widgetDefs[k].name), symbol: widgetDefs[k].icon}))
        : pickerKey === "date" ? dateFormats.map((f, i) => ({key: String(i), label: f ? now.toLocaleDateString(Theme.locale, f) : Theme.tr("Sin fecha"), symbol: "calendar-blank"}))
        : Object.keys(shortcutDefs).map(k => ({key: k, label: Theme.tr(shortcutDefs[k].name), symbol: shortcutDefs[k].symbol})).concat([{key: "", label: Theme.tr("Ninguno"), symbol: "minus-circle"}])
    readonly property var pickerSelected: pickerKey === "font" ? [String(clockFace.config.face)] : pickerKey === "widgets" ? widgets : pickerKey === "date" ? [String(Theme.options.dateFormat || 0)]
        : pickerKey.indexOf("shortcut") === 0 ? [shortcuts[parseInt(pickerKey.slice(8))] || ""] : []
    function pickerPicked(key) {
        if (picker === "font") clockFace.update({face: parseInt(key)})
        else if (picker === "widgets") { if (widgets.indexOf(key) >= 0) removeWidget(key); else addWidget(key) }
        else if (picker === "date") { Theme.configure({dateFormat: parseInt(key)}); picker = "" }
        else if (picker.indexOf("shortcut") === 0) { setShortcut(parseInt(picker.slice(8)), key); picker = "" }
    }
    function setWidgets(list) { Theme.configure({lockWidgets: list}) }
    function removeWidget(key) { setWidgets(widgets.filter(k => k !== key)) }
    function addWidget(key) { setWidgets(widgets.concat([key])) }
    property bool pendingEditor: false
    function closeEditor() { pendingEditor = false; editing = false; gallery = false; picker = ""; entering = false }
    function editClock() {
        if (entering || editing || gallery || !locked || shell.sleeping) return
        destination = ""
        lift = 0
        if (shell.pinEnabled) { pendingEditor = true; entering = true }
        else gallery = true
    }
    property string destination: ""
    property point origin
    readonly property date now: shell.clock.now
    readonly property var wx: shell.wx
    readonly property real unit: Math.min(1, height / 860)
    signal shortcut(string key, point origin)
    width: parent.width; height: parent.height
    y: locked ? (shell.pinEnabled || shell.desktopMode ? 0 : -lift) : -height - 20
    visible: y > -height || flyActive
    // Liquid Glass sheet: while the lock sheet is lifted its bottom corners round off, like iOS 26.
    readonly property real corner: shell.pinEnabled ? 0 : Math.min(58, Math.max(0, -y) * 0.55)
    onLockedChanged: { if (locked) { flight.stop(); fly = 0; flyActive = false; if (!shell.sleeping) greet() } lift = 0; torch = false; widgetEditing = false; closeEditor() }
    function request(key, point) {
        lift = 0
        destination = key
        origin = point
        if (shell.pinEnabled) entering = true
        else unlock()
    }
    function unlock() {
        const plain = !destination && !shell.sleeping
        // Arm the flight before unlocking so the clock never drops to opacity 0 in between.
        if (plain) { fly = 0; flyActive = true }
        locked = false
        if (plain) flight.restart()
        if (destination) shortcut(destination, origin)
        destination = ""
    }
    Connections {
        target: lock.shell
        function onSleepingChanged() { if (lock.shell.sleeping) lock.closeEditor() }
    }
    Behavior on y { enabled: !lock.dragging && !(Theme.shell && Theme.shell.resizing); SpringAnimation { spring: 3; damping: 0.34; epsilon: 0.25 } }

    component T: Label { anchors.horizontalCenter: parent.horizontalCenter }
    Item {
    id: sheetBody
    anchors.fill: parent
    visible: !lock.shell.desktopMode
    MountainPaper {
        id: paper
        anchors.fill: parent
        shell: lock.shell
        filter: clockFace.filter
        blurAmount: clockFace.blurAmount
        zoom: 1 + (Math.min(0.3, lock.lift / 900) + (1 - lock.part(0)) * 0.3) * Motion.amount + 0.055 * lock.pinProgress
        Behavior on zoom { enabled: !lock.dragging; NumberAnimation { duration: 170 } }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#35000000" }
                GradientStop { position: 0.6; color: "transparent" }
                GradientStop { position: 1; color: "#30000000" }
            }
        }
    }
    GlassTexture { id: texture; scene: paper; zoom: paper.zoom; wallpaper: true }
    Rectangle { z: 1; anchors.fill: parent; color: "black"; opacity: lock.aodLevel; visible: opacity > 0 }
    MouseArea {
        anchors.fill: parent
        enabled: !lock.editing && !lock.gallery && !lock.entering && lock.pinProgress < 0.01 && !lock.torch
        property real start: 0
        property bool onWidgets: false
        onClicked: if (!onWidgets) lock.widgetEditing = false
        onPressAndHold: if (lock.lift < 8 && !onWidgets) lock.editClock()
        onPressed: mouse => {
            onWidgets = mouse.y > clockFace.shortcutsY - 14 && mouse.y < clockFace.shortcutsY + 120 && !lock.editing
            start = mapToItem(lock.parent, mouse.x, mouse.y).y; lock.dragging = true
        }
        onPositionChanged: mouse => lock.lift = Math.max(0, start - mapToItem(lock.parent, mouse.x, mouse.y).y)
        onReleased: { lock.dragging = false; if (lock.lift > 160) lock.request("", Qt.point(0,0)); else lock.lift = 0 }
        onCanceled: { lock.dragging = false; lock.lift = 0 }
    }
    TapHandler {
        id: sleepTap
        enabled: lock.locked && !lock.editing && !lock.gallery && !lock.entering && !lock.shell.sleeping && !lock.torch
        property double last: 0
        property point lastAt
        onTapped: point => {
            const p = point.position
            const now = Date.now()
            const second = now - last < 400 && Math.abs(p.x - lastAt.x) < 56 && Math.abs(p.y - lastAt.y) < 56
            last = second ? 0 : now; lastAt = p
            const onWidgets = p.y > clockFace.shortcutsY - 14 && p.y < clockFace.shortcutsY + 120
            if (second && !onWidgets && p.y < lock.height - 120) lock.shell.sleepNow()
        }
    }
    // Date + clock: direct child of the root, never inside the swipe/PIN container.
    // No scale, no opacity tied to lift, and the root's own swipe offset is cancelled, so the
    // position stays put during chevron drags, PIN reveal and any widget count. Only unlocking fades it.
    Item {
        id: fixedFace
        z: 2; enabled: lock.locked
        width: lock.width; height: lock.height
        anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
        // Static while locked (root swipe cancelled). On unlock it scales and flies onto the home clock.
        transform: [
            // El reloj llega desde delante; al arrastrar se aleja hacia el fondo.
            Scale {
                origin.x: clockFace.centerX; origin.y: clockFace.centerY
                xScale: (1 + (1 - lock.part(0.05)) * 1.1 * Motion.amount) * (lock.flyActive ? 1 : 1 - Math.min(0.24, lock.easedLift / 1300) * Motion.amount)
                yScale: xScale
            },
            Scale {
                origin.x: clockFace.centerX; origin.y: clockFace.centerY
                xScale: 1 + lock.fly * ((lock.homeSize.width > 0 ? lock.homeSize.width / Math.max(1, clockFace.bw) : lock.homeFontPx / Math.max(1, clockFace.fontPx * clockFace.stretchX)) - 1)
                yScale: 1 + lock.fly * ((lock.homeSize.height > 0 ? lock.homeSize.height / Math.max(1, clockFace.bh) : lock.homeFontPx / Math.max(1, clockFace.fontPx * clockFace.stretchY)) - 1)
            },
            Translate {
                x: lock.fly * (lock.homeClock.x - clockFace.centerX)
                y: -lock.y + lock.fly * (lock.homeClock.y - clockFace.centerY)
            },
            Translate {
                x: lock.aodLevel * (lock.width / 2 - clockFace.centerX)
                y: lock.aodLevel * (lock.height / 2 - clockFace.centerY)
            }
        ]
        opacity: lock.locked ? (1 - 0.6 * lock.aodLevel) * Math.min(1, lock.part(0.05) * 1.5) : lock.flyActive ? 1 - Math.max(0, Math.min(1, (lock.handoff - 0.55) / 0.45)) : 0
        Behavior on opacity { enabled: !lock.flyActive; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Rectangle {
            visible: lock.editing
            x: clockFace.bx; width: clockFace.bw; y: dateLabel.y - 5; height: dateLabel.height + 10; radius: 14
            color: "#12ffffff"; border.width: 1; border.color: "#70ffffff"
        }
        Label {
            id: dateLabel
            // left clock -> left-aligned date, right clock -> right-aligned, centre -> centred
            x: clockFace.bx + Math.max(0, clockFace.bw - width) * clockFace.config.horizontal + (6 - 12 * clockFace.config.horizontal)
            y: Math.max(18, clockFace.dateY - height)
            font.pixelSize: 16; font.weight: Font.DemiBold
            color: clockFace.tint
            style: Text.Raised; styleColor: "#90000000"
            opacity: lock.flyActive ? Math.max(0, 1 - lock.fly * 1.7) : 1
            text: lock.dateFormat ? lock.now.toLocaleDateString(Theme.locale, lock.dateFormat) : lock.editing ? Theme.tr("Sin fecha") : ""
        }
        MouseArea {
            z: 5; enabled: lock.editing && !lock.picker
            x: clockFace.bx; width: clockFace.bw; y: dateLabel.y - 5; height: dateLabel.height + 10
            onClicked: lock.picker = "date"
        }
        LockClock {
            id: clockFace
            anchors.fill: parent
            backdrop: texture; weather: ""
            motion: false
            editing: lock.editing
            time: Qt.formatTime(lock.now, "HH:mm")
            widgetIcons: lock.widgets.map(k => lock.widgetDefs[k].icon)
            filterNames: paper.filters.map(f => f[0])
            onWidgetsRequested: lock.picker = "widgets"
            onStylesRequested: lock.picker = "font"
            onDone: lock.closeEditor()
        }
    }
    // Widgets live outside the swipe container too: no drift or scale while swiping, only the root offset is cancelled.
    Item {
        id: widgetLayer
        z: 2
        width: lock.width; height: lock.height
        enabled: !lock.entering && lock.pinProgress < 0.01 && lock.locked
        opacity: lock.locked ? (1 - lock.pinProgress) * (1 - lock.aodLevel) : 0
        Behavior on opacity { enabled: !lock.locked; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        scale: lock.locked ? 1 : 0.92
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        transform: Translate { y: -lock.y - lock.easedLift * 0.55 * Motion.amount }
        Repeater {
            model: lock.widgets
            GlassCard {
                id: widget
                required property int index
                required property string modelData
                readonly property var def: lock.widgetDefs[modelData]
                readonly property int slots: lock.widgets.length + (lock.widgetEditing && lock.missingWidgets.length ? 1 : 0)
                visible: !lock.editing && !lock.shell.desktopMode
                opacity: 0; scale: 0.7
                Component.onCompleted: { opacity = 1; scale = 1 }
                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
                x: lock.rowStart(slots) + index * 76
                y: clockFace.shortcutsY + (1 - lock.part(0.2 + index * 0.08)) * 420 * Motion.amount
                    - lock.easedLift * index * 0.07 * Motion.amount
                Behavior on x { enabled: !(Theme.shell && Theme.shell.resizing); NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                width: 64; height: 64; radius: 18
                source: texture; interactive: true; tint: "#46000000"; highlight: 1
                rotation: lock.widgetEditing ? (index % 2 ? 1.6 : -1.6) : 0
                Behavior on rotation { NumberAnimation { duration: 140 } }
                Accessible.name: def.name
                Glyph { width: 26; anchors.centerIn: parent; anchors.verticalCenterOffset: -8; symbol: widget.def.icon }
                T {
                    y: 40; font.pixelSize: 11
                    text: modelData === "weather" ? (lock.wx.temp !== undefined ? lock.wx.temp + "°" : "--")
                        : modelData === "battery" ? (lock.shell.bat || "CA") : widget.def.name
                }
                onClicked: if (lock.widgetEditing) lock.widgetEditing = false; else lock.request(def.app, Qt.point(x + 32, y + 32))
                onHeld: lock.widgetEditing = true
                Rectangle {
                    visible: scale > 0.01
                    scale: lock.widgetEditing ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2 } }
                    x: -8; y: -8; width: 26; height: 26; radius: 13; color: "#ff453a"
                    border.width: 1.5; border.color: "#e0ffffff"
                    Rectangle { anchors.centerIn: parent; width: 12; height: 2.5; radius: 1.25; color: "white" }
                    Accessible.name: Theme.tr("Quitar ") + widget.def.name
                    TapHandler { onTapped: lock.removeWidget(widget.modelData) }
                }
            }
        }
        GlassCard {
            id: addSlot
            readonly property bool shown: lock.widgetEditing && lock.missingWidgets.length > 0 && !lock.editing
            visible: opacity > 0.01
            opacity: shown ? 1 : 0; scale: shown ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
            enabled: shown
            readonly property int slots: lock.widgets.length + 1
            x: lock.rowStart(slots) + lock.widgets.length * 76; y: clockFace.shortcutsY
            Behavior on x { enabled: !(Theme.shell && Theme.shell.resizing); NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            width: 64; height: 64; radius: 18
            source: texture; interactive: true; tint: "#28000000"; highlight: 0.8
            Accessible.name: Theme.tr("Añadir widget")
            Glyph { width: 26; anchors.centerIn: parent; symbol: "plus" }
            onClicked: lock.addWidget(lock.missingWidgets[0])
        }
        GlassButton {
            opacity: lock.widgetEditing && !lock.editing ? 1 : 0
            visible: opacity > 0.01; enabled: opacity > 0.9
            Behavior on opacity { NumberAnimation { duration: 200 } }
            readonly property int n: Math.max(1, lock.widgets.length + (lock.missingWidgets.length ? 1 : 0))
            x: lock.rowStart(n) + 38 * n - 6 - width / 2
            y: clockFace.shortcutsY + 76 + (1 - opacity) * 10; width: 96; height: 40
            source: texture; label: Theme.tr("Listo"); selected: true
            onClicked: lock.widgetEditing = false
        }
    }
    Item {
        id: content
        anchors.fill: parent
        enabled: !lock.entering && lock.pinProgress < 0.01 && lock.locked
        opacity: (1 - Math.min(1, lock.easedLift / 380)) * (1 - lock.pinProgress) * (1 - lock.aodLevel)
        scale: 1 - 0.092 * lock.pinProgress
        transform: Translate {
            y: -48 * lock.pinProgress - (lock.shell.pinEnabled ? Math.min(80, lock.easedLift * 0.36) : 0)
            Behavior on y { enabled: !lock.dragging; NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
        }
        MessageIsland {
            x: 24; y: clockFace.shortcutsY + 80; width: parent.width - 48
            visible: !lock.editing && !lock.widgetEditing && Theme.options.alerts && !!lock.shell.lastChat.chat
            source: texture; message: lock.shell.lastChat
            privateMode: !Theme.options.lockContent || lock.shell.aod
            onClicked: lock.request("whatsapp", Qt.point(lock.width / 2, y + height / 2))
        }
        NowPlaying {
            visible: !lock.editing && lock.shell.player.hasSession
            compact: heightLimit < 92
            readonly property real heightLimit: lock.height - 145 - clockFace.shortcutsY - 160
            x: 24; y: parent.height - height - 145; width: parent.width - 48
            source: texture
            player: lock.shell.player
            onJump: lock.request("music", Qt.point(lock.width / 2, y + height / 2))
        }
        Repeater {
            model: 2
            GlassButton {
                id: shortcut
                required property int index
                readonly property string fn: lock.shortcuts[index] || ""
                readonly property var def: lock.shortcutDefs[fn]
                x: (index ? lock.width - 86 : 28) + (index ? 1 : -1) * (1 - lock.part(0.35)) * 140 * Motion.amount
                y: lock.height - 106 + (1 - lock.part(0.35)) * 90 * Motion.amount
                width: 58; height: 58; source: texture
                symbol: def ? def.symbol : "plus"; iconSize: 26; tint: "#40000000"; highlight: 1
                visible: !lock.shell.aod && !lock.shell.desktopMode && (!!def || lock.editing)
                enabled: !lock.picker
                Accessible.name: def ? Theme.tr(def.name) : Theme.tr("Añadir atajo")
                onClicked: {
                    if (lock.editing) lock.picker = "shortcut" + index
                    else if (fn === "torch") lock.torch = true
                    else if (def) lock.request(def.app, Qt.point(x + 29, y + 29))
                }
                Rectangle {
                    anchors.fill: parent; radius: width / 2; color: "#12ffffff"
                    opacity: lock.editing ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 260 } }
                    border.width: 1; border.color: "#b0ffffff"
                }
                Rectangle {
                    visible: scale > 0.01
                    scale: lock.editing && !!shortcut.def ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 2 } }
                    x: -6; y: -6; width: 24; height: 24; radius: 12; color: "#8e8e93"
                    border.width: 1.5; border.color: "#e0ffffff"
                    Rectangle { anchors.centerIn: parent; width: 11; height: 2.5; radius: 1.25; color: "white" }
                    Accessible.name: Theme.tr("Quitar atajo")
                    TapHandler { onTapped: lock.setShortcut(shortcut.index, "") }
                }
            }
        }
        T { y: parent.height - 34; text: Theme.tr(lock.shell.desktopMode ? "Pulsa Enter para entrar" : "Desliza hacia arriba"); font.pixelSize: 12; opacity: 0.85; visible: !lock.shell.aod && !lock.editing }
    }
    Loader {
        anchors.fill: parent
        active: lock.entering || lock.pinProgress > 0
        enabled: lock.entering && lock.locked
        focus: enabled
        onLoaded: if (enabled) item.forceActiveFocus()
        sourceComponent: PinPad {
            progress: lock.pinProgress
            backdrop: texture
            onVerified: {
                if (!lock.entering || !lock.locked || lock.shell.sleeping) return
                if (!lock.pendingEditor) { lock.unlock(); return }
                lock.gallery = true
                lock.entering = false
                lock.pendingEditor = false
            }
            onCancel: lock.closeEditor()
        }
    }
    Loader {
        z: 6
        anchors.fill: parent
        active: lock.gallery || galleryHold.running
        sourceComponent: LockGallery {
            shown: lock.gallery
            backdrop: texture
            items: Theme.wallpapers
            current: Theme.options.wallpaper || ""
            now: lock.now
            onChosen: (url, adaptive) => Theme.configure({wallpaper: url, adaptive: adaptive})
            onCustomize: { lock.gallery = false; lock.editing = true }
            onAdd: { lock.gallery = false; lock.request("gallery", Qt.point(lock.width / 2, lock.height - 75)) }
            onClosed: lock.closeEditor()
        }
    }
    Loader {
        z: 7
        anchors.fill: parent
        active: (lock.picker !== "" && (lock.editing || lock.gallery)) || pickerHold.running
        sourceComponent: LockPicker {
            shown: lock.picker !== ""
            backdrop: texture
            title: lock.pickerKey === "font" ? Theme.tr("Fuente") : lock.pickerKey === "widgets" ? Theme.tr("Widgets") : lock.pickerKey === "date" ? Theme.tr("Fecha") : Theme.tr("Atajo")
            model: lock.pickerModel
            selected: lock.pickerSelected
            onPicked: key => lock.pickerPicked(key)
            onClosed: lock.picker = ""
        }
    }
    }
    // En PC el bloqueo es propio: reloj, cuentas y AOD.
    Loader {
        z: 20
        anchors.fill: parent
        active: lock.shell.desktopMode && lock.visible
        sourceComponent: DesktopLock { sheet: lock; shell: lock.shell }
    }
    // Rounded Liquid Glass sheet: while lifted, the body is redrawn from a texture in four pieces,
    // two bottom corners being masked by the project's circular shader (no QtQuick.Effects needed).
    Item {
        id: roundedSheet
        anchors.fill: parent
        z: 9
        visible: lock.corner > 0.5
        readonly property real r: Math.max(1, lock.corner)
        readonly property real dpr: Screen.devicePixelRatio
        component Slice: ShaderEffectSource {
            sourceItem: sheetBody
            hideSource: roundedSheet.visible
            live: roundedSheet.visible
            smooth: true
            textureSize: Qt.size(Math.max(1, Math.ceil(width * roundedSheet.dpr)), Math.max(1, Math.ceil(height * roundedSheet.dpr)))
        }
        Slice { x: 0; y: 0; width: lock.width; height: lock.height - roundedSheet.r; sourceRect: Qt.rect(x, y, width, height) }
        Slice { x: roundedSheet.r; y: lock.height - roundedSheet.r; width: lock.width - 2 * roundedSheet.r; height: roundedSheet.r
                sourceRect: Qt.rect(x, y, width, height) }
        Item {
            x: 0; y: lock.height - roundedSheet.r; width: roundedSheet.r; height: roundedSheet.r; clip: true
            ShaderEffect {
                y: -roundedSheet.r; width: 2 * roundedSheet.r; height: width
                property var source: Slice { visible: false; width: 2 * roundedSheet.r; height: width; sourceRect: Qt.rect(0, lock.height - height, width, height) }
                fragmentShader: "avatar.frag.qsb"
            }
        }
        Item {
            x: lock.width - roundedSheet.r; y: lock.height - roundedSheet.r; width: roundedSheet.r; height: roundedSheet.r; clip: true
            ShaderEffect {
                x: -roundedSheet.r; y: -roundedSheet.r; width: 2 * roundedSheet.r; height: width
                property var source: Slice { visible: false; width: 2 * roundedSheet.r; height: width; sourceRect: Qt.rect(lock.width - width, lock.height - height, width, height) }
                fragmentShader: "avatar.frag.qsb"
            }
        }
    }
    // Liquid Glass lip: a real glass lens peeking out under the rounded bottom edge of the lifted sheet.
    GlassCard {
        z: 8
        visible: lock.corner > 0.5
        opacity: Math.min(1, lock.corner / 20)
        x: -6; width: lock.width + 12
        y: lock.height - lock.corner * 2; height: lock.corner * 2 + 16
        radius: lock.corner + 8
        source: texture; clearGlass: false; shadow: false
        tint: "#26ffffff"; tintEnd: "#40ffffff"; highlight: 1; refraction: 1.5
    }
    Rectangle { z: 3; anchors.fill: parent; color: "white"; visible: lock.torch; TapHandler { onTapped: lock.torch = false } }
}
