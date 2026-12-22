import QtQuick
import "BeyondUI"

// First step of the lock-screen editor (iOS "Collections"): swipe between wallpapers, then Customize or add a new one.
Item {
    id: gallery
    property Item backdrop
    property var items: []            // Theme.wallpapers: [name, preview, stored url, adaptive]
    property string current: ""
    property date now: new Date()
    signal chosen(string url, bool adaptive)
    signal customize()
    signal add()
    signal closed()
    anchors.fill: parent
    clip: true
    property bool ready: false
    property bool shown: true
    property bool armed: false
    Timer { running: true; interval: 30; onTriggered: gallery.armed = true }
    property real enter: shown && armed ? 1 : 0
    Behavior on enter { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    opacity: enter
    function indexOfCurrent() {
        for (let i = 0; i < items.length; ++i) if (items[i][2] === current) return i
        return 0
    }
    // The selected wallpaper again behind the cards, blurred: a tiny copy of it, softened by the shared blur pipeline
    Rectangle { anchors.fill: parent; color: "#050507" }
    Image {
        id: tiny
        anchors.fill: parent
        source: gallery.items[view.currentIndex] ? gallery.items[view.currentIndex][1] : ""
        sourceSize: Qt.size(72, 156); fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true
        onStatusChanged: if (status === Image.Ready) soft.refresh()
    }
    GlassTexture { id: soft; scene: tiny; reduction: 6 }
    ShaderEffect { anchors.fill: parent; property var source: soft }
    Rectangle { anchors.fill: parent; color: "#9e050507"; MouseArea { anchors.fill: parent } }
    Label {
        anchors.horizontalCenter: parent.horizontalCenter; y: 56
        text: Theme.tr("COLECCIONES"); font.family: "New York"; font.pixelSize: 17; font.weight: Font.Bold
        transform: Translate { y: (1 - gallery.enter) * -24 }
    }
    GlassButton {
        x: parent.width - 66; y: 40 - (1 - gallery.enter) * 24; width: 42; height: 42; symbol: "x"; iconSize: 18
        source: gallery.backdrop; Accessible.name: Theme.tr("Cerrar")
        onClicked: gallery.closed()
    }
    ListView {
        id: view
        readonly property real cardW: Math.min(gallery.width * 0.64, height / 2.05)
        x: 0; y: 104; width: parent.width; height: parent.height - 104 - 214
        orientation: ListView.Horizontal; spacing: 34
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - cardW) / 2; preferredHighlightEnd: (width + cardW) / 2
        highlightMoveDuration: 240
        transform: Translate { y: (1 - gallery.enter) * 70 }
        scale: 0.92 + 0.08 * gallery.enter
        cacheBuffer: width * 2
        model: gallery.items
        Component.onCompleted: { currentIndex = gallery.indexOfCurrent(); positionViewAtIndex(currentIndex, ListView.Center); gallery.ready = true }
        onCurrentIndexChanged: if (gallery.ready) apply.restart()
        Timer {
            id: apply; interval: 320
            onTriggered: { const it = gallery.items[view.currentIndex]; if (it) gallery.chosen(it[2], it[3]) }
        }
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property bool active: ListView.isCurrentItem
            width: view.cardW; height: view.height
            scale: active ? 1 : 0.88; opacity: active ? 1 : 0.5
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 220 } }
            Image {
                id: cardImage
                anchors.fill: parent; visible: false
                source: card.modelData[1]; asynchronous: true; fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(560, 1200)
            }
            ShaderEffect {
                anchors.fill: parent
                property var source: cardImage
                property size size: Qt.size(width, height)
                property real radius: 34
                fragmentShader: "roundcard.frag.qsb"
            }
            Rectangle {
                anchors.fill: parent; radius: 34; color: "transparent"
                border.width: 1; border.color: card.active ? "#70ffffff" : "#22ffffff"
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.07
                text: gallery.now.toLocaleDateString(Theme.locale, "ddd, MMM d"); font.pixelSize: 14; font.weight: Font.DemiBold
                style: Text.Raised; styleColor: "#80000000"
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.07 + 18
                text: Qt.formatTime(gallery.now, "HH:mm"); font.pixelSize: parent.width * 0.3; font.weight: Font.DemiBold
                style: Text.Raised; styleColor: "#80000000"
            }
            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: if (card.active) gallery.closed(); else view.currentIndex = card.index
            }
        }
    }
    Label {
        anchors.horizontalCenter: parent.horizontalCenter; y: view.y + view.height + 14
        text: gallery.items[view.currentIndex] ? gallery.items[view.currentIndex][0] : ""
        font.pixelSize: 14; font.weight: Font.DemiBold; opacity: 0.9
        transform: Translate { y: (1 - gallery.enter) * 50 }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter; y: view.y + view.height + 44; spacing: 7
        transform: Translate { y: (1 - gallery.enter) * 60 }
        Repeater {
            model: gallery.items.length
            Rectangle {
                required property int index
                width: index === view.currentIndex ? 9 : 6; height: width; radius: width / 2; color: "white"
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                opacity: index === view.currentIndex ? 1 : 0.38
            }
        }
    }
    GlassButton {
        x: gallery.width / 2 - 140; y: parent.height - 104 + (1 - gallery.enter) * 90; width: 210; height: 58
        source: gallery.backdrop; label: Theme.tr("Personalizar"); fontSize: 17; selected: false
        onClicked: gallery.customize()
    }
    GlassButton {
        x: gallery.width / 2 + 84; y: parent.height - 104 + (1 - gallery.enter) * 90; width: 58; height: 58
        source: gallery.backdrop; symbol: "plus"; iconSize: 24; Accessible.name: Theme.tr("Nuevo fondo")
        onClicked: gallery.add()
    }
}
