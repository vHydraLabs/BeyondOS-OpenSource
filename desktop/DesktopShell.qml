import QtQuick
import "../BeyondUI"
import "../apps/Catalog.js" as Catalog
import ".."

// Barra de tareas flotante, menú Inicio y paneles del escritorio.
Item {
    id: desk
    required property var shell
    required property Item stage
    readonly property bool startOpen: shell.panel === "search" || shell.panel === "drawer"
    readonly property bool noticesOpen: shell.panel === "notices"
    readonly property bool tasksOpen: shell.panel === "tasks"
    readonly property bool quickOpen: shell.cc > 0.01
    // null = todavía sin elegir: se fijan los primeros programas instalados.
    property var saved: Theme.load("taskbarPins", null)
    readonly property var pins: saved || stage.programs.slice(0, 5).map(p => p.id).concat(["clock", "weather", "settings"])
    property string menuKey: ""
    property string query: ""
    function appFor(key) { return shell.desktopApps.indexOf(key) >= 0 ? Catalog.find(key) : stage.programs.find(p => p.id === key) || null }

    // Fijados primero y después las ventanas abiertas que no están fijadas.
    property var entries: []
    function rebuild() {
        const list = pins.filter(key => appFor(key)).map(key => ({key: key, index: -1}))
        for (let i = 0; i < shell.tasks.count; ++i) {
            const task = shell.tasks.get(i)
            const frame = stage.frames.itemAt(i)
            const key = frame && frame.program ? frame.program.id : task.appKey
            const found = list.find(item => item.key === key && item.index < 0)
            if (found) found.index = i
            else list.push({key: key, index: i})
        }
        entries = list
    }
    onPinsChanged: rebuild()
    // Los programas que pidieron quedar anclados se anclan una sola vez: después se pueden quitar.
    property var offered: Theme.load("pinsOffered", [])
    Connections { target: desk.stage; function onProgramsChanged() { desk.pinRequested(); desk.rebuild() } }
    function pinRequested() {
        const fresh = stage.programs.filter(p => p.pin && offered.indexOf(p.id) < 0).map(p => p.id)
        if (!fresh.length) return
        const next = pins.concat(fresh.filter(id => pins.indexOf(id) < 0))
        if (Theme.save("taskbarPins", next)) saved = next
        offered = offered.concat(fresh)
        Theme.save("pinsOffered", offered)
    }
    Component.onCompleted: { pinRequested(); rebuild() }
    Connections { target: desk.shell.tasks; function onCountChanged() { Qt.callLater(desk.rebuild) } }
    // El programa dice quién es (appId) un instante después de abrir su ventana.
    Timer { interval: 1000; repeat: true; running: desk.shell.tasks.count > 0; onTriggered: {
        const before = JSON.stringify(desk.entries), old = desk.entries
        desk.rebuild()
        if (JSON.stringify(desk.entries) === before) desk.entries = old
    } }

    function togglePin(key) {
        const next = pins.indexOf(key) >= 0 ? pins.filter(k => k !== key) : pins.concat([key])
        if (Theme.save("taskbarPins", next)) saved = next
    }
    function press(entry) {
        menuKey = ""
        shell.dismissFlyouts()
        if (entry.index < 0) { launch(appFor(entry.key)); return }
        const frame = stage.frames.itemAt(entry.index)
        if (shell.current === entry.index && frame && !frame.minimized) stage.minimizeCurrent()
        else shell.activate(entry.index)
    }
    function toggle(name) {
        menuKey = ""
        const open = shell.panel === name
        shell.dismissFlyouts()
        if (!open) shell.showPanel(name)
    }
    function toggleQuick() {
        const open = shell.cc > 0.5
        shell.dismissFlyouts()
        if (!open) shell.openCC(true)
    }
    function launch(item) {
        shell.dismissFlyouts()
        if (!item) return
        if (item.key) shell.openApp(item.key)
        else shell.launchExternal(item, Qt.point(width / 2, height / 2))
    }

    GlassTexture { id: blur; scene: desk.shell.scene; reduction: 2.5 }
    readonly property bool anyOpen: startOpen || noticesOpen || tasksOpen || quickOpen
    onAnyOpenChanged: if (anyOpen) blur.refresh()
    onStartOpenChanged: {
        query = ""
        search.text = ""
        if (startOpen) Qt.callLater(function() { search.input.forceActiveFocus() })
    }

    component Flyout: Item {
        id: flyout
        property bool open: false
        default property alias content: card.data
        property real reveal: open ? 1 : 0
        Behavior on reveal { enabled: !Motion.off; NumberAnimation { duration: Motion.ms(flyout.open ? 340 : 200); easing.type: Easing.BezierSpline; easing.bezierCurve: flyout.open ? Motion.overshoot : Motion.accelerate } }
        visible: reveal > 0.001
        enabled: open
        opacity: Math.min(1, reveal * 1.6)
        transform: Translate { y: (1 - flyout.reveal) * 60 }
        GlassCard {
            id: card
            anchors.fill: parent
            source: blur
            sampleArea: Qt.vector4d(flyout.x / desk.width, flyout.y / desk.height, flyout.width / desk.width, flyout.height / desk.height)
            radius: 36; tint: "#c2141418"
            MouseArea { anchors.fill: parent; z: -1 }
        }
    }
    component Hit: Rectangle {
        id: hit
        signal clicked()
        signal menu()
        property bool on: false
        radius: 22
        color: area.pressed ? "#14ffffff" : area.containsMouse ? "#24ffffff" : on ? "#1affffff" : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: area
            anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? hit.menu() : hit.clicked()
        }
    }

    // ---------- Vista de tareas ----------
    Item {
        anchors.fill: parent
        visible: desk.tasksOpen
        Rectangle { anchors.fill: parent; color: "#a6000000" }
        MouseArea { anchors.fill: parent; onClicked: desk.shell.dismissFlyouts() }
        Label {
            anchors.centerIn: parent; visible: !desk.shell.tasks.count
            color: "white"; text: Theme.tr("Sin apps abiertas")
        }
        Flow {
            id: cards
            width: Math.min(parent.width - 80, Math.max(1, Math.min(4, desk.shell.tasks.count)) * 296)
            anchors.centerIn: parent; spacing: 16
            Repeater {
                model: desk.tasksOpen ? desk.shell.tasks : null
                Hit {
                    id: card
                    required property int index
                    required property string appKey
                    required property string title
                    required property string fileName
                    readonly property var program: frame ? frame.program : null
                    readonly property var frame: desk.stage.frames.itemAt(index)
                    width: 280; height: 220; radius: 28; color: "#e6202024"
                    border.color: desk.shell.current === index ? Theme.accent : "#33ffffff"
                    onClicked: { desk.shell.dismissFlyouts(); desk.shell.activate(index) }
                    Label { x: 16; height: 42; width: parent.width - 60; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold; text: card.frame ? card.frame.heading : "" }
                    ShaderEffectSource {
                        id: preview
                        readonly property real fit: sourceItem ? Math.min(256 / Math.max(1, sourceItem.width), 164 / Math.max(1, sourceItem.height)) : 0
                        anchors.horizontalCenter: parent.horizontalCenter; y: 44
                        sourceItem: card.frame && ["whatsapp", "camera", "scan", "settings"].indexOf(card.appKey) < 0 ? card.frame.view : null
                        width: sourceItem ? sourceItem.width * fit : 0; height: sourceItem ? sourceItem.height * fit : 0
                        live: false
                        onSourceItemChanged: if (sourceItem) scheduleUpdate()
                    }
                    ProgramIcon {
                        visible: !preview.sourceItem
                        x: (parent.width - width) / 2; y: 84; width: 72; app: card.program || Catalog.find("settings")
                    }
                    Hit {
                        anchors.right: parent.right; anchors.rightMargin: 6; y: 5; width: 32; height: 32
                        onClicked: desk.shell.closeApp(card.index)
                        Glyph { anchors.centerIn: parent; width: 14; symbol: "x"; ink: "white" }
                    }
                }
            }
        }
    }

    // ---------- Menú Inicio ----------
    Flyout {
        id: start
        open: desk.startOpen
        width: Math.min(640, desk.width - 32); height: Math.min(640, desk.height - 108)
        x: (desk.width - width) / 2; y: desk.height - 84 - height
        readonly property var everything: desk.stage.programs.filter(p => p.start !== false).concat(desk.stage.own)
            .sort((a, b) => a.name.localeCompare(b.name))
        readonly property var results: desk.query ? everything.filter(a => Theme.fold(a.name + " " + (a.key || "")).includes(desk.query)) : everything

        GlassField {
            id: search
            x: 24; y: 22; width: parent.width - 48
            symbol: "magnifying-glass"; hint: Theme.tr("Buscar apps")
            tint: "#4a000000"
            onTextChanged: desk.query = Theme.fold(text)
            onAccepted: if (start.results.length) desk.launch(start.results[0])
        }
        Label {
            x: 30; y: 86; color: "white"; font.weight: Font.DemiBold; font.pixelSize: 14
            text: !desk.query ? Theme.tr(desk.stage.programs.length ? "Todas las apps" : "Sin programas de Linux") : start.results.length ? Theme.tr("Resultados") : Theme.tr("Sin coincidencias")
        }
        GridView {
            id: grid
            x: 24; y: 118; width: parent.width - 48; height: parent.height - y - 74
            clip: true; model: start.results
            cellWidth: width / Math.max(3, Math.floor(width / 98)); cellHeight: 96
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: tile
                required property var modelData
                width: grid.cellWidth; height: grid.cellHeight
                Hit {
                    anchors.fill: parent; anchors.margins: 3
                    onClicked: desk.launch(tile.modelData)
                    onMenu: desk.menuKey = tile.modelData.key || tile.modelData.id
                }
                ProgramIcon { y: 10; width: 48; anchors.horizontalCenter: parent.horizontalCenter; app: tile.modelData; now: desk.shell.clock.now }
                Label {
                    y: 66; x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter
                    color: "white"; font.pixelSize: 12; text: Theme.tr(tile.modelData.name)
                }
            }
        }
        Rectangle { x: 0; y: parent.height - 64; width: parent.width; height: 1; color: "#1fffffff" }
        Row {
            x: 24; y: parent.height - 52; spacing: 10
            BeyondLogo { size: 40 }
            Label { height: 40; color: "white"; font.weight: Font.DemiBold; text: "BeyondOS" }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 20; y: parent.height - 52; spacing: 4
            Hit {
                width: 40; height: 40
                onClicked: { desk.shell.dismissFlyouts(); desk.shell.lockNow() }
                Glyph { anchors.centerIn: parent; width: 19; symbol: "lock-simple"; ink: "white" }
            }
            Hit {
                width: 40; height: 40
                onClicked: { desk.shell.dismissFlyouts(); desk.shell.suspend() }
                Glyph { anchors.centerIn: parent; width: 19; symbol: "moon"; ink: "white" }
            }
            GlassButton {
                height: 40; label: Theme.tr("Apagar (mantén)"); fontSize: 12; ink: Theme.danger
                onHeld: { desk.shell.dismissFlyouts(); desk.shell.powerOff() }
            }
        }
    }

    // ---------- Ajustes rápidos ----------
    Flyout {
        id: quick
        open: desk.shell.cc > 0.5
        width: 372; height: quickColumn.implicitHeight + 40
        x: Math.max(12, desk.dockRight - width); y: desk.height - 84 - height
        Column {
            id: quickColumn
            x: 20; y: 20; width: parent.width - 40; spacing: 14
            Grid {
                columns: 3; spacing: 10
                Repeater {
                    model: [["wifi", "Wi-Fi", "wifi-high"], ["bluetooth", "Bluetooth", "bluetooth"], ["saver", "Ahorro", "leaf"],
                            ["net", "Redes", "globe"], ["lock", "Bloquear", "lock-simple"]]
                    Column {
                        id: control
                        required property var modelData
                        readonly property string key: modelData[0]
                        width: (quickColumn.width - 20) / 3; spacing: 5
                        GlassButton {
                            width: parent.width; height: 48; radius: 24
                            symbol: control.modelData[2]; iconSize: 21
                            enabled: control.key === "wifi" || control.key === "net" ? !!desk.shell.sys.hasWifi
                                : control.key === "bluetooth" ? !!desk.shell.sys.hasBluetooth : true
                            selected: !!desk.shell.sys[control.key] || control.key === "saver" && Theme.profile === "economy"
                            onClicked: {
                                if (control.key === "lock") { desk.shell.dismissFlyouts(); desk.shell.lockNow() }
                                else if (control.key === "net") { desk.shell.dismissFlyouts(); desk.shell.wifiOpen = true }
                                else desk.shell.flip(control.key)
                            }
                        }
                        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: "white"; font.pixelSize: 11; text: Theme.tr(control.modelData[1]) }
                    }
                }
            }
            ControlsSlider {
                width: parent.width
                label: Theme.tr("Brillo"); symbol: "sun"; minimum: 0.05; value: desk.shell.sys.light
                onMoved: amount => desk.shell.setLevel("light", amount)
            }
            ControlsSlider {
                width: parent.width
                label: Theme.tr("Volumen"); symbol: "speaker-high"; value: desk.shell.sys.volume
                onMoved: amount => desk.shell.setLevel("volume", amount)
            }
        }
    }

    // ---------- Avisos y calendario ----------
    Flyout {
        id: notices
        open: desk.noticesOpen
        width: 372; height: Math.min(720, desk.height - 108)
        x: Math.max(12, desk.dockRight - width); y: desk.height - 84 - height
        Loader {
            x: 8; y: 8; width: parent.width - 16; height: parent.height - month.height - 24
            active: notices.visible
            clip: true
            sourceComponent: NoticeCenter { shell: desk.shell; color: "transparent" }
        }
        Item {
            id: month
            readonly property date today: desk.shell.clock.now
            readonly property int offset: (new Date(today.getFullYear(), today.getMonth(), 1).getDay() + 6) % 7
            readonly property int days: new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate()
            x: 20; width: parent.width - 40; height: 250; y: parent.height - height - 12
            Rectangle { width: parent.width; height: 1; color: "#1fffffff" }
            Label {
                y: 10; height: 28; color: "white"; font.weight: Font.DemiBold
                text: month.today.toLocaleDateString(Theme.locale, "MMMM yyyy")
            }
            Grid {
                y: 46; columns: 7
                Repeater {
                    model: 7
                    Label {
                        required property int index
                        width: month.width / 7; height: 24; horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: 11; color: Theme.secondary
                        text: new Date(2024, 0, 1 + index).toLocaleDateString(Theme.locale, "ddd").slice(0, 2)
                    }
                }
                Repeater {
                    model: month.offset + month.days
                    Item {
                        id: day
                        required property int index
                        readonly property int number: index - month.offset + 1
                        width: month.width / 7; height: 29
                        Rectangle { anchors.centerIn: parent; width: 27; height: 27; radius: 14; color: Theme.accent; visible: day.number === month.today.getDate() }
                        Label {
                            anchors.fill: parent; horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: 12; color: day.number === month.today.getDate() ? "#111721" : "white"
                            text: day.number > 0 ? day.number : ""
                        }
                    }
                }
            }
        }
    }

    // ---------- Barra de tareas flotante ----------
    GlassCard {
        id: taskbar
        width: Math.min(desk.width - 24, bar.implicitWidth + 16); height: 60
        x: Math.round((desk.width - width) / 2)
        y: desk.height - 72
        source: Theme.texture
        sampleArea: Qt.vector4d(x / desk.width, y / desk.height, width / desk.width, height / desk.height)
        radius: height / 2; tint: "#8a101014"
        MouseArea { anchors.fill: parent; z: -1; onClicked: { desk.menuKey = ""; desk.shell.dismissFlyouts() } }

        Row {
            id: bar
            x: 8; y: 8; spacing: 10

            Item {
                id: weather
                height: 44; width: Math.min(190, weatherRow.implicitWidth + 24)
                visible: desk.width >= 1100
                Row {
                    id: weatherRow
                    anchors.centerIn: parent; spacing: 9
                    Glyph { anchors.verticalCenter: parent.verticalCenter; width: 24; symbol: Theme.weatherIcon(desk.shell.wx.code); ink: "white" }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Label { color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold; text: desk.shell.wx.temp !== undefined ? desk.shell.wx.temp + "°" : "—" }
                        Label { color: Theme.secondary; font.pixelSize: 11; width: Math.min(implicitWidth, 130); text: Theme.tr(desk.shell.wx.text || "Clima") }
                    }
                }
            }

            Row {
                id: center
                spacing: 4
                Hit {
                    width: 44; height: 44; on: desk.startOpen
                    onClicked: desk.toggle("search")
                    BeyondLogo { anchors.centerIn: parent; size: 30 }
                }
                Hit {
                    width: 44; height: 44; on: desk.tasksOpen
                    onClicked: desk.toggle("tasks")
                    Glyph { anchors.centerIn: parent; width: 22; symbol: "stack"; ink: "white" }
                }
                ListView {
                    id: dock
                    orientation: ListView.Horizontal; spacing: 4; height: 44
                    width: Math.min(desk.entries.length * 48 - 4, Math.max(48, desk.width - 140 - tray.width - (weather.visible ? weather.width + 10 : 0)))
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    model: desk.entries
                    delegate: Hit {
                        id: slot
                        required property var modelData
                        readonly property bool running: modelData.index >= 0
                        readonly property bool focused: running && desk.shell.current === modelData.index
                        readonly property var app: desk.appFor(modelData.key)
                        width: 44; height: 44; on: focused
                        onClicked: desk.press(modelData)
                        onMenu: desk.menuKey = modelData.key
                        LaunchBar { z: 2; width: 28; y: parent.height - height; anchors.horizontalCenter: parent.horizontalCenter; shell: desk.shell; key: slot.modelData.key }
                        ProgramIcon {
                            visible: !!slot.app
                            x: 6; y: 4; width: 32
                            app: slot.app || Catalog.find("settings"); now: desk.shell.clock.now
                        }
                        Glyph { visible: !slot.app; anchors.centerIn: parent; width: 24; symbol: "monitor"; ink: "white" }
                        Rectangle {
                            visible: slot.running
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                            width: slot.focused ? 18 : 6; height: 3; radius: 1.5
                            color: slot.focused ? Theme.accent : "#b0ffffff"
                            Behavior on width { SpringAnimation { spring: 4; damping: 0.3; epsilon: 0.1 } }
                        }
                        Rectangle {
                            readonly property int count: desk.shell.badges[slot.modelData.key] || 0
                            visible: count > 0 && Theme.options.badges
                            x: parent.width - width; width: Math.max(16, badge.implicitWidth + 8); height: 16; radius: 8; color: "#ff453a"
                            Label { id: badge; anchors.centerIn: parent; color: "white"; font.pixelSize: 10; text: parent.count }
                        }
                    }
                }
            }

        Row {
            id: tray
            spacing: 4
            Hit {
                height: 44; width: status.implicitWidth + 24; on: desk.quickOpen
                onClicked: desk.toggleQuick()
                Row {
                    id: status
                    anchors.centerIn: parent; spacing: 10
                    Glyph { width: 18; symbol: desk.shell.sys.wifi ? "wifi-high" : "globe"; ink: "white" }
                    Glyph { width: 18; symbol: "speaker-high"; ink: "white" }
                    Glyph { width: 18; symbol: "battery-high"; ink: "white"; visible: !!desk.shell.bat }
                }
            }
            Hit {
                height: 44; width: when.implicitWidth + 24; on: desk.noticesOpen
                onClicked: desk.toggle("notices")
                Row {
                    id: when
                    anchors.centerIn: parent; spacing: 8
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Label { anchors.right: parent.right; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold; text: Qt.formatTime(desk.shell.clock.now, "HH:mm") }
                        Label { anchors.right: parent.right; color: Theme.secondary; font.pixelSize: 11; text: desk.shell.clock.now.toLocaleDateString(Theme.locale, "ddd d MMM") }
                    }
                    Rectangle {
                        readonly property int count: desk.shell.alerts.length + desk.shell.inbox.length
                        visible: count > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 19; height: 19; radius: 10; color: Theme.accent
                        Label { anchors.centerIn: parent; font.pixelSize: 10; font.weight: Font.Bold; color: "#111721"; text: Math.min(99, parent.count) }
                    }
                }
            }
        }
        }
    }

    // Borde derecho de la barra: ahí se alinean los paneles.
    readonly property real dockRight: taskbar.x + taskbar.width
    Binding { target: desk.shell; property: "dockRight"; value: desk.dockRight }

    // Menú contextual: fijar y cerrar.
    GlassCard {
        visible: !!desk.menuKey
        width: 220; height: actions.implicitHeight + 12; radius: 24; tint: "#f21c1c20"
        x: (desk.width - width) / 2; y: desk.height - 84 - height
        Column {
            id: actions
            x: 6; y: 6; width: parent.width - 12
            readonly property var running: desk.entries.find(item => item.key === desk.menuKey && item.index >= 0)
            Hit {
                width: parent.width; height: 40
                onClicked: { desk.togglePin(desk.menuKey); desk.menuKey = "" }
                Label {
                    x: 14; height: parent.height; color: "white"; font.pixelSize: 13
                    text: Theme.tr(desk.pins.indexOf(desk.menuKey) >= 0 ? "Desfijar de la barra" : "Fijar en la barra")
                }
            }
            Hit {
                width: parent.width; height: 40; visible: !!actions.running
                onClicked: { desk.shell.closeApp(actions.running.index); desk.menuKey = "" }
                Label { x: 14; height: parent.height; color: Theme.danger; font.pixelSize: 13; text: Theme.tr("Cerrar ventana") }
            }
        }
    }

    Shortcut { sequences: ["Ctrl+Space", "Alt+Space"]; enabled: !desk.shell.locked; onActivated: desk.toggle("search") }
    Shortcut { sequence: "Alt+Tab"; enabled: !desk.shell.locked; onActivated: desk.stage.cycle() }
    Shortcut { sequences: ["Ctrl+W", "Alt+F4"]
        // Ctrl+W dentro de Firefox cierra su pestaña, no la ventana.
        enabled: !desk.shell.locked && desk.shell.current >= 0 && !(desk.shell.tasks.count > desk.shell.current && desk.shell.tasks.get(desk.shell.current).client); onActivated: desk.shell.closeApp(desk.shell.current) }
    Shortcut { sequence: "Meta+D"; enabled: !desk.shell.locked; onActivated: desk.stage.minimizeAll() }
    Shortcut {
        sequence: "Escape"; enabled: desk.anyOpen || !!desk.menuKey
        onActivated: { desk.menuKey = ""; desk.shell.dismissFlyouts() }
    }
}
