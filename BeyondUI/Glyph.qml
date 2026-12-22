import QtQuick

Image {
    id: glyph
    property string symbol
    property color ink: Theme.inkFor(glyph)
    width: 24
    height: width
    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
    source: symbol ? "image://icon/glyph:" + symbol + ":" + ink.toString().slice(1) : ""
    smooth: true
    asynchronous: true
    fillMode: Image.PreserveAspectFit
}
