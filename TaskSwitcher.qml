import QtQuick
import "BeyondUI"
import "apps/Catalog.js" as Catalog

Item {
    id: switcher
    required property var shell
    // 0 = la app a pantalla completa, 1 = tarjeta en el carrusel.
    property real reveal: 1
    Rectangle { anchors.fill: parent; color: Theme.background; opacity: Math.min(1, switcher.reveal * 1.6) }
    MouseArea { anchors.fill: parent }
    GlassHeader {
        id: heading
        opacity: Math.min(1, switcher.reveal)
        transform: Translate { y: (1 - switcher.reveal) * -90 }
        width: parent.width; title: Theme.tr("Abiertas"); backSymbol: "x"
        onBack: switcher.shell.dismissPanel()
    }
    Label {
        anchors.centerIn: parent; visible: !carousel.count
        text: Theme.tr("Sin apps abiertas"); color: Theme.secondary
    }
    ListView {
        id: carousel
        anchors { top: heading.bottom; bottom: hint.top; left: parent.left; right: parent.right; margins: 8 }
        orientation: ListView.Horizontal
        spacing: 14
        snapMode: ListView.SnapOneItem
        preferredHighlightBegin: width * 0.14
        preferredHighlightEnd: width * 0.86
        highlightRangeMode: ListView.StrictlyEnforceRange
        model: switcher.shell.tasks
        highlightMoveDuration: Motion.ms(320)
        clip: false
        maximumFlickVelocity: 5200
        removeDisplaced: Transition { NumberAnimation { properties: "x"; duration: Motion.ms(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot } }
        Component.onCompleted: {
            currentIndex = Math.max(0, switcher.shell.current < 0 ? count - 1 : switcher.shell.current)
            positionViewAtIndex(currentIndex, ListView.Center)
        }
        delegate: Item {
            id: tile
            required property int index
            required property string appKey
            required property string title
            required property string fileName
            width: carousel.width * 0.72; height: carousel.height
            readonly property var frame: index >= 0 ? switcher.shell.currentPage.itemAt(index) : null
            readonly property real away: Math.min(1, Math.abs(x - carousel.contentX - carousel.preferredHighlightBegin) / width)
            // La tarjeta actual nace a pantalla completa; las demás llegan desde los lados y el fondo.
            readonly property bool front: index === carousel.currentIndex
            readonly property real loose: 1 - switcher.reveal
            scale: (1 - 0.16 * away) * (front ? 1 + loose * 0.42 : 1 - loose * 0.4)
            opacity: (1 - 0.38 * away) * (front ? 1 : Math.min(1, switcher.reveal))
            z: front ? 2 : 1
            transform: [
                Translate { x: tile.front ? 0 : (tile.index < carousel.currentIndex ? -1 : 1) * tile.loose * tile.width * 0.9 },
                Rotation {
                    origin.x: tile.width / 2; origin.y: tile.height / 2
                    axis { x: 0; y: 1; z: 0 }
                    angle: Math.max(-1, Math.min(1, (tile.x - carousel.contentX - carousel.preferredHighlightBegin) / tile.width)) * -32 * Motion.amount
                }
            ]
            GlassCard {
                id: card
                // Sigue al dedo; al soltar, o sale despedida con su velocidad o vuelve con resorte.
                y: swipe.active ? Math.min(swipe.pull * 0.15, swipe.pull) : 0
                Behavior on y { enabled: !swipe.active && !toss.running; SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping } }
                rotation: Math.max(-7, Math.min(0, y / 40))
                opacity: 1 - Math.min(0.75, Math.max(0, -y) / (height * 1.3))
                SequentialAnimation {
                    id: toss
                    property real speed: 0
                    NumberAnimation {
                        target: card; property: "y"; to: -tile.height * 1.35
                        duration: Math.max(120, Math.min(Motion.ms(380), toss.speed > 1 ? 1000 * tile.height / toss.speed : Motion.ms(380)))
                        easing.type: Easing.OutCubic
                    }
                    ScriptAction { script: switcher.shell.closeApp(tile.index) }
                }
                width: parent.width; height: parent.height
                shadow: false; radius: 27; highlight: 0.36
                Glyph { x: 16; y: 17; width: 22; symbol: tile.fileName ? Catalog.find(tile.appKey).glyph : "monitor"; ink: Theme.accent }
                Label { x: 47; y: 0; height: 56; width: parent.width - 98; text: tile.title; font.weight: Font.DemiBold }
                GlassButton {
                    x: parent.width - 48; y: 7; width: 41; height: 41; symbol: "x"; iconSize: 17
                    Accessible.name: Theme.tr("Cerrar ") + tile.title
                    onClicked: if (Motion.off) switcher.shell.closeApp(tile.index); else toss.start()
                }
                Item {
                    anchors.fill: parent; anchors.topMargin: 56; anchors.bottomMargin: 58; anchors.leftMargin: 9; anchors.rightMargin: 9
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: switcher.shell.activate(tile.index) }
                    ShaderEffectSource {
                        id: preview
                        anchors.centerIn: parent
                        sourceItem: tile.frame && ["whatsapp","camera","scan","settings"].indexOf(tile.appKey) < 0 ? tile.frame.view : null
                        width: sourceItem ? Math.min(parent.width, parent.height * sourceItem.width / Math.max(1, sourceItem.height)) : 0
                        height: sourceItem ? width * sourceItem.height / Math.max(1, sourceItem.width) : 0
                        live: false; smooth: true
                        textureSize: Qt.size(Math.max(1,width), Math.max(1,height))
                        onSourceItemChanged: if (sourceItem) scheduleUpdate()
                    }
                    SquircleIcon {
                        visible: !preview.sourceItem && !!tile.fileName
                        anchors.centerIn: parent; width: 85; app: Catalog.find(tile.appKey) || Catalog.find("settings")
                    }
                }
                GlassButton {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                    visible: !!tile.fileName; height: 41; label: Theme.tr("Mantén para reiniciar"); fontSize: 12; symbol: "arrow-clockwise"; iconSize: 16
                    onHeld: {
                        const key = tile.appKey
                        const host = switcher.shell
                        host.closeApp(tile.index)
                        Qt.callLater(function() { host.openApp(key) })
                    }
                }
                DragHandler {
                    id: swipe
                    target: null; xAxis.enabled: false
                    property real pull: 0
                    property real speed: 0
                    onTranslationChanged: if (active) { pull = translation.y; speed = -centroid.velocity.y }
                    onActiveChanged: {
                        if (active) { pull = 0; speed = 0; toss.stop(); return }
                        if (pull < -72 || pull < -24 && speed > 700) {
                            card.y = Math.min(pull * 0.15, pull)
                            toss.speed = speed
                            toss.start()
                        }
                    }
                }
            }
        }
    }
    Label {
        id: hint; width: parent.width; height: 36; anchors.bottom: parent.bottom
        horizontalAlignment: Text.AlignHCenter; font.pixelSize: 13; color: Theme.secondary
        text: carousel.count ? Theme.tr("Deslizá hacia arriba para cerrar") : ""
    }
}
