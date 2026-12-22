import QtQuick

FocusScope {
    id: sheet
    required property AppPage page
    default property alias content: body.data
    property alias title: header.title
    property alias action: header.action
    property alias headerLens: header.lensEnabled
    property alias headerContent: extra.data
    property alias panelBackground: panelBg.data
    property bool opened: false
    property bool full: false
    // En PC la hoja ocupa solo el panel derecho y no empuja ni tapa la página.
    property bool pane: false
    // A second sheet can sit over an already open full-screen conversation.
    property Item backdropItem: page.background
    readonly property alias surface: panel
    property real sheetHeight: 380
    property real progress: opened ? 1 : 0
    // Cuánto la tiene «tirada» el dedo (arrastre hacia abajo o gesto atrás), 0..1.
    property real pull: 0
    readonly property real shown: progress * (1 - pull)
    // Si nace de un elemento, la hoja crece desde su rectángulo y vuelve a él.
    property rect origin: Qt.rect(0, 0, 0, 0)
    readonly property bool morph: origin.width > 0 && !Motion.reduced
    signal triggered()
    signal closing()
    function show(from) {
        release.stop(); pull = 0
        if (from) {
            const p = from.mapToItem(sheet, 0, 0)
            origin = Qt.rect(p.x, p.y, from.width, from.height)
        } else origin = Qt.rect(0, 0, 0, 0)
        page.forceActiveFocus()
        opened = true
        forceActiveFocus()
    }
    function dismiss() {
        if (!opened) return
        page.forceActiveFocus()
        opened = false
        closing()
    }

    anchors.fill: parent
    visible: progress > 0.001
    enabled: opened
    Behavior on progress {
        NumberAnimation {
            duration: sheet.opened ? Motion.ms(sheet.morph ? 480 : 520) : Motion.ms(320)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: !sheet.opened ? Motion.emphasized : sheet.full && !sheet.morph ? Motion.decelerate : Motion.overshoot
        }
    }
    onProgressChanged: if (progress <= 0.001 && !opened) pull = 0
    NumberAnimation { id: release; target: sheet; property: "pull"; to: 0; duration: Motion.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot }
    Binding { target: sheet.page; property: "depth"; value: sheet.shown; when: sheet.visible && !sheet.pane }
    Binding { target: sheet.page; property: "covered"; value: true; when: sheet.full && !sheet.pane && sheet.shown >= 0.999 }

    MouseArea { anchors.fill: parent; onClicked: sheet.dismiss() }
    Loader {
        id: backdrop
        anchors.fill: parent
        active: sheet.visible && (!sheet.page.covered || sheet.backdropItem !== sheet.page.background)
        opacity: Math.min(1, sheet.shown)
        sourceComponent: Item {
            readonly property alias texture: blur
            GlassTexture {
                id: blur
                scene: sheet.backdropItem
                reduction: 2.5
            }
            GlassCard {
                anchors.fill: parent
                source: blur; sampleArea: parentArea
                radius: 0; refraction: 0; highlight: 0; shadow: false
                tint: "#79000000"
            }
        }
    }
    GlassCard {
        id: panel
        x: sheet.morph ? (sheet.full ? 0 : 8) : sheet.full ? (1 - sheet.progress) * sheet.width : 8
        width: sheet.width - (sheet.full ? 0 : 16)
        height: sheet.full ? sheet.height : Math.min(sheet.height - 10, sheet.sheetHeight)
        y: (sheet.full ? 0 : sheet.morph ? sheet.height - height - 4 : sheet.height - (height + 4) * sheet.progress)
           + (sheet.full || sheet.morph ? sheet.pull * sheet.height : sheet.pull * height)
        radius: sheet.full ? Math.min(46, 46 * (sheet.pull * 4 + Math.max(0, 1 - sheet.progress) * 2)) : 32
        opacity: sheet.morph ? Math.min(1, sheet.progress * 3) : 1
        readonly property real grow: sheet.morph ? sheet.progress : 1
        readonly property real shrink: sheet.full ? sheet.pull * 0.12 : 0
        transform: [
            Scale {
                xScale: panel.grow >= 1 ? 1 : sheet.origin.width / Math.max(1, panel.width) * (1 - panel.grow) + panel.grow
                yScale: panel.grow >= 1 ? 1 : sheet.origin.height / Math.max(1, panel.height) * (1 - panel.grow) + panel.grow
            },
            Translate {
                x: (sheet.origin.x - panel.x) * (1 - panel.grow)
                y: (sheet.origin.y - panel.y) * (1 - panel.grow)
            },
            Scale { origin.x: panel.width / 2; origin.y: panel.height / 2; xScale: 1 - panel.shrink; yScale: xScale }
        ]
        highlight: sheet.full ? 0 : 0.56
        refraction: sheet.full ? 0 : 1.15
        source: !sheet.full && backdrop.item ? backdrop.item.texture : null
        sampleArea: parentArea
        tint: sheet.full ? Theme.background : "#92000000"
        Item { id: panelBg; anchors.fill: parent }
        MouseArea { anchors.fill: parent }
        GlassHeader {
            id: header
            view: Theme.scrollView(body)
            y: 6
            width: parent.width
            offset: 68
            backSymbol: sheet.full ? "caret-left" : "x"
            onBack: sheet.dismiss()
            onTriggered: sheet.triggered()
            Item {
                id: extra
                anchors.fill: parent
                anchors.leftMargin: 66
                anchors.rightMargin: sheet.action ? 74 : 17
            }
        }
        // Arrastrar la cabecera hacia abajo cierra la hoja; al soltar, sigue con la velocidad del dedo.
        Item {
            width: parent.width; height: header.height + 12
            z: -1
            DragHandler {
                id: dragDown
                target: null; xAxis.enabled: false
                enabled: sheet.opened && !Motion.off
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                property real speed: 0
                onTranslationChanged: if (active) {
                    speed = centroid.velocity.y
                    sheet.pull = Math.max(0, Math.min(1, translation.y / Math.max(1, sheet.full ? sheet.height : panel.height)))
                }
                onActiveChanged: {
                    if (active) { release.stop(); speed = 0 }
                    else if (sheet.pull > 0.25 || (sheet.pull > 0.04 && speed > 700)) sheet.dismiss()
                    else release.restart()
                }
            }
        }
        Item {
            id: body
            readonly property Flickable beneathHeader: header.lens ? header.view : null
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; bottomMargin: 12 }
            clip: true
            opacity: sheet.morph ? Math.max(0, Math.min(1, sheet.progress * 2.5 - 1)) : 1
            transform: Translate { y: (1 - Math.min(1, sheet.progress)) * Motion.dist(sheet.full ? 90 : 60) }
        }
    }
}
