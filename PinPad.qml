import QtQuick
import QtMultimedia
import "BeyondUI"

Item {
    id: pad
    required property Item backdrop
    required property real progress
    onEnabledChanged: if (!enabled) {
        verify.stop()
        code = ""
        error = ""
        scanning = false
    }
    property string code: ""
    property string error: ""
    property bool scanning: false
    signal verified()
    signal cancel()
    readonly property int animation: Theme.options.animation

    function add(digit) {
        if (!enabled || code.length >= 4) return
        error = ""
        code += digit
        if (code.length === 4) verify.restart()
    }
    Timer { id: verify; interval: 110; onTriggered: if (pad.enabled && pad.code.length === 4) device.verify(pad.code) }
    Connections {
        target: device
        function onUnlocked() { if (pad.enabled && pad.code.length === 4) pad.verified() }
        function onLockError(reason) {
            pad.error = reason
            pad.code = ""
            shake.restart()
        }
        function onFingerprintDone(matched) {
            if (!pad.scanning) return
            pad.scanning = false
            if (matched) pad.verified()
            else pad.error = "Huella no reconocida. Usa tu PIN."
        }
    }
    focus: true
    Keys.onPressed: event => {
        if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) add(String(event.key - Qt.Key_0))
        else if (/^[0-9]$/.test(event.text)) add(event.text)
        else if (event.key === Qt.Key_Backspace) { verify.stop(); code = code.slice(0,-1) }
        else if (event.key === Qt.Key_Escape) cancel()
        else return
        event.accepted = true
    }
    GlassCard {
        anchors.fill: parent
        opacity: pad.progress
        radius: 0; shadow: false; source: pad.backdrop; tint: "#68000000"; refraction: 0; highlight: 0
        MouseArea { anchors.fill: parent }
    }
    Column {
        id: keys
        anchors.centerIn: parent; spacing: Math.max(8, Math.min(20, pad.height * 0.028))
        opacity: pad.progress
        scale: 0.86 + pad.progress * 0.14
        transform: Translate {
            id: slide
            y: (1 - pad.progress) * pad.height * 0.19
        }
        Glyph { width: 26; anchors.horizontalCenter: parent.horizontalCenter; symbol: "lock-simple"; opacity: 0.9 }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(pad.width - 52, numbers.width + 24)
            horizontalAlignment: Text.AlignHCenter; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12
            text: pad.error || Theme.tr("Introduce el código")
            color: pad.error ? Theme.danger : "white"; font.pixelSize: pad.error ? 16 : 21; font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: 180 } }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 22
            transform: Translate { id: shift }
            SequentialAnimation {
                id: shake; running: false
                NumberAnimation { target: shift; property: "x"; to: -16; duration: 55 }
                NumberAnimation { target: shift; property: "x"; to: 14; duration: 70 }
                NumberAnimation { target: shift; property: "x"; to: 0; duration: 120 }
            }
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    width: 13; height: 13; radius: 6.5; border.width: 1.5; border.color: "#e6ffffff"
                    color: index < pad.code.length ? "white" : "transparent"
                    scale: index < pad.code.length ? 1.18 : 1
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Behavior on scale { SpringAnimation { spring: 7; damping: 0.28; epsilon: 0.003 } }
                }
            }
        }
        Grid {
            id: numbers
            columns: 3; columnSpacing: 22; rowSpacing: 16; anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: ["1","2","3","4","5","6","7","8","9","finger","0","delete"]
                GlassButton {
                    id: key
                    required property string modelData
                    readonly property bool finger: modelData === "finger"
                    required property int index
                    readonly property real reveal: Math.max(0, Math.min(1, (pad.progress - Math.floor(index / 3) * 0.115) / 0.655))
                    width: Math.min(82, (pad.width - 102) / 3, (pad.height - 215) / 4.65); height: width
                    radius: width / 2
                    opacity: reveal
                    scale: (pressed ? 0.94 : 1) * (0.7 + 0.3 * reveal)
                    Behavior on scale { SpringAnimation { spring: 9; damping: 0.5; epsilon: 0.002 } }
                    Accessible.name: finger ? Theme.tr("Huella") : modelData === "delete" ? Theme.tr("Borrar") : modelData
                    transform: Translate { y: (1 - key.reveal) * 28 - Math.sin(key.reveal * Math.PI) * 5 }
                    source: pad.backdrop; tint: finger || modelData === "delete" ? "#30000000" : "#46ffffff"; tintEnd: finger || modelData === "delete" ? "#40000000" : "#38ffffff"; highlight: 0.7; shadow: false
                    readonly property bool digit: !finger && modelData !== "delete"
                    readonly property string letters: ({"2":"ABC","3":"DEF","4":"GHI","5":"JKL","6":"MNO","7":"PQRS","8":"TUV","9":"WXYZ"})[modelData] || ""
                    label: finger ? Theme.options.fingerprint : ""
                    symbol: modelData === "delete" ? "backspace" : ""
                    fontSize: 23
                    Rectangle {
                        anchors.fill: parent; radius: width / 2; color: "white"
                        opacity: key.pressed ? 0.42 : 0
                        Behavior on opacity { NumberAnimation { duration: key.pressed ? 30 : 420; easing.type: Easing.OutCubic } }
                    }
                    Column {
                        visible: key.digit
                        anchors.centerIn: parent; spacing: -2
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: key.modelData; font.pixelSize: Math.round(key.width * 0.45); font.weight: Font.Light
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: key.letters !== ""; text: key.letters
                            font.pixelSize: Math.max(9, Math.round(key.width * 0.13)); font.weight: Font.DemiBold
                            font.letterSpacing: 2; opacity: 0.85
                        }
                    }
                    Rectangle {
                        visible: key.finger && pad.scanning
                        anchors.centerIn: parent; width: parent.width; height: width; radius: width / 2
                        border.width: 2; border.color: Theme.accent; color: "transparent"
                        SequentialAnimation on scale {
                            running: key.finger && pad.scanning && pad.animation !== 2
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.75; to: pad.animation === 0 ? 1.26 : 1.07; duration: pad.animation === 0 ? 800 : 310 }
                            NumberAnimation { to: 0.8; duration: 300 }
                        }
                        Rectangle {
                            visible: pad.animation === 2; x: parent.width / 2 - 5; y: -4
                            width: 10; height: 10; radius: 5; color: Theme.accent
                        }
                        RotationAnimation on rotation { running: key.finger && pad.scanning && pad.animation === 2; from: 0; to: 360; loops: Animation.Infinite; duration: 1000 }
                    }
                    onClicked: {
                        if (finger) {
                            pad.scanning = true
                            if (tone.source.toString()) tone.play()
                            device.fingerprint()
                        } else if (modelData === "delete") {
                            verify.stop()
                            pad.code = pad.code.slice(0,-1)
                        } else pad.add(modelData)
                    }
                }
            }
        }
        GlassButton { anchors.horizontalCenter: parent.horizontalCenter; label: Theme.tr("Cancelar"); source: pad.backdrop; tint: "#80000000"; highlight: 0.45; onClicked: pad.cancel() }
    }
    SoundEffect {
        id: tone
        readonly property int choice: Theme.options.sounds[pad.animation]
        source: choice ? "assets/tone" + choice + ".wav" : ""
        volume: 0.4
    }
}
