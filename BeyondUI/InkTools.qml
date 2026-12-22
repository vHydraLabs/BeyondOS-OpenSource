import QtQuick

Row {
    id: tools
    required property InkPad pad
    spacing: 6
    Repeater {
        model: ["#e34750","#ffb82f","#30b98d","#2772df","#191e31","#ffffff"]
        GlassButton {
            required property string modelData
            width: 33; height: 33; tint: modelData; highlight: 0.38
            anchors.verticalCenter: parent.verticalCenter
            symbol: tools.pad.color.toString() === modelData ? "check" : ""
            ink: modelData === "#ffffff" ? "#162337" : "white"; iconSize: 18
            onClicked: tools.pad.color = modelData
        }
    }
    GlassButton {
        width: 40; height: 40
        label: tools.pad.pen === 4 ? "4" : "9"
        onClicked: tools.pad.pen = tools.pad.pen === 4 ? 9 : 4
    }
    GlassButton { width: 40; height: 40; symbol: "arrow-counter-clockwise"; enabled: tools.pad.strokes.length > 0; onClicked: tools.pad.undo() }
}
