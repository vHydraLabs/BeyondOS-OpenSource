import QtQuick
import "../BeyondUI"
import "Catalog.js" as Catalog

AppPage {
    id: page
    title: Theme.tr("App Store"); accent: "#4aa3ff"
    property var flatpaks: []
    property string busy
    property string notice
    property int kind: 0
    readonly property var owned: Theme.options.storeApps
    readonly property var tabs: ["Todas", "Social", "Mensajes", "Música", "Vídeo"]
    readonly property string query: Theme.fold(search.text)
    readonly property var shown: Catalog.storeSorted().filter(app =>
        (kind === 0 || app.category === Catalog.categories[kind - 1]) && Theme.fold(app.name + " " + app.category).includes(query))
    offset: scroll.contentY
    Component.onCompleted: backend.scanStore()
    Connections {
        target: backend
        function onStoreScan(ids) { page.flatpaks = ids }
        function onStoreDone(id, ok, error) { page.busy = ""; page.notice = ok ? "" : error; backend.scanStore() }
    }
    function has(app) { return app.kind === "desktop" ? flatpaks.includes(app.flatpak) : owned.includes(app.key) }
    function toggle(app) {
        if (app.kind === "desktop") {
            busy = app.key; notice = ""
            backend.storeInstall(app.flatpak, has(app))
        } else {
            if (has(app) && Theme.shell.currentKey === app.key) Theme.shell.home()
            Theme.configure({storeApps: has(app) ? owned.filter(k => k !== app.key) : owned.concat([app.key])})
        }
    }
    // Instalación visible: el botón se llena y el ícono aterriza en el inicio.
    property string filling
    property real fill: 0
    property var detail: null
    function acquire(app) {
        if (app.kind === "desktop" || has(app) || Motion.off) { if (!has(app)) Theme.shell.freshApp = app.key; toggle(app); return }
        if (filling) return
        filling = app.key
        install.restart()
    }
    NumberAnimation {
        id: install; target: page; property: "fill"; from: 0; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutCubic
        onFinished: {
            const app = Catalog.find(page.filling)
            page.filling = ""; page.fill = 0
            if (app && !page.has(app)) { Theme.shell.freshApp = app.key; page.toggle(app) }
        }
    }
    function label(app) { return app.kind === "native" ? Theme.tr("Nativa") : app.kind === "desktop" ? Theme.tr("Escritorio") : "Web" }
    Column {
        id: top
        x: 16; width: parent.width - 32; spacing: 10
        GlassField { id: search; width: parent.width; symbol: "magnifying-glass"; hint: Theme.tr("Buscar apps") }
        Segments {
            width: parent.width; options: page.tabs.map(t => Theme.tr(t)); selected: page.kind; accent: page.accent
            onPicked: index => page.kind = index
        }
    }
    ElasticView {
        id: scroll
        anchors { fill: parent; topMargin: top.height + 16 }
        contentHeight: list.implicitHeight + 36
        Column {
            id: list
            x: 16; width: parent.width - 32; spacing: 10
            Label {
                width: parent.width; visible: !!page.notice; text: page.notice; color: Theme.danger
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Repeater {
                model: page.shown
                Column {
                    id: entry
                    required property var modelData
                    required property int index
                    width: list.width; spacing: 8
                    Label {
                        visible: entry.index === 0 || page.shown[entry.index - 1].category !== entry.modelData.category
                        text: Theme.tr(entry.modelData.category); font.pixelSize: 20; font.weight: Font.DemiBold
                        topPadding: entry.index === 0 ? 0 : 10; height: visible ? implicitHeight + 4 : 0
                    }
                    GlassCard {
                    id: card
                    readonly property var modelData: entry.modelData
                    readonly property bool installed: page.has(modelData)
                    readonly property bool working: page.busy === modelData.key
                    width: entry.width; radius: 24
                    height: Math.max(96, texts.implicitHeight + 40)
                    TapHandler { onTapped: { page.detail = card.modelData; about.show(card) } }
                    Appear { id: enter; index: Math.min(entry.index, 8); step: 50; distance: 100; duration: 560 }
                    opacity: enter.opacity
                    transform: Translate { y: enter.offset }
                    SquircleIcon {
                        id: icon
                        x: 14; anchors.verticalCenter: parent.verticalCenter; width: 58
                        app: card.modelData
                    }
                    Column {
                        id: texts
                        x: 86; y: 20; width: parent.width - 86 - 14; spacing: 4
                        Row {
                            spacing: 8
                            Label { text: card.modelData.name; font.pixelSize: 17; font.weight: Font.DemiBold }
                            Label {
                                text: Theme.tr(page.label(card.modelData)); font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter
                                color: card.modelData.kind === "native" ? "#5be08a" : card.modelData.kind === "desktop" ? page.accent : "#ffb36b"
                            }
                        }
                        Label {
                            width: parent.width; text: Theme.tr(card.modelData.blurb); font.pixelSize: 13; color: Theme.secondary
                            wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                        Row {
                            spacing: 8; topPadding: 6
                            GlassButton {
                                height: 36; fontSize: 14; selected: !card.installed; accent: page.accent; enabled: !card.working
                                label: card.working || page.filling === card.modelData.key ? Theme.tr("Espera…") : card.installed ? Theme.tr("Quitar") : Theme.tr("Obtener")
                                onClicked: card.installed ? page.toggle(card.modelData) : page.acquire(card.modelData)
                            }
                            GlassButton {
                                height: 36; fontSize: 14; label: Theme.tr("Abrir")
                                visible: card.installed && card.modelData.kind !== "desktop"
                                onClicked: Theme.shell.openApp(card.modelData.key)
                            }
                        }
                    }
                    }
                }
            }
            Label {
                width: parent.width; visible: !page.shown.length; text: Theme.tr("Sin resultados"); color: Theme.secondary
                horizontalAlignment: Text.AlignHCenter
            }
            Label {
                width: parent.width; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: Theme.tr("Orden de preferencia: nativa, cliente de escritorio oficial y, solo si no hay otra opción, web. Los clientes de escritorio se instalan desde Flathub y solo funcionan en Linux.")
            }
        }
    }
    // Detalle: la tarjeta crece hasta ser la ficha de la app.
    sheets: [
        GlassSheet {
            id: about
            page: page; title: page.detail ? page.detail.name : ""; sheetHeight: 420
            readonly property var app: page.detail
            readonly property bool installed: !!app && page.has(app)
            Column {
                x: 16; width: parent.width - 32; spacing: 14
                SquircleIcon {
                    anchors.horizontalCenter: parent.horizontalCenter; width: 104
                    app: about.app || Catalog.find("settings")
                    scale: about.opened ? 1 : 0.4
                    rotation: about.opened ? 0 : -30
                    Behavior on scale { SpringAnimation { spring: Motion.bouncy.spring; damping: Motion.bouncy.damping; epsilon: 0.002 } }
                    Behavior on rotation { SpringAnimation { spring: Motion.bouncy.spring; damping: Motion.bouncy.damping; epsilon: 0.1 } }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter; color: Theme.secondary
                    text: about.app ? Theme.tr(about.app.category) + " · " + page.label(about.app) : ""
                }
                Rectangle {
                    id: get
                    readonly property bool loading: !!about.app && (page.filling === about.app.key || page.busy === about.app.key)
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: loading ? parent.width : 190; height: 52; radius: 26; color: "#33ffffff"; clip: true
                    Behavior on width { SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping; epsilon: 0.3 } }
                    Rectangle {
                        id: liquid
                        readonly property bool waiting: get.loading && !!about.app && about.app.kind === "desktop"
                        height: parent.height; radius: 26; color: page.accent
                        width: !get.loading ? parent.width : waiting ? parent.width * 0.3 : Math.max(height, parent.width * page.fill)
                        onWaitingChanged: if (!waiting) x = 0
                        NumberAnimation on x { running: liquid.waiting; loops: Animation.Infinite; from: -80; to: get.width; duration: 1100 }
                    }
                    Label {
                        anchors.centerIn: parent; color: "#111721"; font.weight: Font.DemiBold
                        text: get.loading ? Theme.tr("Instalando…") : about.installed ? Theme.tr("Abrir") : Theme.tr("Obtener")
                    }
                    TapHandler {
                        onTapped: {
                            if (!about.app || get.loading) return
                            if (!about.installed) page.acquire(about.app)
                            else if (about.app.kind !== "desktop") { about.dismiss(); Theme.shell.openApp(about.app.key) }
                        }
                    }
                }
            }
        }
    ]
}
