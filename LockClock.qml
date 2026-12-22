import QtQuick
import "BeyondUI"

Item {
    id: face
    required property Item backdrop
    required property string weather
    required property bool motion
    required property string time
    required property bool editing
    signal done()
    signal widgetsRequested()
    signal stylesRequested()
    // Icons of the lock widgets shown inside the outlined widget slot, and the wallpaper filter names (swipe bar).
    property var widgetIcons: []
    property var filterNames: []
    readonly property real blurAmount: config.blur === undefined ? 0.6 : config.blur
    property real blurRow: filterNames[filter] === "Desenfoque" ? 1 : 0
    Behavior on blurRow { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    readonly property int filter: Math.max(0, Math.min(Math.max(0, filterNames.length - 1), config.filter || 0))
    // Apple "New York" (iOS 16 lock screen serif) first; closest open serifs after it.
    readonly property string serif: "New York"
    readonly property var serifFallback: ["New York", "Source Serif 4", "Noto Serif Display", "Noto Serif", "Georgia", "DejaVu Serif", "serif"]
    readonly property var styles: [
        ["Clásica", Theme.font, Font.DemiBold, 1, 1],
        ["Larga", Theme.font, Font.Bold, 0.76, 1.45],
        ["Estirada", Theme.font, Font.ExtraBold, 1.24, 0.87],
        ["Elegante", serif, Font.Medium, 1, 1],
        ["Fina", Theme.font, Font.Light, 0.96, 1.12],
        ["Digital", "DejaVu Sans Mono", Font.Bold, 0.94, 1],
        // Stacked HH over MM, tall and narrow, translucent (iOS 26 / ColorOS 17 style)
        ["Vertical", Theme.font, Font.Medium, 1.0, 0.94, true]
    ]
    readonly property bool stacked: chosen[5] === true
    readonly property var parts: String(time).split(":")
    // Clock colours: index 0 keeps the original white. Date and clock share the same tone.
    readonly property var tones: ["#ffffff", "#ffa257", "#ff6b6b", "#ffd75e", "#7be495", "#6ec1ff", "#c79bff", "#ff8fcf", "#b4d6ff"]
    readonly property color tint: tones[Math.min(tones.length - 1, Math.max(0, config.tone || 0))]
    property var draft: ({})
    onEditingChanged: if (editing) draft = Object.assign({}, Theme.options.lockClock)
    readonly property var config: editing && draft.face !== undefined ? draft : Theme.options.lockClock
    readonly property var chosen: styles[config.face]
    function update(patch) { draft = Object.assign({}, draft, patch) }
    readonly property real topInset: Math.max(68, height * 0.10)
    readonly property real limit: Math.max(topInset + 100, Math.min(height * 0.53, height - 330 - 38 * blurRow))
    // Everything attached to the clock (date above, widgets below) is derived from its box.
    readonly property real shortcutsY: bounds.y + bounds.height + 10
    readonly property real bx: bounds.x
    readonly property real bw: bounds.width
    readonly property real bh: bounds.height
    readonly property real dateY: bounds.y - 14
    readonly property real centerX: bounds.x + bounds.width / 2
    readonly property real centerY: bounds.y + bounds.height / 2
    readonly property real fontPx: Math.round(base)
    // Stacked face: two lines must fit the free height, so size from height instead of width.
    readonly property real stackedBase: Math.min(width * 0.74, (limit - topInset) / 1.7) * (0.72 + 0.4 * (editing && editor.item ? editor.item.preview : config.size))
    readonly property real stretchX: chosen[3]
    readonly property real stretchY: chosen[4]
    readonly property real factor: 0.55 + 0.58 * (editing && editor.item ? editor.item.preview : config.size)
    readonly property real base: stacked ? stackedBase : Math.min(118, width * 0.28, height * 0.136) * factor
    function clamp(value) { return Math.min(1,Math.max(0,value)) }
    Item {
        id: bounds
        z: 1   // above the editor overlay, so the clock can be dragged and tapped
        readonly property real roomX: Math.max(0, face.width - width - 24)
        readonly property real roomY: Math.max(0, face.limit - height)
        width: Math.min(face.width - 24, digits.implicitWidth * face.chosen[3])
        height: Math.min(face.limit - face.topInset, digits.implicitHeight * face.chosen[4])
        x: 12 + roomX * face.config.horizontal
        y: face.topInset + (roomY - face.topInset) * face.config.vertical
        Rectangle {
            anchors.fill: parent; radius: 22; visible: face.editing
            color: drag.pressed ? "#25ffffff" : "#0a000000"
            border.width: 1; border.color: "#b0ffffff"
        }
        WeatherTime {
            id: digits
            text: face.stacked ? face.parts[0] + "\n" + face.parts[1] : face.time
            color: face.tint
            opacity: face.stacked ? 0.78 : 1
            lineHeight: face.stacked ? 0.8 : 1.0
            horizontalAlignment: Text.AlignHCenter
            icon: face.weather; motion: face.motion
            backdrop: face.backdrop
            area: Qt.vector4d(bounds.x / face.width, bounds.y / face.height,
                              bounds.width / face.width, bounds.height / face.height)
            font.family: face.chosen[1]; font.weight: face.chosen[2]
            font.pixelSize: Math.round(face.base)
            font.letterSpacing: face.stacked ? 0 : -face.base * 0.035
            leftPadding: 6; rightPadding: 6
            transform: Scale {
                xScale: bounds.width / Math.max(1,digits.width)
                yScale: bounds.height / Math.max(1,digits.height)
            }
        }
        MouseArea {
            id: drag
            enabled: face.editing
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point start
            property bool moved: false
            onPressed: mouse => { start = Qt.point(mouse.x, mouse.y); moved = false }
            onClicked: if (!moved) face.stylesRequested()
            onPositionChanged: mouse => {
                if (!moved && Math.abs(mouse.x - start.x) + Math.abs(mouse.y - start.y) < 10) return
                moved = true
                const p = mapToItem(face, mouse.x - start.x, mouse.y - start.y)
                const x = face.clamp((p.x - 12) / Math.max(1, bounds.roomX))
                const y = face.clamp((p.y - face.topInset) / Math.max(1, bounds.roomY - face.topInset))
                face.update({horizontal:x,vertical:y})
            }
        }
    }
    Loader {
        id: editor
        property real reveal: face.editing ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        active: face.editing || reveal > 0
        enabled: face.editing
        opacity: reveal
        anchors.fill: parent
        sourceComponent: Item {
            readonly property real preview: sizeSlider.preview
            readonly property int count: face.styles.length
            function go(step) { face.update({face: (face.config.face + step + count) % count}) }
            function filterStep(step) {
                const n = face.filterNames.length
                if (n > 0) face.update({filter: ((face.filter + step) % n + n) % n})
            }
            // Swipe sideways to change the wallpaper filter (the "Dynamic" bar); the bottom strip is left to the shortcut buttons
            MouseArea {
                x: 0; y: 0; width: parent.width; height: parent.height - 112; z: -1
                property real sx: 0
                onPressed: mouse => sx = mouse.x
                onReleased: mouse => { if (mouse.x - sx > 50) filterStep(-1); else if (mouse.x - sx < -50) filterStep(1) }
            }
            // Outlined slots, as in the iOS editor: date above the clock, widget row below
            Rectangle {
                x: bounds.x; width: bounds.width; y: face.shortcutsY; height: 64; radius: 18
                color: "#12ffffff"; border.width: 1; border.color: "#70ffffff"
                Label { anchors.centerIn: parent; visible: face.widgetIcons.length === 0; text: "+  " + Theme.tr("AÑADIR WIDGETS"); font.pixelSize: 11; font.weight: Font.Bold; opacity: 0.8 }
                Row {
                    anchors.centerIn: parent; spacing: 16
                    Repeater { model: face.widgetIcons; Glyph { required property string modelData; width: 28; symbol: modelData } }
                }
                MouseArea { anchors.fill: parent; onClicked: face.widgetsRequested() }
            }
            GlassButton {
                x: 16; y: 16 - (1 - editor.reveal) * 34; width: 92; height: 38; source: face.backdrop
                label: Theme.tr("Cancelar"); onClicked: face.done()
            }
            GlassButton {
                x: parent.width - 108; y: 16 - (1 - editor.reveal) * 34; width: 92; height: 38; source: face.backdrop
                label: Theme.tr("Guardar"); selected: true
                onClicked: { Theme.configure({lockClock:face.draft}); face.done() }
            }
            // Wallpaper filter bar ("Dynamic"): swipe sideways or tap the dots
            Label {
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 236 - 38 * face.blurRow
                text: Theme.tr(face.filterNames[face.filter] || ""); font.pixelSize: 14; font.weight: Font.DemiBold
                style: Text.Raised; styleColor: "#90000000"
                transform: Translate { y: (1 - editor.reveal) * 110 }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 214 - 38 * face.blurRow; spacing: 8
                transform: Translate { y: (1 - editor.reveal) * 100 }
                Repeater {
                    model: face.filterNames.length
                    Rectangle {
                        required property int index
                        width: face.filter === index ? 18 : 7; height: 7; radius: 3.5; color: "white"
                        opacity: face.filter === index ? 1 : 0.4
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: face.update({filter:index}) }
                    }
                }
            }
            // Blur strength: only while the "Desenfoque" filter is selected
            Item {
                x: 28; y: parent.height - 222; width: parent.width - 56; height: 28
                opacity: face.blurRow; visible: opacity > 0.01
                Glyph { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 16; symbol: "drop" }
                Rectangle {
                    id: blurTrack
                    x: 28; width: parent.width - 28 - 14; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter
                    color: "#55ffffff"
                    Rectangle { width: parent.width * face.blurAmount; height: parent.height; radius: 2; color: "white" }
                    Rectangle { x: parent.width * face.blurAmount - 11; width: 22; height: 22; radius: 11; y: -9; color: "white" }
                }
                MouseArea {
                    x: blurTrack.x - 11; width: blurTrack.width + 22; height: parent.height
                    function set(mx) { face.update({blur: face.clamp((mx - 11) / Math.max(1, blurTrack.width))}) }
                    onPressed: mouse => set(mouse.x)
                    onPositionChanged: mouse => set(mouse.x)
                }
            }
            // Clock colours: one bare row, no card
            Row {
                x: 22; y: parent.height - 190; spacing: Math.max(3, (parent.width - 22 - 70 - 9 * 26) / 8)
                transform: Translate { y: (1 - editor.reveal) * 85 }
                Repeater {
                    model: face.tones
                    Rectangle {
                        required property int index
                        required property string modelData
                        width: 26; height: 26; radius: 13; color: modelData
                        border.width: (face.config.tone || 0) === index ? 3 : 1
                        border.color: (face.config.tone || 0) === index ? "white" : "#60ffffff"
                        scale: (face.config.tone || 0) === index ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Accessible.name: Theme.tr("Color ") + (index + 1); Accessible.role: Accessible.Button
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: face.update({tone:index}) }
                    }
                }
            }
            GlassButton {
                x: parent.width - 58; y: parent.height - 193 + (1 - editor.reveal) * 85; width: 32; height: 32
                symbol: "arrow-counter-clockwise"; iconSize: 16; source: face.backdrop
                Accessible.name: Theme.tr("Restablecer reloj")
                onClicked: face.draft = Object.assign({}, Theme.defaults.lockClock)
            }
            // Size: a single thin slider
            Item {
                id: sizeSlider
                x: 28; y: parent.height - 154; width: parent.width - 56; height: 28
                readonly property real preview: face.config.size
                transform: Translate { y: (1 - editor.reveal) * 70 }
                Glyph { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 14; symbol: "text-t" }
                Rectangle {
                    id: track
                    x: 26; width: parent.width - 26 - 40; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter
                    color: "#55ffffff"
                    Rectangle { width: parent.width * face.config.size; height: parent.height; radius: 2; color: "white" }
                    Rectangle {
                        x: parent.width * face.config.size - 11; width: 22; height: 22; radius: 11; y: -9; color: "white"
                    }
                }
                Glyph { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 22; symbol: "text-t" }
                MouseArea {
                    x: track.x - 11; width: track.width + 22; height: parent.height
                    function set(mx) { face.update({size: face.clamp((mx - 11) / Math.max(1, track.width))}) }
                    onPressed: mouse => set(mouse.x)
                    onPositionChanged: mouse => set(mouse.x)
                }
            }
        }
    }
}
