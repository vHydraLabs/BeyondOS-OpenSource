import QtQuick

// Aloja un panel (buscador, cajón, multitarea, avisos) y lo mantiene vivo hasta que
// termina de salir. Un Loader con active: condición lo destruía antes de animar.
// El panel recibe «reveal» (0..1) si declara esa propiedad; si no, el host lo anima.
Item {
    id: host
    property bool open: false
    property Component sourceComponent
    property string motion: "sheet"      // sheet: sube desde abajo · drop: cae desde arriba · zoom
    property real reveal: 0
    // Mientras se arrastra un gesto, quien lo conduce fija «reveal» directamente.
    property bool driven: false
    readonly property alias item: loader.item
    visible: reveal > 0.001
    onOpenChanged: if (!driven) settle()
    onDrivenChanged: if (!driven) settle()
    Component.onCompleted: if (open) settle()
    function settle() {
        run.stop()
        run.from = reveal
        run.to = open ? 1 : 0
        run.duration = open ? Motion.ms(520) : Motion.ms(300)
        run.easing.bezierCurve = open ? Motion.overshoot : Motion.accelerate
        run.start()
    }
    NumberAnimation { id: run; target: host; property: "reveal"; easing.type: Easing.BezierSpline }
    Loader {
        id: loader
        width: parent.width; height: parent.height
        active: host.open || host.reveal > 0.001
        sourceComponent: host.sourceComponent
        enabled: host.open
        onLoaded: if (item.reveal !== undefined) item.reveal = Qt.binding(() => host.reveal)
        opacity: Math.max(0, Math.min(1, host.reveal * 1.7))
        readonly property real away: 1 - host.reveal
        y: host.motion === "sheet" ? away * height * 0.55 * Motion.amount
         : host.motion === "drop" ? -away * height * 0.45 * Motion.amount : 0
        scale: host.motion === "zoom" ? 1 + away * 0.22 * Motion.amount : 1 - away * 0.08 * Motion.amount
        transformOrigin: host.motion === "drop" ? Item.Top : host.motion === "sheet" ? Item.Bottom : Item.Center
    }
}
