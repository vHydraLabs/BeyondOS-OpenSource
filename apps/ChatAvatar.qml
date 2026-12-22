import QtQuick
import "../BeyondUI"

Rectangle {
    id: face
    property string name
    property url photo
    width: 48; height: width; radius: width / 2
    readonly property int shade: {
        let n = 0
        for (const ch of name) n = (n * 31 + ch.charCodeAt(0)) % 997
        return n % 6
    }
    color: photo.toString() && picture.status === Image.Ready ? "transparent" :
        ["#305855","#404e73","#714b56","#56477a","#3d6350","#765541"][shade]
    Label {
        anchors.centerIn: parent
        text: face.name.trim().slice(0,1).toUpperCase()
        font.weight: Font.DemiBold; font.pixelSize: face.width * 0.41
        visible: picture.status !== Image.Ready
    }
    Image {
        id: picture
        anchors.fill: parent
        source: face.photo
        sourceSize: Qt.size(128, 128)
        asynchronous: true
    }
}
