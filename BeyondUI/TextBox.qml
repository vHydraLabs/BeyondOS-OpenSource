import QtQuick

GlassCard {
    id: box
    property alias text: field.text
    property alias input: field
    property string hint
    property bool readOnly: false
    property int pointSize: 16
    signal submitted()
    implicitHeight: 160
    radius: 23
    tint: field.activeFocus ? "#fb333335" : Theme.surface
    ElasticView {
        id: scroll
        anchors.fill: parent; anchors.margins: 16
        contentHeight: Math.max(height, field.contentHeight + 8)
        Paragraph { visible: !field.text; text: Theme.tr(box.hint); font.pixelSize: box.pointSize; color: Theme.muted }
        TextEdit {
            id: field
            width: scroll.width; height: Math.max(scroll.height, contentHeight)
            property bool beyondInput: !readOnly
            property bool multiline: true
            signal accepted()
            onAccepted: box.submitted()
            readOnly: box.readOnly
            textFormat: TextEdit.PlainText
            font.family: Theme.font; font.pixelSize: box.pointSize
            selectionColor: "#598eac"; color: Theme.text
            wrapMode: TextEdit.Wrap; selectByMouse: true
            onCursorRectangleChanged: {
                if (!activeFocus || !scroll.height) return
                if (cursorRectangle.y < scroll.contentY) scroll.contentY = cursorRectangle.y
                if (cursorRectangle.y + cursorRectangle.height > scroll.contentY + scroll.height)
                    scroll.contentY = cursorRectangle.y + cursorRectangle.height - scroll.height
            }
        }
    }
}
