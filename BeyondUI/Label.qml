import QtQuick

Text {
    id: label
    color: Theme.inkFor(label)
    font.family: Theme.font
    font.pixelSize: 15
    font.weight: Theme.options.outdoor ? Font.DemiBold : Font.Normal
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
