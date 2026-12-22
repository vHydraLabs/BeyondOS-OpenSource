import QtQuick

GlassCard {
    id: button
    property string label
    property string symbol
    // Over the wallpaper the ink follows the brightness behind the button; in light apps the normal theme text.
    property color ink: source && !Theme.light ? Theme.inkFor(button) : source && !adaptTint ? "white" : Theme.text
    property int fontSize: 15
    property int labelPadding: 9
    property real iconSize: 22
    property bool selected: false
    property color accent: Theme.accent
    implicitWidth: label ? Math.max(46, caption.implicitWidth + 32 + (symbol ? iconSize + row.spacing : 0)) : implicitHeight
    implicitHeight: 46
    radius: height / 2
    interactive: true
    tint: selected ? accent : source ? "#55000000" : Theme.control
    highlight: source ? 0.62 : selected ? 0.36 : 0.31
    shadow: selected
    opacity: enabled ? 1 : 0.48
    Behavior on tint { ColorAnimation { duration: 150 } }
    Accessible.role: Accessible.Button
    Accessible.name: label || symbol
    Accessible.onPressAction: clicked()

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Glyph {
            visible: !!button.symbol
            anchors.verticalCenter: parent.verticalCenter
            width: button.iconSize
            symbol: button.symbol
            ink: button.selected ? "#111721" : button.ink
        }
        Label {
            id: caption
            visible: !!button.label
            width: Math.min(implicitWidth, Math.max(0, button.width - button.labelPadding * 2 - (button.symbol ? button.iconSize + row.spacing : 0)))
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11
            text: Theme.tr(button.label)
            color: button.selected ? "#111721" : button.ink
            font.weight: Font.DemiBold
            font.pixelSize: button.fontSize
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
