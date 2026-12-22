import QtQuick

Item {
    id: row
    property string title
    property string subtitle
    property string value
    property string symbol
    property string trailing: "caret-right"
    property color ink: Theme.accent
    property bool toggle: false
    property bool checked: false
    property bool interactive: true
    property bool divider: true
    property bool tile: false
    property url preview
    readonly property bool hasPreview: !!preview.toString()
    readonly property real leadingInset: hasPreview || tile ? 71 : symbol ? 59 : 18
    signal clicked()
    signal held()
    width: parent ? parent.width : 0
    implicitHeight: Math.max(subtitle || hasPreview ? 72 : 59, copy.implicitHeight + 20)
    opacity: enabled ? 1 : 0.55
    scale: tap.pressed ? 0.96 : 1
    Behavior on scale { SpringAnimation { spring: 6; damping: Theme.damping(0.33); epsilon: 0.001 } }
    Accessible.name: title
    Accessible.description: value || subtitle
    Accessible.role: toggle ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: checked
    Accessible.onPressAction: if (enabled && interactive) clicked()

    Rectangle {
        anchors.fill: parent; anchors.margins: 3
        radius: 19; color: "#19ffffff"
        opacity: tap.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion(130); easing.type: Easing.OutCubic } }
    }
    // Material: la onda nace en el punto tocado.
    Item {
        anchors.fill: parent; anchors.margins: 3; clip: true
        Rectangle {
            id: wave
            property point at
            x: at.x - width / 2; y: at.y - height / 2
            width: row.width * 2.2; height: width; radius: width / 2
            color: Theme.accent; opacity: 0; visible: opacity > 0
            ParallelAnimation {
                id: waveRun
                NumberAnimation { target: wave; property: "scale"; from: 0.05; to: 1; duration: Motion.ms(520); easing.type: Easing.OutCubic }
                NumberAnimation { target: wave; property: "opacity"; from: 0.35; to: 0; duration: Motion.ms(560) }
            }
        }
    }
    Rectangle {
        visible: row.divider && row.parent && row.y + row.height < row.parent.height - 5
        x: row.leadingInset; width: Math.max(0,row.width - x - 18)
        y: row.height - height; height: 1 / Screen.devicePixelRatio
        color: Theme.divider
    }
    Rectangle {
        visible: row.tile
        x: 16; anchors.verticalCenter: parent.verticalCenter
        width: 40; height: 40; radius: 14
        color: Qt.rgba(row.ink.r,row.ink.g,row.ink.b,0.14)
    }
    Glyph {
        visible: !row.hasPreview
        x: row.tile ? 24 : 17; width: 25
        anchors.verticalCenter: parent.verticalCenter
        symbol: row.symbol; ink: row.ink
    }
    Image {
        visible: row.hasPreview
        x: 15; anchors.verticalCenter: parent.verticalCenter
        width: 42; height: 42; clip: true
        asynchronous: true; autoTransform: true; sourceSize: Qt.size(100, 100)
        source: row.preview; fillMode: Image.PreserveAspectCrop
    }
    Column {
        id: copy
        x: row.leadingInset; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, row.width - x - (row.toggle ? 81 : row.trailing ? 48 : 18) - (valueText.visible ? valueText.width + 14 : 0))
        spacing: 4
        Label {
            width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3
            font.weight: Font.Medium; font.letterSpacing: -0.23; font.pixelSize: 16
            text: Theme.tr(row.title); color: Theme.primary
        }
        Label {
            width: parent.width; visible: !!row.subtitle; wrapMode: Text.Wrap; maximumLineCount: 2
            color: Theme.secondary; font.pixelSize: 13; text: Theme.tr(row.subtitle)
        }
    }
    Label {
        id: valueText
        anchors { right: parent.right; rightMargin: row.trailing ? 39 : 18; verticalCenter: parent.verticalCenter }
        visible: !row.toggle && !!row.value; width: Math.min(implicitWidth, row.width * 0.36)
        text: Theme.tr(row.value); color: Theme.secondary; font.pixelSize: 14
    }
    Glyph {
        visible: !row.toggle && !!row.trailing
        anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 15 }
        width: 17; symbol: row.trailing; ink: Theme.muted
    }
    PillSwitch {
        visible: row.toggle; checked: row.checked
        anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 17 }
    }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
        id: tap; enabled: row.interactive
        onPressedChanged: if (pressed && Motion.style === "material" && !Motion.off) { wave.at = point.position; waveRun.restart() }
        onTapped: row.clicked()
        onLongPressed: row.held()
    }
}
