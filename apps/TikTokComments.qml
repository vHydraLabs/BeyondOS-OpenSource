import QtQuick
import "../BeyondUI"

Item {
    id: panel
    required property var feed
    property bool opened: false
    readonly property bool wide: width > height * 1.24
    property real progress: opened ? 1 : 0
    anchors.fill: parent; clip: true
    visible: progress > 0.001
    enabled: opened
    function show() { opened = true; list.positionViewAtBeginning() }
    function dismiss() { opened = false }
    function append(rows) {
        const oldOffset = list.contentY - list.originY
        const first = !feed.comments.length
        feed.comments = feed.comments.concat(rows)
        list.forceLayout()
        if (first) list.positionViewAtBeginning()
        else list.contentY = list.originY + oldOffset
    }
    Behavior on progress { NumberAnimation { duration: 255; easing.type: Easing.OutCubic } }
    MouseArea { anchors.fill: parent; onClicked: panel.dismiss() }
    Rectangle {
        width: panel.wide ? Math.round(parent.width * 0.54) : parent.width
        height: panel.wide ? parent.height : parent.height * 0.63 + radius
        x: panel.wide ? panel.width - width * panel.progress : 0
        y: panel.wide ? 0 : panel.height - (height - radius)*panel.progress
        color: "#18181a"; radius: 19
        MouseArea { anchors.fill: parent }
        Rectangle { y: 7; width: 36; height: 4; radius: 2; color: "#5d5d61"; anchors.horizontalCenter: parent.horizontalCenter }
        Label {
            width: parent.width - 110; horizontalAlignment: Text.AlignHCenter; anchors.horizontalCenter: parent.horizontalCenter
            height: 54; font.pixelSize: 14; font.weight: Font.Bold
            text: (panel.feed.clip ? panel.feed.clip.comments.toLocaleString(Qt.locale("es_PY"), "f", 0) + " " : "") + "comentarios"
        }
        MouseArea {
            width: parent.width - 52; height: 52
            property real start
            onPressed: mouse => start = mouse.y
            onReleased: mouse => { if (mouse.y - start > 24) panel.dismiss() }
        }
        Item {
            anchors.right: parent.right; width: 52; height: 52
            Glyph { anchors.centerIn: parent; symbol: "x"; width: 22 }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: panel.dismiss() }
        }
        ListView {
            id: list; y: 54; width: parent.width
            height: Math.max(0, parent.height - parent.radius - 90)
            clip: true; spacing: 20; bottomMargin: 20
            model: panel.feed.comments
            footer: Item {
                width: list.width; height: panel.feed.commentCursor ? 48 : 0; visible: height > 0
                GlassButton {
                    anchors.centerIn: parent; height: 41; enabled: !panel.feed.commentToken
                    label: enabled ? Theme.tr("Más comentarios") : Theme.tr("Cargando…")
                    onClicked: panel.feed.commentToken = tikTok.comments(panel.feed.activeId, panel.feed.commentCursor)
                }
            }
            delegate: Item {
                required property var modelData
                width: list.width; height: Math.max(49, words.implicitHeight)
                TikTokAvatar { x: 14; width: 37; name: modelData.author; photo: modelData.avatar || "" }
                Column {
                    id: words; x: 62; width: parent.width - 122; spacing: 4
                    Label { width: parent.width; text: modelData.author; font.weight: Font.DemiBold; color: "#b8b8be"; font.pixelSize: 13 }
                    Label { width: parent.width; text: modelData.text; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 14 }
                    Label {
                        visible: !!modelData.stamp; font.pixelSize: 12; color: Theme.muted
                        text: visible ? Qt.formatDate(new Date(modelData.stamp * 1000),"dd MMM yyyy") : ""
                    }
                }
                Column {
                    anchors.right: parent.right; width: 57; y: 9; spacing: 3
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; symbol: "heart"; width: 20; ink: Theme.secondary }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: panel.feed.countText(modelData.likes); color: Theme.secondary; font.pixelSize: 12 }
                }
            }
        }
        Paragraph {
            anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter; width: parent.width - 48
            visible: !!text; text: panel.feed.commentInfo
        }
        Label {
            y: list.y + list.height; height: 34; width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: Theme.tr("Comentarios públicos · Solo lectura"); color: Theme.muted; font.pixelSize: 12
        }
    }
}
