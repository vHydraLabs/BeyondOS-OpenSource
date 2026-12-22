import QtQuick

GlassCard {
    id: field
    property alias text: input.text
    property alias input: input
    property string hint
    property string symbol
    property bool secret: false
    signal accepted()

    implicitHeight: 49
    radius: height / 2
    highlight: input.activeFocus || source ? 0.78 : 0.37
    shadow: false
    tint: source ? "#75000000" : input.activeFocus ? "#cb38383c" : Theme.surface
    Behavior on tint { ColorAnimation { duration: 160 } }
    Glyph {
        x: 15; width: 22
        anchors.verticalCenter: parent.verticalCenter
        visible: !!field.symbol
        ink: Theme.secondary
        symbol: field.symbol
    }
    Label {
        anchors.fill: input
        color: field.source ? Theme.secondary : Theme.muted
        visible: !input.text
        text: Theme.tr(field.hint)
    }
    TextInput {
        id: input
        property bool beyondInput: true
        EnterKey.type: field.symbol === "magnifying-glass" ? Qt.EnterKeySearch : Qt.EnterKeyDefault
        anchors.fill: parent
        anchors.leftMargin: field.symbol ? 46 : 16
        anchors.rightMargin: 14
        font.family: Theme.font; font.pixelSize: 16
        color: Theme.text; selectionColor: "#3d6699"
        clip: true
        selectByMouse: true
        maximumLength: 255
        echoMode: field.secret ? TextInput.Password : TextInput.Normal
        verticalAlignment: TextInput.AlignVCenter
        onAccepted: field.accepted()
    }
}
