import QtQuick
import "../BeyondUI"

Rectangle {
    id: face
    property string photo
    property string name
    width: 44; height: width; radius: width / 2
    color: ["#375569","#8b4056","#355d52","#735a87"][(name.length || 0) % 4]
    Label {
        visible: photoImage.status !== Image.Ready
        anchors.centerIn: parent; font.weight: Font.Bold
        font.pixelSize: face.width * 0.4
        text: face.name.slice(0, 1).toUpperCase()
    }
    Image {
        id: photoImage
        anchors.fill: parent; visible: false; asynchronous: true
        sourceSize: Qt.size(112,112); source: face.photo
    }
    ShaderEffect {
        visible: photoImage.status === Image.Ready
        anchors.fill: parent
        property var source: photoImage
        fragmentShader: "../avatar.frag.qsb"
    }
}
