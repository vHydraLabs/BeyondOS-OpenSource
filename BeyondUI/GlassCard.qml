import QtQuick

Item {
    id: card
    // A surface with no explicit backdrop composites over its real parent.
    property Item source: null
    property vector4d sampleArea: Qt.vector4d(0,0,0,0)
    readonly property vector4d parentArea: parent && parent.width > 0 && parent.height > 0
        ? Qt.vector4d(x / parent.width, y / parent.height, width / parent.width, height / parent.height)
        : Qt.vector4d(0,0,0,0)
    property bool clearGlass: false
    property real radius: 26
    property color tint: source ? "#54000000" : Theme.surface
    property color tintEnd: tint
    property real refraction: 1.04
    property real highlight: source ? 0.82 : 0.32
    property bool shadow: radius > 0
    // Light theme turns dark glass into white glass; icons opt out so their glyphs keep contrast.
    property bool adaptTint: true
    property bool interactive: false
    readonly property bool pressed: tap.pressed
    property point touch: Qt.point(0.5, 0.5)
    signal clicked()
    signal held()

    implicitWidth: 160
    implicitHeight: 60
    // Presionado elástico: se hunde, se aplasta hacia el dedo y rebota al soltar.
    // La onda de luz sale desde el punto tocado (glass.frag).
    property real press: pressed ? 1 : 0
    Behavior on press {
        enabled: !Motion.off
        SpringAnimation { spring: Motion.bouncy.spring; damping: Motion.bouncy.damping; epsilon: 0.002 }
    }
    // Las superficies grandes se hunden menos que un botón.
    readonly property real give: Math.max(0.35, Math.min(1, 150 / Math.max(1, Math.max(width, height))))
    property real wave: 0
    onPressedChanged: if (pressed && !Motion.off) waveRun.restart()
    NumberAnimation { id: waveRun; target: card; property: "wave"; from: 0.02; to: 1; duration: Motion.ms(560); easing.type: Easing.OutCubic }
    transform: [
        Scale {
            origin.x: card.width / 2; origin.y: card.height / 2
            xScale: 1 - 0.09 * card.press * card.give * Math.max(0.25, Motion.amount)
            yScale: xScale
        },
        Scale {
            origin.x: card.width * card.touch.x
            origin.y: card.height * card.touch.y
            xScale: 1 + 0.07 * card.press * card.give * Motion.amount
            yScale: 1 - 0.07 * card.press * card.give * Motion.amount
        }
    ]

    BorderImage {
        visible: card.shadow && Theme.profile !== "economy"
        anchors.fill: parent
        anchors.margins: -16
        readonly property int corner: Math.min(44, Math.round(Math.min(card.width, card.height, card.radius * 2) / 2))
        border { left: 16 + corner; right: 16 + corner; top: 16 + corner; bottom: 16 + corner }
        source: visible ? "image://icon/shadow:96:96:" + corner : ""
        opacity: 0.32
    }
    ShaderEffect {
        anchors.fill: parent
        property var source: card.source || Theme.blank
        property size dims: Qt.size(width, height)
        property real radius: card.radius
        property color tint: Theme.glassTint(card.tint, card.adaptTint)
        property color tintEnd: Theme.glassTint(card.tintEnd, card.adaptTint)
        property real bend: card.refraction
        property real clearGlass: card.clearGlass || !card.source ? 1 : 0
        property vector4d sampleArea: card.source instanceof GlassBand ? card.source.paddedArea(card.sampleArea) : card.sampleArea
        // Compensate for display scale when sampling the filtered levels behind labels.
        property real haze: card.source instanceof GlassBand
            ? 1.6 + Math.log(Math.max(1, Screen.devicePixelRatio) * card.source.factor) / Math.LN2 : 0
        property real shine: card.highlight * 0.4 * Theme.brightness
        property real press: card.pressed ? 1 : 0
        property real wave: card.wave
        property real waveAmp: card.interactive && !Motion.off ? (Motion.style === "material" ? 1.25 : 0.9) : 0
        property point touch: card.touch
        property real zoom: card.source ? card.source.zoom : 1
        Behavior on press { NumberAnimation { duration: 110 } }
        vertexShader: "../glass.vert.qsb"
        fragmentShader: "../glass.frag.qsb"
    }
    TapHandler {
        id: tap
        enabled: card.interactive
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onPressedChanged: if (pressed)
            card.touch = Qt.point(point.position.x / card.width, point.position.y / card.height)
        onPointChanged: if (pressed)
            card.touch = Qt.point(point.position.x / card.width, point.position.y / card.height)
        onTapped: card.clicked()
        onLongPressed: card.held()
    }
}
