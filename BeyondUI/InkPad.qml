import QtQuick

Item {
    id: pad
    property url photo
    property var strokes: []
    property color color: "#e34750"
    property int pen: 4
    property bool drawing: true
    property bool transparent: false
    readonly property bool photoReady: pictureSource.status === Image.Ready
    readonly property real aspect: photoReady && pictureSource.implicitHeight ?
        pictureSource.implicitWidth / pictureSource.implicitHeight : 1
    signal edited()
    function undo() {
        strokes = strokes.slice(0,-1)
        edited()
    }
    function exportImage() {
        picture.grabToImage(result => library.saveDrawing(result.image), Qt.size(1440, Math.round(1440 * picture.height / picture.width)))
    }
    function capture(callback) {
        if (!photoReady || !picture.width || !picture.height) return false
        const scale = Math.min(1920 / Math.max(picture.width, picture.height), 5)
        return picture.grabToImage(result => callback(result.image),
            Qt.size(Math.max(1, Math.round(picture.width * scale)), Math.max(1, Math.round(picture.height * scale))))
    }
    onStrokesChanged: ink.requestPaint()
    Item {
        id: picture
        anchors.fill: parent
        clip: true
        Rectangle { anchors.fill: parent; visible: !pad.transparent; color: pad.photo.toString() ? "#102337" : "#fffaf2" }
        Image {
            id: pictureSource
            anchors.fill: parent; source: pad.photo; fillMode: Image.PreserveAspectFit
            sourceSize: Qt.size(1440, 1920); autoTransform: true; asynchronous: true
        }
        Canvas {
            id: ink
            anchors.fill: parent
            onPaint: {
                const context = getContext("2d")
                context.clearRect(0,0,width,height)
                context.lineCap = "round"
                context.lineJoin = "round"
                for (const stroke of pad.strokes) {
                    const points = stroke.points
                    context.lineWidth = stroke.size * width
                    context.strokeStyle = stroke.color
                    context.beginPath()
                    context.moveTo(points[0] * width, points[1] * height)
                    for (let i = 2; i < points.length; i += 2)
                        context.lineTo(points[i] * width, points[i+1] * height)
                    context.stroke()
                }
            }
        }
        MouseArea {
            anchors.fill: parent; enabled: pad.drawing; preventStealing: true
            onPressed: mouse => {
                const x = mouse.x / width
                const y = mouse.y / height
                pad.strokes = pad.strokes.concat([{points:[x,y,x + 0.0001,y], color:pad.color.toString(), size:pad.pen / width}])
            }
            onPositionChanged: mouse => {
                if (!pressed || !pad.strokes.length) return
                pad.strokes[pad.strokes.length - 1].points.push(mouse.x / width, mouse.y / height)
                ink.requestPaint()
            }
            onReleased: pad.edited()
            onCanceled: pad.edited()
        }
    }
}
