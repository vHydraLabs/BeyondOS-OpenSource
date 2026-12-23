import QtQuick

FocusScope {
    id: page
    default property alias content: body.data
    property alias sheets: overlay.data
    property alias veil: veilSlot.data   // above the content, below the header; spans the backdrop bleed
    property alias background: base
    property color fill: Theme.background
    property alias backdrop: backdropSlot.data
    property Flickable glassView: Theme.scrollView(body)
    property alias title: header.title
    property alias action: header.action
    property alias glassTitle: header.glassTitle
    property alias glassSource: header.skySource
    property alias glassScene: header.skyScene
    property real offset: 0
    property real backdropBleedBottom: 0   // same, under the navigation bar
    property bool contentUnderHeader: false   // body spans the whole page; the page pads its own scroll view
    property real backdropBleed: 0   // lets a backdrop extend under the status bar above the page
    property alias backSymbol: header.backSymbol
    property color accent: Theme.accent
    property bool headerVisible: true
    property bool keepAwake: false
    property bool compact: false
    property string mindVideo
    property real depth: 0
    property bool covered: false
    readonly property bool foreground: visible && enabled && !Theme.shell.locked && !Theme.shell.sleeping
    signal triggered()
    property var navigateBack: function() { Theme.shell.home() }
    signal opened(var payload)

    // Hoja superior abierta: es lo primero que cierra el gesto atrás.
    function topSheet() {
        for (let index = overlay.children.length - 1; index >= 0; index--)
            if (overlay.children[index].opened) return overlay.children[index]
        return null
    }
    function goBack() {
        for (let index = overlay.children.length - 1; index >= 0; index--) {
            const sheet = overlay.children[index]
            if (sheet.opened) {
                sheet.dismiss()
                return
            }
        }
        navigateBack()
    }

    Item {
        id: base
        visible: !page.covered
        width: parent.width
        height: parent.height
        x: -page.depth * page.width * 0.07
        scale: 1 - page.depth * 0.036

        Rectangle { anchors.fill: parent; color: page.fill }
        Item { id: backdropSlot; anchors { fill: parent; topMargin: -page.backdropBleed; bottomMargin: -page.backdropBleedBottom } }
        MouseArea { anchors.fill: parent }
        Item {
            id: body
            readonly property Flickable beneathHeader: header.lens ? header.view : null
            anchors { left: parent.left; right: parent.right; top: page.contentUnderHeader ? parent.top : header.bottom; bottom: parent.bottom }
            clip: true
            // La página entra desde abajo y con profundidad, un instante después de la ventana.
            property real enter: Motion.off ? 1 : 0
            opacity: Math.min(1, enter * 1.8)
            NumberAnimation on enter { running: !Motion.off; from: 0; to: 1; duration: Motion.ms(640) }
            transform: [
                Scale {
                    origin.x: body.width / 2; origin.y: body.height * 0.35
                    xScale: 1 + (1 - Motion.back(body.enter, 1.6)) * 0.14 * Motion.amount; yScale: xScale
                },
                Translate { y: (1 - Motion.back(body.enter, 1.6)) * Motion.dist(110) }
            ]
        }
        Item { id: veilSlot; enabled: false; anchors { fill: parent; topMargin: -page.backdropBleed; bottomMargin: -page.backdropBleedBottom } }
        GlassHeader {
            id: header
            view: page.glassView
            width: parent.width
            visible: page.headerVisible
            height: !visible ? 0 : page.compact ? 62 : implicitHeight
            large: !page.compact
            onBack: page.goBack()
            onTriggered: page.triggered()
            Binding on offset {
                // Defer the resize until the current Flickable layout pass finishes.
                delayed: true
                value: page.compact ? 68 : Math.min(68, Math.max(0, page.offset))
            }
        }
    }
    Item { id: overlay; anchors.fill: parent }
}
