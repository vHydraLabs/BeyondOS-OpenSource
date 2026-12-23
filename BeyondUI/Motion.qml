pragma Singleton
import QtQuick

// Motor de movimiento de BeyondOS: todas las duraciones, curvas, resortes, distancias y
// escalonados salen de acá. Los ajustes del usuario (Ajustes → Animaciones) viven en Theme.options.
QtObject {
    id: motion
    readonly property string version: "Motion 2.0"

    readonly property string style: Theme.options.motionStyle || "beyond"
    readonly property var styles: [
        {key: "beyond", name: "Beyond", note: "Lo mejor de todos"},
        {key: "ios", name: "iOS / visionOS", note: "Resortes, cristal y vecinos"},
        {key: "material", name: "Material", note: "Ondas y contenedores"},
        {key: "hyper", name: "HyperOS / OriginOS", note: "Vecinos que saltan"},
        {key: "nothing", name: "Nothing", note: "Matriz de puntos"},
        {key: "cards", name: "webOS / Windows Phone", note: "Páginas en turnstile"},
        {key: "desktop", name: "Compiz / KDE", note: "Cubo y gelatina"},
        {key: "console", name: "PlayStation / Switch", note: "Foco que respira"}
    ]

    // 0 expresiva, 1 normal, 2 reducida, 3 desactivada. «Reducir movimiento» nunca permite más que reducida.
    readonly property int intensity: {
        const chosen = Theme.options.motionIntensity || 0
        return Theme.options.reduceMotion ? Math.max(2, chosen) : chosen
    }
    readonly property bool off: intensity >= 3
    readonly property bool reduced: intensity >= 2
    // Cuánto desplazan, escalan y giran las cosas respecto del diseño expresivo.
    readonly property real amount: [1, 0.6, 0.12, 0][intensity]
    // En PC todo va un 50 % más rápido sobre la velocidad elegida.
    readonly property real speed: Math.max(0.5, Math.min(2, Theme.options.motionSpeed || 1))
        * (Theme.shell && Theme.shell.desktopMode === true ? 1.5 : 1)

    // Calidad gráfica. En automático decide el equipo y, si los cuadros caen, baja sola.
    readonly property string qualitySetting: Theme.options.motionQuality || "auto"
    property string measured: "high"
    property bool software: GraphicsInfo.api === GraphicsInfo.Software
    readonly property string quality: qualitySetting !== "auto" ? qualitySetting
        : software || Theme.profile === "economy" ? "low" : measured
    readonly property bool lowQuality: quality === "low"
    readonly property bool highQuality: quality === "high"

    function ms(base) { return off ? 1 : Math.max(1, Math.round(base * (reduced ? 0.55 : 1) / speed)) }
    // Retraso del elemento «index» en una aparición escalonada (con tope: las listas largas no esperan).
    function stagger(index, step) { return reduced ? 0 : ms(Math.min(index, 14) * (step || 34)) }
    function dist(px) { return px * amount }

    // Duraciones (ms a velocidad 1)
    readonly property int tap: ms(110)
    readonly property int quick: ms(180)
    readonly property int base: ms(320)
    readonly property int app: ms(460)
    readonly property int showy: ms(900)

    // Curvas Easing.BezierSpline
    readonly property var emphasized: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0]
    readonly property var decelerate: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    readonly property var accelerate: [0.3, 0.0, 0.8, 0.15, 1.0, 1.0]
    readonly property var overshoot: reduced ? decelerate : [0.3, 1.0 + 0.45 * amount, 0.55, 1.0, 1.0, 1.0]
    readonly property var glide: [0.32, 0.72, 0.18, 1.0, 1.0, 1.0]

    // Resortes para SpringAnimation: {spring, damping, mass}
    readonly property real extraDamping: reduced ? 0.6 : intensity === 1 ? 0.1 : 0
    readonly property var snappy: ({spring: 5.2 * speed, damping: Math.min(1, 0.36 + extraDamping), mass: 1})
    readonly property var bouncy: ({spring: 4.2 * speed, damping: Math.min(1, 0.24 + extraDamping), mass: 1})
    readonly property var gentle: ({spring: 2.8 * speed, damping: Math.min(1, 0.33 + extraDamping), mass: 1})

    // Onda de vecinos: quien abre o cierra algo la publica; el inicio aparta sus íconos.
    signal impulse(point at, real strength)
    // Repeticiones desde la galería de Ajustes.
    signal replay(string effect)

    // Un resorte subamortiguado normalizado: arranca en 0, golpea y vuelve a 0.
    function wobble(t, cycles, decay) {
        return t <= 0 || t >= 1 ? 0 : Math.exp(-(decay || 3.2) * t) * Math.sin(t * Math.PI * 2 * (cycles || 1.5)) * (1 - t)
    }
    // 0 → 1 con rebote, para interpolar a mano una entrada ya muestreada en t (0..1).
    function back(t, overshootAmount) {
        const s = (overshootAmount === undefined ? 1.7 : overshootAmount) * amount
        const u = Math.max(0, Math.min(1, t)) - 1
        return 1 + u * u * ((s + 1) * u + s)
    }
}
