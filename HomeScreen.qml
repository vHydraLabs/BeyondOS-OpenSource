import QtQuick
import "BeyondUI"
import "apps/Catalog.js" as Catalog

Item {
    id: home
    required property var shell
    property var installed: []
    Component.onCompleted: backend.refreshApps()
    Connections { target: backend; function onAppsReady(items) { home.programs = items; home.installed = items.filter(a => !a.native) } }
    property var programs: []
    property var folder: null
    property var lastFolder: null
    property point folderOrigin
    onFolderChanged: if (folder) lastFolder = folder
    readonly property var ordered: Catalog.ordered(Theme.options.homeOrder, Theme.options.storeApps)
    readonly property var apps: ordered.slice(0, -4).filter(a => !Theme.options.hiddenApps.includes(a.key))
    readonly property var hiddenList: ordered.slice(0, -4).filter(a => Theme.options.hiddenApps.includes(a.key))
    property bool adding: false
    readonly property var entries: layout(Theme.options.folders ? Catalog.byColor(apps) : apps, installed, Theme.options.slots, editing)
    // Free placement: every app keeps its own cell (Theme.options.slots); empty cells are real, tappable targets.
    function layout(list, extra, slots, edit) {
        const all = list.concat(extra)
        if (Theme.options.folders) return all
        const out = [], rest = []
        for (const a of all) {
            const c = a.key && slots ? slots[a.key] : undefined
            if (c !== undefined && out[c] === undefined) out[c] = a; else rest.push(a)
        }
        let i = 0
        for (const a of rest) { while (out[i] !== undefined) i++; out[i] = a }
        let end = out.length
        if (edit) {
            const pages = 1 + Math.max(0, Math.ceil((end - firstCount) / laterCount))
            end = firstCount + pages * laterCount
        }
        for (let j = 0; j < end; j++) if (out[j] === undefined) out[j] = {key:"", name:"", blank:true, cell:j}
        return out
    }
    function placeAt(a, target) {
        const cells = {}
        entries.forEach((e, i) => { if (e.key) cells[e.key] = i })
        const from = cells[a]
        if (from === undefined) return
        if (target[0] === "#") cells[a] = parseInt(target.slice(1))
        else if (cells[target] !== undefined) { cells[a] = cells[target]; cells[target] = from }
        else return
        Theme.configure({slots: cells})
    }
    readonly property real progress: shell.presentation && !shell.desktopMode ? Math.max(0, Math.min(1,shell.presentation.progress)) : 0
    // The analog icon needs seconds only while the desktop is actually on screen.
    property date now: new Date()
    readonly property bool ticking: visible && atHome && !shell.sleeping && !shell.panel && shell.cc < 0.02
    onTickingChanged: if (ticking) now = shell.clock.now
    Connections {
        target: home.shell.clock
        enabled: home.ticking
        function onNowChanged() { home.now = home.shell.clock.now }
    }
    property real arrival: 1
    // Widgets land first (iOS 26.5): they zoom out of the glass in the opening 45 % of the arrival.
    readonly property real widgetReveal: Motion.reduced ? 1 : Math.max(0, Math.min(1, (arrival - 0.12) / 0.55))
    // Lock-to-home hand-off: the lock clock lands exactly on this clock, then this one fades in.
    property real clockReveal: 1
    readonly property point clockCenter: Qt.point(width / 2 + 2 + hero.x, hero.y + face.y + face.height / 2)
    readonly property real clockFontPx: face.font.pixelSize
    readonly property size clockSize: Qt.size(face.width, face.height)
    NumberAnimation {
        id: enterDesktop
        target: home; property: "arrival"; from: 0; to: 1; duration: Math.max(1, Motion.ms(1250))
    }
    // Onda de vecinos: cuando algo se abre o cae, los íconos cercanos saltan y vuelven.
    property point waveAt
    property real waveForce: 0
    property real wave: 0
    NumberAnimation { id: waveRun; target: home; property: "wave"; from: 0; to: 1; duration: Motion.ms(760) }
    Connections {
        target: Motion
        function onImpulse(at, strength) {
            if (Motion.reduced) return
            home.waveAt = at
            home.waveForce = strength
            waveRun.restart()
        }
        function onReplay(effect) { if (effect === "cascade") enterDesktop.restart() }
    }
    // Posición anterior de cada ícono, para que al reordenar viajen en vez de saltar.
    property var lastSpots: ({})
    property string focusKey
    property var landing: []
    Connections {
        target: home.shell
        function onLockedChanged() {
            if (!home.shell.locked && home.shell.current < 0 && !Motion.off)
                enterDesktop.restart()
        }
    }
    property real folderDepth: folder ? 1 : 0
    Behavior on folderDepth { NumberAnimation { duration: Motion.ms(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
    readonly property real unit: Math.min(1.12, height / 860, width / 390)
    // Large screens (1080p, tablets, 4:3, 16:9) scale icons and trays up; phones stay at 1.
    readonly property real big: Math.max(1, Math.min(1.6, height / 860, width / 600))
    readonly property int pixels: Math.round(Theme.iconPixels * big)
    readonly property bool small: height < 635
    readonly property bool landscape: width > height && height < 640
    readonly property real gutter: Math.max(14, Math.min(26, width * 0.047))
    readonly property real trayWidth: Math.min(width - 2 * gutter, 544 * big)
    readonly property real clockTop: 37
    readonly property real widgetTop: landscape ? (editing ? 111 : 76) : Math.max(116, Math.round(207 * unit))
    readonly property real widgetHeight: Math.min(188, Math.round(178 * unit), (trayWidth - 14) * 0.52)
    readonly property real iconTop: widgetTop + (landscape || (Theme.options.widgetOff && !editing) ? 0 : widgetHeight + 18 * unit)
    readonly property real space: Theme.options.showIconLabels ? 27 : 11
    readonly property real rowSpace: Theme.options.iconPixels ? pixels + space : (small ? 72 : 82 * big)
    readonly property real contentWidth: Math.min(width - 14, 760 * big)
    readonly property int columns: Theme.options.iconPixels ? Math.max(2, Math.min(7,
        Math.floor(contentWidth / Math.max(pixels + 12, Theme.options.showIconLabels ? 74 : 56)))) :
        Math.max(4, Math.min(7, Math.floor(contentWidth / (94 * big))))
    readonly property real cellWidth: contentWidth / columns
    readonly property real gridEnd: pager.y - 3
    readonly property int rows: Math.max(1, Math.min(5, Math.floor((gridEnd - iconTop) / (small && !Theme.options.iconPixels ? 66 : rowSpace))))
    readonly property int otherRows: Math.max(1, Math.min(7, Math.floor((gridEnd - widgetTop) / rowSpace)))
    readonly property int firstCount: columns * rows
    readonly property int laterCount: columns * otherRows
    readonly property int pageCount: 1 + Math.max(0, Math.ceil((entries.length - firstCount) / laterCount))
    property int page: 0
    property real position: 0
    property bool editing: false
    property string picked: ""
    property string moving: ""
    property point finger
    property string over: ""
    readonly property bool atHome: shell.current < 0 && !shell.locked
    onAtHomeChanged: if (!atHome) closeTools()
    onPageCountChanged: if (page >= pageCount) go(pageCount - 1)
    onEditingChanged: { picked = ""; moving = ""; over = ""; adding = false; if (!editing) tab = "" }
    // La app abierta empuja al inicio hacia el fondo; el gesto atrás lo trae de vuelta.
    readonly property real recede: progress * (1 - 0.8 * Math.min(1, shell.backPull * 2.2))
        * (1 - 0.6 * Math.min(1, Math.abs(shell.switchX) / 120))
    scale: 1 - (0.08 + (Motion.style === "ios" ? 0.26 : 0.12) * Motion.amount) * recede
    opacity: 1 - Math.min(1, recede * 2.4)
    enabled: atHome && !shell.panel && shell.cc < 0.02 && !shell.wifiOpen
    visible: recede < 0.999
    function closeTools() { folder = null; editing = false }
    function go(index) {
        page = Math.max(0, Math.min(pageCount - 1, index))
        position = page
    }
    function edit(key) {
        if (folder || !enabled || editing) return
        if (Theme.options.layoutLocked) { shell.notify("Diseño del inicio bloqueado"); return }
        editing = true
        picked = key || ""
    }
    function choose(key) {
        if (!key) return
        if (!picked && key[0] === "#") return
        if (!picked || picked === key) { picked = picked === key ? "" : key; return }
        if (!Theme.options.folders) { placeAt(picked, key); picked = ""; return }
        const keys = ordered.map(a => a.key)
        const a = keys.indexOf(picked), b = keys.indexOf(key)
        if (a >= 0 && b >= 0) {
            keys[a] = key
            keys[b] = picked
            Theme.configure({homeOrder:keys})
        }
        picked = ""
    }
    function removePicked() {
        if (!picked || !Catalog.find(picked)) return
        Theme.configure({hiddenApps: Theme.options.hiddenApps.concat([picked])})
        picked = ""
    }
    function restore(key) {
        Theme.configure({hiddenApps: Theme.options.hiddenApps.filter(k => k !== key)})
        if (hiddenList.length <= 1) adding = false
    }
    function findIcon(match) {
        const group = pages.itemAt(page)
        const cells = group && group.item ? group.item.icons : null
        for (const set of [pinned, cells]) {
            if (!set) continue
            for (let i = 0; i < set.count; i++) {
                const icon = set.itemAt(i)
                if (!icon || !icon.app) continue
                const p = icon.mapToItem(home, (icon.width - icon.size) / 2, 0)
                const rect = Qt.rect(p.x, p.y, icon.size, icon.size)
                if (match(icon.app, rect)) return {rect:rect, app:icon.app}
            }
        }
        return null
    }
    function iconRect(key) {
        const item = findIcon(app => app.key === key || (app.children && app.children.some(a => a.key === key)))
        return item ? item.rect : null
    }
    function targetAt(point) {
        const item = findIcon((app, r) => (!!app.key || !!app.blank) && Math.abs(r.x + r.width/2 - point.x) < r.width/2 + 7 &&
                              Math.abs(r.y + r.height/2 - point.y) < r.height/2 + 10)
        return item ? (item.app.key || "#" + item.app.cell) : ""
    }

    Rectangle {
        anchors.fill: parent
        visible: Theme.options.showIconLabels
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.48; color: "transparent" }
            GradientStop { position: 0.77; color: "#2c000000" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    component HomeLabel: Label {
        style: Text.Raised; styleColor: "#a0000000"
        renderType: Text.NativeRendering
    }

    component Icon: Item {
        id: launcher
        required property var app
        property bool named: Theme.options.showIconLabels
        // Icons pop in one after another when the desktop arrives (order < 0 = no stagger).
        property int order: -1
        readonly property real reveal: order < 0 ? 1 : Math.max(0, Math.min(1, (home.arrival - Math.min(order, 28) * 0.02) / 0.42))
        // Cada ícono cae desde delante del cristal, se pasa y se asienta.
        readonly property real pop: Motion.back(reveal, 2.6)
        scale: (1 + 1.5 * (1 - pop) * Motion.amount) * (1 - 0.16 * Math.abs(jolt))
        // Empuje radial de la onda de vecinos.
        readonly property point spot: { home.width; home.height; x; y; return mapToItem(home, width / 2, height / 2) }
        readonly property real reach: home.wave > 0 && home.wave < 1 ? Math.hypot(spot.x - home.waveAt.x, spot.y - home.waveAt.y) : 0
        readonly property real jolt: reach < 8 ? 0 : home.waveForce * Motion.amount
            * Motion.wobble(home.wave * 1.25 - reach / 2200, 1.5, 3) * Math.max(0, 1 - reach / (home.height * 1.1))
        readonly property real push: (Motion.style === "hyper" || Motion.style === "beyond" ? 74 : Motion.style === "cards" ? 20 : 52) * jolt
        // Reacomodo: viaja desde donde estaba.
        property real fromDx: 0
        property real fromDy: 0
        property real travel: 1
        // Recién instalada: cae desde arriba y rebota la primera vez que se ve.
        readonly property bool fresh: !!key && order >= 0 && home.shell.freshApp === key && home.visible && home.shell.current < 0
        property real drop: 0
        onFreshChanged: if (fresh) dropRun.restart()
        SequentialAnimation {
            id: dropRun
            NumberAnimation { target: launcher; property: "drop"; from: -home.height * 0.7; to: 0; duration: Motion.ms(900); easing.type: Easing.OutBounce }
            ScriptAction { script: { home.shell.freshApp = ""; Motion.impulse(launcher.mapToItem(home, launcher.width / 2, launcher.height / 2), 1) } }
        }
        property real lift: 0
        NumberAnimation { id: travelRun; target: launcher; property: "travel"; from: 0; to: 1; duration: Motion.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot }
        function remember() {
            if (!key || order < 0) return
            const p = mapToItem(home, 0, 0)
            const was = home.lastSpots[key]
            home.lastSpots[key] = Qt.point(p.x, p.y)
            if (!was || Motion.off) return
            fromDx = was.x - p.x; fromDy = was.y - p.y
            if (Math.abs(fromDx) + Math.abs(fromDy) > 2 && Math.abs(fromDx) < home.width) travelRun.restart()
        }
        // Un Timer propio muere con el ícono; Qt.callLater podía correr sobre uno ya destruido.
        Timer { interval: 0; running: true; onTriggered: launcher.remember() }
        transform: [
            Translate {
                readonly property real away: order < 0 || !launcher.parent ? 0 : 0.95 * (1 - launcher.pop) * Motion.amount
                x: (launcher.x + launcher.width / 2 - (launcher.parent ? launcher.parent.width : 0) / 2) * away
                y: (launcher.y + launcher.height / 2 - (launcher.parent ? launcher.parent.height : 0) / 2) * away * 0.6
                   + (1 - launcher.pop) * Motion.dist(150) + launcher.lift + launcher.drop
            },
            Translate {
                x: launcher.fromDx * (1 - launcher.travel) + (launcher.reach ? (launcher.spot.x - home.waveAt.x) / launcher.reach : 0) * launcher.push
                y: launcher.fromDy * (1 - launcher.travel) + (launcher.reach ? (launcher.spot.y - home.waveAt.y) / launcher.reach : 0) * launcher.push
            },
            Rotation {
                origin.x: launcher.width / 2; origin.y: launcher.size / 2
                axis { x: 1; y: 0; z: 0 }
                angle: (1 - launcher.reveal) * -70 * Motion.amount
            }
        ]
        readonly property string key: app.key || ""
        readonly property bool marked: !!key && key === home.picked
        readonly property bool blank: !!app.blank
        readonly property bool hovered: (!!key || blank) && (blank ? "#" + app.cell : key) === home.over
        Accessible.name: app.name
        readonly property real size: Math.max(1, Math.floor(Math.min(home.pixels, width - 12, height - (named ? 25 : 5))))
        opacity: (home.moving && home.moving === key ? 0.22 : home.editing && !key ? 0.5 : 1) * Math.min(1, reveal * 2.2)
        function hit(p) {
            return p.x >= (width - size) / 2 - 10 && p.x <= (width + size) / 2 + 10 && p.y >= -6 && p.y <= size + (named ? 26 : 8)
        }
        function launch() {
            if (blank) { if (home.editing) home.choose("#" + app.cell); return }
            if (home.editing) { home.choose(key); return }
            const point = mapToItem(home, width / 2, size / 2)
            if (app.children) { home.folderOrigin = point; home.folder = app }
            else if (app.key) home.shell.openApp(app.key, point, null, size)
            else home.shell.launchExternal(app, point)
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: launcher.size * 0.5; height: width; radius: width * 0.3
            y: (launcher.size - height) / 2
            color: launcher.hovered ? "#40ffffff" : "#14ffffff"
            border.color: "#55ffffff"; border.width: 1
            visible: launcher.blank && home.editing
        }
        Rectangle {
            anchors.centerIn: graphic
            width: launcher.size + 8; height: width; radius: width * 0.3
            color: "#35ffffff"; border.color: "white"; border.width: 2
            visible: launcher.marked || launcher.hovered
        }
        Loader {
            id: graphic
            anchors.horizontalCenter: parent.horizontalCenter
            width: launcher.size; height: width
            // Consola: el último abierto queda enfocado con un aro que respira.
            Rectangle {
                visible: Motion.style === "console" && !Motion.off && !!launcher.key && home.focusKey === launcher.key
                anchors.centerIn: parent; width: launcher.size + 12; height: width; radius: width * 0.3
                color: "transparent"; border.width: 3; border.color: Theme.accent
                SequentialAnimation on scale {
                    running: Motion.style === "console" && home.visible && home.focusKey === launcher.key; loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 1.1; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
            }
            // Material: onda desde el centro al tocar.
            Rectangle {
                id: ink
                anchors.centerIn: parent; width: launcher.size * 1.7; height: width; radius: width / 2
                color: Theme.accent; visible: opacity > 0; opacity: 0
                ParallelAnimation {
                    id: inkRun
                    NumberAnimation { target: ink; property: "scale"; from: 0.2; to: 1; duration: Motion.ms(480); easing.type: Easing.OutCubic }
                    NumberAnimation { target: ink; property: "opacity"; from: 0.55; to: 0; duration: Motion.ms(520) }
                }
                Connections {
                    target: press
                    function onPressedChanged() {
                        if (!press.pressed) return
                        if (launcher.key) home.focusKey = launcher.key
                        if (Motion.style === "material" && !Motion.off) inkRun.restart()
                    }
                }
            }
            scale: launcher.hovered ? 0.8 : launcher.marked ? 1.14 : press.pressed ? 0.82 : 1
            Behavior on scale { SpringAnimation { spring: Motion.bouncy.spring + 1.4; damping: Motion.bouncy.damping; epsilon: 0.001 } }
            // Al editar, los íconos quedan sueltos y tiemblan, cada uno a su ritmo.
            property real shake: 0
            rotation: shake
            SequentialAnimation on shake {
                running: home.editing && !!launcher.key && !launcher.marked && !Motion.reduced && home.visible
                loops: Animation.Infinite
                onRunningChanged: if (!running) graphic.shake = 0
                PauseAnimation { duration: (launcher.key.charCodeAt(0) * 17) % 90 }
                NumberAnimation { from: 0; to: 3.4; duration: 70; easing.type: Easing.InOutSine }
                NumberAnimation { to: -3.4; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 70; easing.type: Easing.InOutSine }
            }
            sourceComponent: launcher.blank ? null : launcher.app.children ? folderIcon : launcher.app.key ? nativeIcon : externalIcon
            Component {
                id: folderIcon
                GlassCard {
                    source: Theme.texture
                    radius: launcher.size * (Theme.options.roundIcons ? 0.5 : 0.28); tint: "#57000000"; highlight: 0.95
                    Grid {
                        anchors.centerIn: parent; columns: 2; spacing: 3
                        Repeater {
                            model: launcher.app.children.slice(0,4)
                            SquircleIcon {
                                source: Theme.texture
                                required property var modelData
                                width: launcher.size * 0.34; app: modelData; shadow: false
                            }
                        }
                    }
                }
            }
            Component {
                id: nativeIcon
                SquircleIcon { source: Theme.texture; app: launcher.app; now: home.now }
            }
            Component {
                id: externalIcon
                Image { source: "image://icon/" + launcher.app.icon }
            }
        }
        Rectangle {
            readonly property int count: launcher.app.children
                ? launcher.app.children.reduce((total,a) => total + (home.shell.badges[a.key] || 0), 0)
                : home.shell.badges[launcher.app.key] || 0
            visible: Theme.options.badges && count > 0 && !home.editing
            x: (parent.width + launcher.size) / 2 - 17; y: -3
            width: count > 99 ? 32 : 22; height: 22; radius: 11; color: "#ff414c"
            onCountChanged: if (count > 0 && !Motion.off) badgePop.restart()
            NumberAnimation on scale { id: badgePop; running: false; from: 2.3; to: 1; duration: Motion.ms(620); easing.type: Easing.OutBack; easing.overshoot: 3 }
            Label { anchors.centerIn: parent; text: parent.count > 99 ? "99+" : parent.count; font.pixelSize: 12; font.weight: Font.DemiBold }
        }
        Rectangle {
            visible: home.editing && !!launcher.key && !!Catalog.find(launcher.key) && !home.moving
            x: (parent.width - launcher.size) / 2 - 7; y: -6; width: 24; height: 24; radius: 12
            color: "#ee3a3a40"; border.width: 1.5; border.color: "#aaffffff"
            Rectangle { anchors.centerIn: parent; width: 11; height: 2.5; radius: 1.25; color: "white" }
            TapHandler { margin: 8; gesturePolicy: TapHandler.ReleaseWithinBounds
                         onTapped: { home.picked = launcher.key; home.removePicked() } }
        }
        HomeLabel {
            visible: launcher.named
            y: launcher.size + 3; width: parent.width - 4; x: 2
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: home.width < 365 ? 12 : 13; font.weight: Font.Medium
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10
            text: Theme.tr(launcher.app.name)
        }
        TapHandler {
            id: press
            property bool held: false
            onPressedChanged: if (pressed) held = false
            onLongPressed: {
                held = true
                if (!home.folder) home.edit(launcher.key)
            }
            onTapped: point => { if (!held && launcher.hit(point.position)) launcher.launch() }
        }
        DragHandler {
            id: reorder
            enabled: home.editing && !!launcher.key
            target: null
            onActiveChanged: {
                if (active) {
                    home.moving = launcher.key
                    home.picked = launcher.key
                    home.finger = launcher.mapToItem(home, centroid.position)
                } else if (home.moving === launcher.key) {
                    const target = home.over
                    home.over = ""
                    home.moving = ""
                    if (target) Qt.callLater(function() { home.choose(target) })
                }
            }
            onCentroidChanged: if (active) {
                home.finger = launcher.mapToItem(home, centroid.position)
                home.over = home.targetAt(home.finger)
            }
        }
    }
    HomeLabel {
        visible: home.landscape && !home.editing
        anchors.horizontalCenter: parent.horizontalCenter; y: 34
        font.pixelSize: 18; font.weight: Font.DemiBold
        text: Qt.formatTime(home.now, "HH:mm") + "    " + home.now.toLocaleDateString(Theme.locale, "ddd d MMM")
    }
    Item {
        id: hero
        x: -12 * Math.sin(Math.PI * home.position) + Theme.options.clockOffset[0] + (clockDrag.active ? clockDrag.translation.x : 0)
        width: parent.width
        y: home.clockTop + (home.editing ? 26 : 0) + Theme.options.clockOffset[1] + (clockDrag.active ? clockDrag.translation.y : 0)
        Behavior on y { enabled: !clockDrag.active && !(Theme.shell && Theme.shell.resizing); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        height: home.widgetTop - home.clockTop
        visible: opacity > 0.001 && !home.landscape
        opacity: (1 - home.folderDepth) * home.clockReveal
        DragHandler {
            id: clockDrag
            enabled: home.editing; target: null
            property real lx: 0
            property real ly: 0
            onTranslationChanged: if (active) { lx = translation.x; ly = translation.y }
            onActiveChanged: if (!active && (lx || ly)) {
                const o = Theme.options.clockOffset
                Theme.configure({clockOffset: [Math.round(o[0] + lx), Math.round(o[1] + ly)]})
                lx = 0; ly = 0
            }
        }
        scale: 0.9 + home.arrival * 0.1
        Behavior on opacity { enabled: !home.folder && home.clockReveal >= 1; NumberAnimation { duration: 180 } }
        WeatherTime {
            id: face
            backdrop: Theme.texture
            icon: ""; motion: false
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((hero.height - height - dateLabel.height - 6) / 2)
            text: Qt.formatTime(home.now, "HH:mm")
            font { pixelSize: Math.floor(Math.min(107 * home.unit, hero.height * 0.65, home.width * 0.25)); weight: Font.DemiBold }
            font.letterSpacing: -4.8 * home.unit
            leftPadding: 5; rightPadding: 9
            area: Qt.vector4d((x + hero.x) / home.width, (y + hero.y) / home.height,
                              width / home.width, height / home.height)
            TapHandler { enabled: !home.editing; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: home.shell.openApp("clock", Qt.point(home.width / 2, 90)) }
        }
        HomeLabel {
            id: dateLabel
            anchors.horizontalCenter: parent.horizontalCenter
            y: face.y + face.height - 7
            font.pixelSize: Math.max(13,Math.round(17 * home.unit)); font.weight: Font.Medium
            text: {
                const date = home.now.toLocaleDateString(Theme.locale, Theme.longDate)
                return date.charAt(0).toUpperCase() + date.slice(1)
            }
            TapHandler { onTapped: home.shell.openApp("calendar", Qt.point(home.width / 2, home.widgetTop)) }
        }
    }

    Behavior on position {
        enabled: !turn.active
        SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping + 0.05; epsilon: 0.001 }
    }
    DragHandler {
        id: turn
        target: null; yAxis.enabled: false
        enabled: !home.folder && !home.moving && home.pageCount > 1 && !home.editing
        property real start
        property real speed: 0
        property double sample: 0
        onActiveChanged: {
            if (active) {
                start = home.position
                speed = 0
            } else {
                const projected = home.position - (Date.now() - sample < 100 ? speed : 0)
                home.go(Math.max(home.page - 1, Math.min(home.page + 1, Math.round(projected))))
            }
        }
        onTranslationChanged: if (active) {
            const value = start - translation.x / home.width
            const end = home.pageCount - 1
            home.position = value < 0 ? value * 0.19 : value > end ? end + (value - end) * 0.19 : value
            speed = Math.max(-0.52, Math.min(0.52, centroid.velocity.x * 0.00042))
            sample = Date.now()
        }
    }
    DragHandler {
        id: pull
        target: null; xAxis.enabled: false
        enabled: !home.folder && !home.editing
        property real distance: 0
        onActiveChanged: {
            if (active) distance = 0
            else if (distance > 72 && home.enabled) home.shell.showPanel("search")
            else if (distance < -60 && home.enabled) home.shell.showPanel("drawer")
        }
        onTranslationChanged: if (active) distance = translation.y
    }
    TapHandler {
        enabled: !home.editing && !home.folder
        onLongPressed: Qt.callLater(function() { if (!home.editing) home.edit("") })
        // Double tap on empty space (not an icon, widget or the search pill) turns the screen off.
        property double last: 0
        property point lastAt
        onTapped: point => {
            const p = point.position
            const now = Date.now()
            const second = now - last < 400 && Math.abs(p.x - lastAt.x) < 56 && Math.abs(p.y - lastAt.y) < 56
            last = second ? 0 : now; lastAt = p
            if (!second || home.moving) return
            const widgets = !home.landscape && home.page === 0 && !Theme.options.widgetOff && p.y >= home.widgetTop && p.y < home.iconTop
            const onIcon = home.findIcon((app, r) => p.x >= r.x - 8 && p.x <= r.x + r.width + 8 && p.y >= r.y - 8 && p.y <= r.y + r.height + (Theme.options.showIconLabels ? 26 : 8))
            if (p.y > home.gridEnd || widgets || onIcon) return
            home.shell.sleepNow()
        }
    }
    PinchHandler {
        target: null
        onUpdated: {
            if (!active) return
            if (activeScale > 1.2) home.shell.badges = ({})
            else if (activeScale < 0.78 && !home.editing) home.edit("")
        }
    }
    Repeater {
        id: pages
        model: home.pageCount
        Loader {
            id: sheet
            required property int index
            readonly property real delta: index - home.position
            width: home.width; height: home.gridEnd - home.widgetTop
            x: Math.round(delta * (width + 14) * (turning === "cube" ? 0.93 : turning === "turnstile" ? 0.35 : 1)); y: home.widgetTop
            // Cómo gira la página según el estilo.
            readonly property string turning: Motion.reduced ? "slide" : Motion.style === "desktop" ? "cube"
                : Motion.style === "cards" ? "turnstile" : "depth"
            transform: Rotation {
                origin.x: sheet.turning === "cube" ? (sheet.delta > 0 ? 0 : sheet.width) : sheet.turning === "turnstile" ? 0 : sheet.width / 2
                origin.y: sheet.height / 2
                axis { x: 0; y: 1; z: 0 }
                angle: Math.max(-1, Math.min(1, sheet.delta)) * (sheet.turning === "cube" ? 78 : sheet.turning === "turnstile" ? -86 : sheet.turning === "depth" ? 34 * Motion.amount : 0)
            }
            active: Math.abs(delta) < 1.4
            visible: Math.abs(delta) < 1 && home.folderDepth < 1
            opacity: (1 - 0.45 * Math.abs(delta)) * (1 - home.folderDepth)
            scale: 1 - 0.14 * Math.abs(delta) * Motion.amount - 0.14 * home.folderDepth
            enabled: !turn.active
            sourceComponent: Item {
                readonly property alias icons: tiles
                readonly property int start: sheet.index ? home.firstCount + (sheet.index-1) * home.laterCount : 0
                readonly property int rows: sheet.index ? home.otherRows : home.rows
                readonly property real firstY: sheet.index ? 0 : home.iconTop - home.widgetTop
                readonly property real cell: Math.max(1, (height - firstY) / rows)
                Loader {
                    id: widgetsBox
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: home.trayWidth; height: home.widgetHeight
                    active: sheet.index === 0 && !home.landscape && !Theme.options.widgetOff
                    sourceComponent: HomeWidgets { shell: home.shell }
                    anchors.horizontalCenterOffset: Theme.options.widgetOffset[0] + (widgetDrag.active ? widgetDrag.translation.x : 0)
                    y: Theme.options.widgetOffset[1] + (widgetDrag.active ? widgetDrag.translation.y : 0)
                    enabled: !home.editing
                    readonly property real arrive: sheet.index === 0 ? Motion.back(home.widgetReveal, 2) : 1
                    scale: sheet.index === 0 ? 1 - 0.45 * (1 - arrive) * Motion.amount : 1
                    opacity: sheet.index === 0 ? Math.min(1, home.widgetReveal * 2) : 1
                    DragHandler {
                        id: widgetDrag
                        enabled: home.editing; target: null
                        property real lx: 0
                        property real ly: 0
                        onTranslationChanged: if (active) { lx = translation.x; ly = translation.y }
                        onActiveChanged: if (!active && (lx || ly)) {
                            const o = Theme.options.widgetOffset
                            Theme.configure({widgetOffset: [Math.round(o[0] + lx), Math.round(o[1] + ly)]})
                            lx = 0; ly = 0
                        }
                    }
                    // Los widgets viajan a otra velocidad que los íconos: paralaje.
                    transform: [
                        Translate { x: sheet.delta * 120 * Motion.amount; y: (1 - widgetsBox.arrive) * -160 * Motion.amount },
                        Rotation {
                            origin.x: home.trayWidth / 2; origin.y: 0
                            axis { x: 1; y: 0; z: 0 }
                            angle: (1 - Math.min(1, home.widgetReveal)) * 55 * Motion.amount
                        }
                    ]
                }
                Repeater {
                    id: tiles
                    model: home.entries.slice(parent.start, parent.start + parent.rows * home.columns)
                    Icon {
                        required property var modelData
                        required property int index
                        readonly property real row: Math.floor(index / home.columns)
                        x: Math.round((parent.width - home.contentWidth) / 2 + (index % home.columns) * home.cellWidth)
                        y: Math.round(parent.firstY + row * parent.cell + Math.max(0, (parent.cell - size - (named ? 22 : 0)) / 2))
                        width: home.cellWidth; height: Math.min(parent.cell, home.rowSpace + 20)
                        app: modelData
                        // The wave climbs from the bottom row to the top (widgets land last), with a tiny lag per column.
                        order: Math.round((parent.rows - 1 - row) * 3 + ((home.columns - 1) / 2 - Math.abs(index % home.columns - (home.columns - 1) / 2)) * 4)
                    }
                }
            }
        }
    }
    GlassCard {
        id: pager
        opacity: 1 - home.folderDepth
        source: Theme.texture
        anchors.horizontalCenter: parent.horizontalCenter
        y: dock.y - height - 11
        height: 33; width: Math.min(home.width - 34, content.width + 30)
        radius: height / 2; highlight: 0.6; shadow: false; tint: "#55000000"; tintEnd: "#75000000"
        interactive: true
        Accessible.name: home.editing ? Theme.tr("Página siguiente") : Theme.tr("Todas las apps")
        onClicked: if (home.editing) home.go((home.page + 1) % home.pageCount); else home.shell.showPanel("drawer")
        Row {
            id: content
            anchors.centerIn: parent; spacing: 8
            Glyph { anchors.verticalCenter: parent.verticalCenter; width: 15; symbol: "squares-four"; visible: !home.editing }
            Label {
                font.pixelSize: 12; font.weight: Font.DemiBold
                text: home.editing ? Theme.tr("Página ") + (home.page + 1) : Theme.tr("Todas las apps")
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: home.pageCount > 1; width: 1; height: 12; color: "#60ffffff"
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter; spacing: 4
                visible: home.pageCount > 1
                Repeater {
                    model: Math.min(home.pageCount, 6)
                    Rectangle {
                        required property int index
                        readonly property int n: index + Math.min(Math.max(0, home.page - 2), Math.max(0,home.pageCount - 6))
                        readonly property real fill: Math.max(0, 1 - Math.abs(home.position - n))
                        // Indicador líquido: el punto activo se estira y engorda entre páginas.
                        width: 5 + fill * 17; height: 5 + fill * 3; radius: height / 2; color: fill > 0.5 ? Theme.accent : "white"; opacity: 0.46 + fill * 0.54
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    }
                }
            }
        }
    }
    DockSurface {
        source: Theme.texture
        id: dock
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property real reveal: Math.max(0, Math.min(1, (home.arrival - 0.3) / 0.5))
        opacity: (1 - home.folderDepth) * reveal
        y: parent.height - height - 34 + (1 - Motion.back(reveal, 2.4)) * Motion.dist(170); width: Math.min(parent.width - 26, 500 * home.big)
        height: Math.max(66, Math.min(93, 88 * home.unit), Math.min(home.pixels + 18, (width - 4) / 4))
        Row {
            anchors.centerIn: parent
            Repeater {
                id: pinned
                model: home.ordered.slice(-4)
                Icon {
                    required property var modelData
                    app: modelData; named: false
                    width: (dock.width - 18) / 4
                    height: dock.height - 10
                    y: (height - size) / 2
                }
            }
        }
    }
    Loader {
        id: editor
        active: home.editing || opacity > 0
        opacity: home.editing ? 1 : 0
        visible: opacity > 0
        enabled: home.editing
        y: 38 - (1-opacity)*24; width: home.width; height: home.widgetTop - 42
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        sourceComponent: Item {
            Row {
                x: home.gutter; spacing: 8
                GlassButton {
                    source: Theme.texture; tint: "#81000000"; highlight: 0.68
                    width: 44; height: 44; symbol: "sliders-horizontal"
                    Accessible.name: Theme.tr("Más ajustes")
                    onClicked: home.shell.openApp("settings", null, {style:true})
                }
                GlassButton {
                    source: Theme.texture; tint: "#81000000"; highlight: 0.68
                    width: 44; height: 44; symbol: Theme.options.showIconLabels ? "text-t" : "eye-slash"
                    Accessible.name: Theme.tr("Mostrar nombres")
                    onClicked: Theme.configure({showIconLabels:!Theme.options.showIconLabels})
                }
            }
            GlassButton {
                anchors.right: parent.right; anchors.rightMargin: home.gutter
                width: 85; height: 44; label: Theme.tr("Listo"); selected: true; accent: "white"
                onClicked: home.closeTools()
            }
            HomeLabel {
                y: 48; x: 8; width: parent.width - 16; font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                text: home.picked ? Theme.tr("Tocá un icono o un espacio vacío") : Theme.tr("Arrastrá iconos, el reloj y el widget a donde quieras")
            }
        }
    }
    // Android-style customisation sheet: appears on long press, tabs for widgets / wallpapers / icons.
    property string tab: ""
    readonly property var wallpapers: [["Ondas",""],["Lago","assets/wallpapers/lago.jpg"]]
    GlassCard {
        id: sheetCard
        source: Theme.texture
        tint: "#b4141418"; tintEnd: "#cc0c0c0f"; highlight: 0.5; radius: 30
        x: (home.width - width) / 2; width: home.trayWidth
        readonly property real body: home.tab === "icons" ? 206 : home.tab ? 150 : 0
        height: 74 + body
        Behavior on height { enabled: !(Theme.shell && Theme.shell.resizing); NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        y: home.height - height - 24 + (home.editing ? 0 : height + 40)
        Behavior on y { enabled: !(Theme.shell && Theme.shell.resizing); NumberAnimation { duration: Motion.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot } }
        visible: y < home.height
        enabled: home.editing
        z: 20
        Row {
            x: 14; y: 14; spacing: 8
            Repeater {
                model: [["widgets","Widgets","squares-four"],["wall","Fondos","image"],["icons","Iconos","gear-six"]]
                GlassButton {
                    required property var modelData
                    width: (sheetCard.width - 44) / 3; height: 46
                    source: Theme.texture; tint: "#40000000"; highlight: 0.5
                    label: modelData[1]; symbol: modelData[2]; fontSize: 14
                    selected: home.tab === modelData[0]
                    onClicked: home.tab = home.tab === modelData[0] ? "" : modelData[0]
                }
            }
        }
        Item {
            id: pane
            x: 14; y: 70; width: parent.width - 28; height: sheetCard.body - 8
            opacity: home.tab ? 1 : 0; clip: true
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Column {
                visible: home.tab === "widgets"; width: parent.width; spacing: 8
                Segments {
                    width: parent.width; height: 44; source: Theme.texture; tint: "#60000000"
                    options: ["Clima","Tareas","Música"]
                    selected: Theme.options.exchange ? -1 : Theme.options.widget
                    onPicked: i => Theme.configure({widget:i, exchange:0, widgetOff:false})
                }
                Row {
                    width: parent.width; spacing: 8
                    GlassButton {
                        width: (parent.width - 8) / 2; height: 44; source: Theme.texture; tint: "#60000000"; fontSize: 13
                        symbol: Theme.options.widgetOff ? "plus" : "trash"
                        label: Theme.options.widgetOff ? Theme.tr("Agregar widget") : Theme.tr("Quitar widget")
                        onClicked: Theme.configure({widgetOff: !Theme.options.widgetOff})
                    }
                    GlassButton {
                        width: (parent.width - 8) / 2; height: 44; source: Theme.texture; tint: "#60000000"; fontSize: 13
                        symbol: "arrow-counter-clockwise"; label: Theme.tr("Reiniciar posición")
                        onClicked: Theme.configure({clockOffset:[0,0], widgetOffset:[0,0]})
                    }
                }
                Label { width: parent.width; font.pixelSize: 12; color: Theme.secondary; horizontalAlignment: Text.AlignHCenter
                        text: Theme.tr("Arrastrá el reloj y el widget para moverlos") }
            }
            ListView {
                visible: home.tab === "wall"; anchors.fill: parent
                orientation: ListView.Horizontal; spacing: 10; clip: true
                model: home.wallpapers
                delegate: Item {
                    id: wp
                    required property var modelData
                    required property int index
                    readonly property string url: index ? Qt.resolvedUrl(modelData[1]).toString() : ""
                    readonly property bool chosen: (Theme.options.wallpaper || "") === url
                    width: 78; height: ListView.view.height
                    Rectangle {
                        anchors.fill: parent; radius: 16; color: "#22ffffff"
                        border.width: wp.chosen ? 3 : 0; border.color: Theme.accent
                        clip: true
                        Image {
                            anchors.fill: parent; anchors.margins: wp.chosen ? 3 : 0
                            source: wp.index ? wp.modelData[1] : "wallpaper.jpg"
                            sourceSize: Qt.size(160, 240); fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    Label { anchors.bottom: parent.bottom; anchors.bottomMargin: 6; anchors.horizontalCenter: parent.horizontalCenter
                            text: Theme.tr(wp.modelData[0]); font.pixelSize: 11; font.weight: Font.DemiBold; style: Text.Raised; styleColor: "#a0000000" }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: Theme.configure({wallpaper: wp.url, adaptive: false}) }
                }
            }
            Column {
                visible: home.tab === "icons"; width: parent.width; spacing: 8
                Segments {
                    width: parent.width; height: 44; source: Theme.texture; tint: "#60000000"
                    options: ["Color","Cristal","Noche","Transp.","Oscuro"]; selected: Theme.options.iconStyle
                    onPicked: i => Theme.configure({iconStyle:i})
                }
                Row {
                    width: parent.width; spacing: 8
                    Segments {
                        width: (parent.width - 8) * 0.74; height: 44; source: Theme.texture; tint: "#60000000"
                        options: ["Pequeños","Medianos","Grandes"]
                        selected: Theme.options.iconPixels ? -1 : Theme.options.iconSize
                        onPicked: i => Theme.configure({iconSize:i, iconPixels:0})
                    }
                    GlassButton {
                        width: (parent.width - 8) * 0.26; height: 44; source: Theme.texture; tint: "#60000000"
                        symbol: Theme.options.showIconLabels ? "text-t" : "eye-slash"
                        onClicked: Theme.configure({showIconLabels:!Theme.options.showIconLabels})
                    }
                }
                Row {
                    width: parent.width; spacing: 8
                    GlassButton {
                        width: (parent.width - 16) / 3; height: 40; source: Theme.texture; tint: "#60000000"; fontSize: 12
                        symbol: "folders"; label: Theme.options.folders ? Theme.tr("Separar") : Theme.tr("Agrupar")
                        onClicked: { home.picked = ""; Theme.configure({folders:!Theme.options.folders}) }
                    }
                    GlassButton {
                        width: (parent.width - 16) / 3; height: 40; source: Theme.texture; tint: "#60000000"; fontSize: 12
                        symbol: "circle"; label: Theme.options.roundIcons ? Theme.tr("Cuadrados") : Theme.tr("Redondos")
                        onClicked: Theme.configure({roundIcons:!Theme.options.roundIcons})
                    }
                    GlassButton {
                        width: (parent.width - 16) / 3; height: 40; source: Theme.texture; tint: "#60000000"; fontSize: 12
                        symbol: "arrow-counter-clockwise"; label: Theme.tr("Reiniciar")
                        onClicked: { home.picked = ""; Theme.configure({homeOrder:[], slots:{}}) }
                    }
                }
                Row {
                    spacing: 8; height: 40; visible: home.hiddenList.length > 0
                    Label { anchors.verticalCenter: parent.verticalCenter; text: Theme.tr("Quitadas:"); font.pixelSize: 12; color: Theme.secondary }
                    Repeater {
                        model: home.hiddenList
                        SquircleIcon {
                            required property var modelData
                            source: Theme.texture; app: modelData; width: 38; interactive: true
                            onClicked: home.restore(modelData.key)
                        }
                    }
                }
            }
        }
    }
    Loader {
        active: !!home.moving
        x: home.finger.x - width / 2; y: home.finger.y - height * 0.68
        width: Math.min(96 * home.big, home.pixels * 1.12); height: width
        sourceComponent: Item {
            id: lifted
            property real up: 0
            NumberAnimation on up { from: 0; to: 1; duration: Motion.ms(260); easing.type: Easing.OutBack; easing.overshoot: 3 }
            Rectangle {
                anchors.centerIn: parent; anchors.verticalCenterOffset: 22 * lifted.up
                width: parent.width * 0.94; height: width; radius: width * 0.3; color: "black"; opacity: 0.35 * lifted.up
            }
            SquircleIcon {
                width: parent.width; source: Theme.texture; app: Catalog.find(home.moving) || Catalog.find("settings")
                scale: 1 + 0.18 * lifted.up; rotation: -5 * lifted.up
            }
        }
    }
    Item {
        id: folderOverlay
        anchors.fill: parent
        readonly property bool shown: !!home.folder
        visible: home.folderDepth > 0.001
        enabled: shown
        opacity: Math.min(1, home.folderDepth * 2.2)
        Rectangle { anchors.fill: parent; color: "#72000000" }
        MouseArea { anchors.fill: parent; onClicked: home.folder = null }
        GlassCard {
            id: folderPanel
            source: Theme.texture
            width: Math.min(parent.width - 44, 480)
            height: Math.min(home.height - 96, folderGrid.implicitHeight + 90)
            anchors.centerIn: parent; tint: "#78000000"; tintEnd: "#a5000000"; radius: 34; highlight: 0.7
            // El cristal parte del tamaño del ícono tocado y crece hasta el centro.
            readonly property real grow: folderOverlay.shown ? Motion.back(home.folderDepth, 1.5) : home.folderDepth
            readonly property real seed: home.pixels / Math.max(1, width)
            transform: [
                Scale {
                    origin.x: folderPanel.width / 2; origin.y: folderPanel.height / 2
                    xScale: folderPanel.seed + (1 - folderPanel.seed) * folderPanel.grow
                    yScale: home.pixels / Math.max(1, folderPanel.height) * (1 - folderPanel.grow) + folderPanel.grow
                },
                Translate {
                    x: (home.folderOrigin.x - folderOverlay.width / 2) * (1 - folderPanel.grow)
                    y: (home.folderOrigin.y - folderOverlay.height / 2) * (1 - folderPanel.grow)
                }
            ]
            Label {
                y: 22; anchors.horizontalCenter: parent.horizontalCenter
                text: home.lastFolder ? home.lastFolder.name : ""; font.pixelSize: 21; font.weight: Font.DemiBold
            }
            Flickable {
                anchors.fill: parent; anchors.topMargin: 70; anchors.bottomMargin: 13
                clip: true; contentHeight: folderGrid.implicitHeight
                Grid {
                    id: folderGrid
                    anchors.horizontalCenter: parent.horizontalCenter; columns: 3
                    Repeater {
                        model: home.lastFolder ? home.lastFolder.children : []
                        Icon {
                            id: folderItem
                            required property var modelData
                            required property int index
                            Appear { id: fan; index: folderItem.index; armed: folderOverlay.shown; distance: 70; step: 45 }
                            lift: fan.offset
                            app: modelData; width: Math.floor((folderPanel.width - 26) / 3)
                            height: Math.min(home.pixels, width - 12) + (named ? 34 : 15)
                        }
                    }
                }
            }
        }
    }
}
