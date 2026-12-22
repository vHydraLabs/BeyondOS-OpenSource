import QtQuick
import "../BeyondUI"

Rectangle {
    id: box
    property alias text: edit.text
    readonly property alias input: edit
    property string hint
    signal accepted()
    color: Theme.light ? "#ffffff" : "#23272a"
    radius: Math.min(24,height/2)
    height: Math.max(46, Math.min(102, Math.ceil(edit.contentHeight) + 20))
    border.width: 1 / Screen.devicePixelRatio
    border.color: edit.activeFocus ? (Theme.light ? "#40000000" : "#48ffffff") : (Theme.light ? "#1a000000" : "#20ffffff")
    Label {
        anchors.fill: parent; anchors.leftMargin: 15; color: Theme.muted
        visible: !edit.text && !edit.preeditText; text: box.hint; font.pixelSize: 16
    }
    Flickable {
        id: scroll
        anchors.fill: parent; anchors.margins: 9; anchors.leftMargin: 14; anchors.rightMargin: 14
        contentHeight: edit.height; contentWidth: width; clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        function reveal() {
            const cursor = edit.cursorRectangle
            contentY = Math.max(0, Math.min(cursor.y, Math.max(contentY, cursor.y + cursor.height - height)))
            returnToBounds()
        }
        onHeightChanged: Qt.callLater(reveal)
        TextEdit {
            id: edit
            EnterKey.type: Qt.EnterKeySend
            signal accepted()
            onAccepted: box.accepted()
            width: scroll.width; height: Math.max(scroll.height,contentHeight)
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap; verticalAlignment: TextEdit.AlignVCenter
            color: Theme.text; selectionColor: "#267b60"
            selectByMouse: true; font.family: Theme.font; font.pixelSize: 16
            onCursorRectangleChanged: scroll.reveal()
            Keys.onReturnPressed: event => {
                if (event.modifiers & Qt.ShiftModifier) event.accepted = false
                else if (!inputMethodComposing) box.accepted()
            }
            Keys.onEnterPressed: event => { if (!inputMethodComposing) box.accepted() }
        }
    }
}
