import QtQuick
import "BeyondUI"
import "apps/Catalog.js" as Catalog

Rectangle {
    id: center
    required property var shell
    color: Theme.background
    property var replying: null
    property bool sending: false
    readonly property var entries: shell.alerts.concat(shell.inbox.map(item => ({
        app:"whatsapp", title:item.chatName, text:item.preview, stamp:item.updated * 1000,
        count:item.unread, chat:item.chat, unread:item.unread
    }))).sort((a,b) => b.stamp - a.stamp)
    function dismiss(item) {
        if (item.chat) whatsApp.dismissNotifications([item])
        else shell.saveAlerts(shell.alerts.filter(row => row.app !== item.app))
    }
    function send() {
        if (!replying || sending || !reply.text.trim()) return
        if (!whatsApp.state.online) { shell.notify("WhatsApp sin conexión"); return }
        sending = true
        whatsApp.quickReply(replying.chat, reply.text)
    }
    function cancel() {
        replying = null
        reply.text = ""
        sending = false
        center.forceActiveFocus()
    }
    Connections {
        target: whatsApp
        function onReplyResult(chat, success) {
            if (!center.replying || center.replying.chat !== chat) return
            center.sending = false
            if (success) {
                center.dismiss(center.replying)
                center.cancel()
                center.shell.notify("Respuesta enviada")
            } else center.shell.notify("No se pudo enviar. Verificá la conexión y el chat.")
        }
        function onStateChanged() {
            if (!whatsApp.state.linked) center.cancel()
            else if (!whatsApp.state.online) center.sending = false
        }
    }
    MouseArea { anchors.fill: parent }
    GlassHeader {
        id: heading
        width: parent.width
        title: center.replying ? Theme.tr("Responder") : Theme.tr("Avisos")
        backSymbol: "x"
        action: center.entries.length && !center.replying ? "trash" : ""
        onBack: if (center.replying) center.cancel(); else center.shell.dismissPanel()
        onTriggered: {
            center.shell.saveAlerts([])
            whatsApp.dismissNotifications(center.shell.inbox)
        }
    }
    Label {
        anchors.centerIn: parent; visible: !center.entries.length && !center.replying
        text: Theme.tr("Sin avisos pendientes"); color: Theme.secondary
    }
    ElasticList {
        id: list
        visible: !center.replying
        anchors { top: heading.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14 }
        model: center.entries
        delegate: GlassCard {
            id: notice
            required property var modelData
            required property int index
            Appear { id: enter; index: notice.index; step: 60; distance: -130; duration: 560 }
            transform: Translate { y: enter.offset }
            scale: enter.scale
            width: list.width; height: modelData.chat ? 133 : 89; shadow: false
            x: dismissDrag.active ? dismissDrag.pull : 0
            opacity: dismissDrag.active ? Math.max(0.35, 1 - Math.abs(dismissDrag.pull) / (width * 0.9)) : fling.running ? 0.5 : enter.opacity
            rotation: x / Math.max(1, width) * 6
            NumberAnimation { id: fling; target: notice; property: "x"; duration: Motion.ms(240); easing.type: Easing.InCubic; onFinished: center.dismiss(notice.modelData) }
            Behavior on opacity { enabled: !dismissDrag.active; NumberAnimation { duration: 160 } }
            Behavior on x { enabled: !dismissDrag.active; SpringAnimation { spring: 5; damping: 0.32 } }
            Item {
                width: parent.width; height: 78
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
                    onTapped: {
                        const data = notice.modelData
                        if (!data.chat) center.dismiss(data)
                        center.shell.openApp(data.app, null, data.chat ? {chat:data.chat} : null)
                    }
                }
            }
            DragHandler {
                id: dismissDrag
                target: null; yAxis.enabled: false
                xAxis.minimum: -notice.width; xAxis.maximum: notice.width
                dragThreshold: 8
                grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
                property real pull: 0
                onTranslationChanged: if (active) pull = translation.x
                onCentroidChanged: if (active) pull = centroid.position.x - centroid.pressPosition.x
                onActiveChanged: {
                    if (active) pull = 0
                    else if (Math.abs(pull) > 68) {
                        // Se va con la inercia del gesto.
                        fling.from = pull; fling.to = (pull > 0 ? 1.3 : -1.3) * notice.width; fling.start()
                    }
                    else pull = 0
                }
            }
            Glyph { x: 17; y: 16; width: 23; symbol: Catalog.find(notice.modelData.app).glyph; ink: Theme.accent }
            Label {
                x: 49; y: 16; width: parent.width - 124; font.weight: Font.DemiBold
                text: notice.modelData.title + (notice.modelData.count > 1 ? "  ·  " + notice.modelData.count : "")
            }
            Label {
                anchors.right: parent.right; anchors.rightMargin: 18; y: 17; color: Theme.secondary; font.pixelSize: 13
                text: Qt.formatTime(new Date(notice.modelData.stamp), "HH:mm")
            }
            Label { x: 18; y: 48; width: parent.width - 36; text: notice.modelData.text; color: Theme.secondary }
            GlassButton {
                visible: !!notice.modelData.chat
                x: 14; y: 79; height: 42; symbol: "arrow-bend-up-left"; label: Theme.tr("Responder")
                onClicked: {
                    center.replying = notice.modelData
                    Qt.callLater(function() { if (center.replying) reply.input.forceActiveFocus() })
                }
            }
        }
    }
    Column {
        visible: !!center.replying
        x: 16; width: parent.width - 32; y: heading.height + 10; spacing: 10
        Label { width: parent.width; text: center.replying ? center.replying.title : ""; font.weight: Font.Bold }
        Label { width: parent.width; text: center.replying ? center.replying.text : ""; color: Theme.secondary }
        Row {
            width: parent.width; spacing: 8
            GlassField { id: reply; input.EnterKey.type: Qt.EnterKeySend; width: parent.width - 54; hint: Theme.tr("Mensaje"); enabled: !center.sending; onAccepted: center.send() }
            GlassButton { symbol: "paper-plane-tilt"; selected: true; enabled: !center.sending && !!reply.text.trim(); onClicked: center.send() }
        }
    }
}
