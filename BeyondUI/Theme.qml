pragma Singleton
import QtQuick
import "Strings.js" as Strings

QtObject {
    property var shell
    property Item texture
    // Qt requires a valid sampler even for a purely translucent material.
    readonly property Item blank: ShaderEffectSource {
        visible: false; live: false; width: 1; height: 1
        textureSize: Qt.size(1,1)
        sourceItem: Rectangle { width: 1; height: 1; color: 'transparent' }
    }
    property string profile: load("graphics", "balanced")
    // Only the strip behind a moving bar is live. Keep at least one texel per logical pixel.
    readonly property real bandReduction: profile === "performance" ? 0.75 : 1
    readonly property var defaults: ({
        amoled:true, pauseLocked:true, homeOrder:[], hiddenApps:[], storeApps:[], layoutLocked:false, roundIcons:false, clockOffset:[0,0], widgetOffset:[0,0], slots:{}, autoAccent:true, widgetOff:false, iconStyle:0, widget:0, accent:"#ffa257", wallpaper:asset("assets/wallpapers/lago.jpg"), adaptive:false, outdoor:false, aod:false, aodPc:true, iconSize:1,
        folders:false, exchange:0, fingerprint:"B", animation:0, sounds:[0,1,2],
        badges:true, alerts:true, lockContent:false, iconPixels:0, showIconLabels:true, dockRadius:30,
        lockClock:{face:6, tone:8, size:0.9, horizontal:0.5, vertical:0, filter:0, blur:0.6},
        lockWidgets:["weather","battery","calc","clock"], dateFormat:0, lockShortcuts:["torch","camera"],
        theme:"dark", lang:"es", glassClarity:0.5, reduceMotion:false, reduceBright:false, bounce:0.5,
        motionStyle:"beyond", motionIntensity:0, motionSpeed:1, motionQuality:"auto", motionFps:false
    })
    property var options: withBundled(Object.assign({}, defaults, load("appearance", {})))
    // Ajustes guardados que apuntan a un fondo que ya no viene incluido vuelven al fondo por defecto.
    function withBundled(settings) {
        if (/\/assets\/(mountain\.jpg|wallpapers\/(?!lago\.jpg))/.test(settings.wallpaper || ""))
            return Object.assign({}, settings, {wallpaper: asset("assets/wallpapers/lago.jpg"), adaptive: false})
        return settings
    }
    // Wallpaper gallery shared with the lock screen: [name, preview, stored url ("" = default), adaptive]
    function asset(path) { return Qt.resolvedUrl("../" + path).toString() }
    readonly property var wallpapers: [
        ["Ondas", asset("wallpaper.jpg"), "", false], ["Lago", asset("assets/wallpapers/lago.jpg"), asset("assets/wallpapers/lago.jpg"), false]
    ]
    // iOS 27 style slider: 0 = frosted and tinted, 1 = clear. 0.5 keeps the original look.
    readonly property real glassFactor: 0.35 + 1.3 * (1 - Math.max(0, Math.min(1, options.glassClarity)))
    readonly property real brightness: options.reduceBright ? 0.4 : 1
    // ColorOS style flexible feedback: scales spring damping (1 = original).
    readonly property real damper: options.reduceMotion ? 8 : (0.12 + 0.4 * (1 - Math.max(0, Math.min(1, options.bounce)))) / 0.32
    // Wallpaper brightness grid (row-major, 0..1) sampled by device.palette(); drives per-element ink on home/lock.
    property var lumaGrid: []
    readonly property int lumaCols: 8
    readonly property int lumaRows: 12
    readonly property bool onWallpaper: !light && !!shell && (shell.locked || shell.current < 0)
    // Mean wallpaper brightness behind a rectangle given in 0..1 window fractions.
    function backdropLuma(x, y, w, h) {
        const cx0 = Math.max(0, Math.min(lumaCols - 1, Math.floor(x * lumaCols)))
        const cx1 = Math.max(cx0, Math.min(lumaCols - 1, Math.floor((x + w) * lumaCols)))
        const cy0 = Math.max(0, Math.min(lumaRows - 1, Math.floor(y * lumaRows)))
        const cy1 = Math.max(cy0, Math.min(lumaRows - 1, Math.floor((y + h) * lumaRows)))
        let sum = 0, n = 0
        for (let j = cy0; j <= cy1; j++)
            for (let i = cx0; i <= cx1; i++) { sum += lumaGrid[j * lumaCols + i] || 0; n++ }
        return n ? sum / n : 0
    }
    // Wallpaper brightness (0..1) behind an item, or -1 when not over the wallpaper / not sampled yet.
    // Horizontal position wraps by one screen width so items on other home pages read the same columns.
    function lumaAt(item) {
        if (!onWallpaper || !item || lumaGrid.length < lumaCols * lumaRows || !shell.width || !shell.height) return -1
        const p = item.mapToItem(null, 0, 0)
        const x = ((p.x % shell.width) + shell.width) % shell.width
        return backdropLuma(x / shell.width, p.y / shell.height, item.width / shell.width, item.height / shell.height)
    }
    // Ink for an item over the wallpaper: white, unless the wallpaper behind it (after the glass veil darkens
    // it: 0.67 at most) is still nearly pure white. Anywhere else (apps, no sample yet) it is the normal theme text colour.
    function inkFor(item, veil) {
        const luma = lumaAt(item)
        if (luma < 0) return text
        return luma * (1 - (veil === undefined ? 0.33 : veil)) > 0.64 ? "#15161a" : "white"
    }
    function glassTint(c, adapt) {
        if (light && adapt !== false && c.r + c.g + c.b < 0.9) return Qt.rgba(1, 1, 1, Math.min(0.92, 0.25 + c.a * glassFactor * 0.75))
        return Qt.rgba(c.r, c.g, c.b, Math.min(1, c.a * glassFactor))
    }
    function damping(base) { return Math.min(1, base * damper) }
    // iOS 27 style motion tokens: durations collapse under Reduce Motion; curves are shared by every app.
    function motion(ms) { return Motion.ms(ms) }
    readonly property int motionFast: motion(180)
    readonly property int motionBase: motion(300)
    readonly property int motionSlow: motion(460)
    readonly property real overshoot: options.reduceMotion ? 0 : 0.35 + 0.6 * Math.max(0, Math.min(1, options.bounce))
    readonly property int iconPixels: options.iconPixels || [53,65,74][options.iconSize]
    property var history: load("appearances", [])
    property var pair: load("currencyPair", ["USD","PYG"])
    function exchange(value, rates) {
        const amount = Number(String(value).replace(",","."))
        if (!rates[pair[0]] || !rates[pair[1]] || !isFinite(amount) || value === "") return "—"
        const result = amount * rates[pair[1]] / rates[pair[0]]
        return result.toLocaleString(Qt.locale("es_PY"), "f", Math.abs(result) < 0.01 && result ? 6 : 2)
    }
    readonly property bool lightChosen: options.theme === "light" || (options.theme === "auto" && clockHour >= 7 && clockHour < 19)
    // Home and lock screen sit on the wallpaper, so they keep the dark glass look; only open apps switch to light.
    property bool forceDark: false   // pages drawn over a photo/sky (Weather) keep light-on-dark text
    readonly property bool light: lightChosen && !forceDark && !!shell && shell.current >= 0 && !shell.locked
    property int clockHour: new Date().getHours()
    readonly property Timer hourTick: Timer { interval: 60000; running: options.theme === "auto"; repeat: true; onTriggered: clockHour = new Date().getHours() }
    readonly property string lang: options.lang || "es"
    readonly property var locale: Qt.locale({es:"es_ES", en:"en_US", pt:"pt_BR", fr:"fr_FR", de:"de_DE"}[lang] || "es_ES")
    readonly property string longDate: ({es:"dddd d 'de' MMMM", de:"dddd, d. MMMM"})[lang] || "dddd d MMMM"
    function tr(text) { return Strings.tr(lang, text) }
    readonly property color background: light ? "#f2f3f7" : options.amoled ? "black" : options.outdoor ? "#080809" : "#18181a"
    readonly property color surface: light ? "#f0ffffff" : options.outdoor ? "#262628" : options.amoled ? "#e4151517" : "#e42b2b2d"
    readonly property color control: light ? "#d8e4e6ee" : options.outdoor ? "#454548" : options.amoled ? "#ce222225" : "#ce39393c"
    readonly property color divider: light ? "#1a000000" : options.outdoor ? "#38ffffff" : "#1affffff"
    readonly property color secondary: light ? "#5c5f69" : options.outdoor ? "#f5f5f7" : "#bbbbc1"
    readonly property color muted: light ? "#7d808a" : options.outdoor ? "#e0e0e3" : "#98989f"
    readonly property color primary: light ? "#15161a" : "#f7f7f8"
    readonly property color text: light ? "#15161a" : "white"
    readonly property color accent: options.accent
    readonly property color danger: "#ff8c85"
    readonly property string font: "Plus Jakarta Sans"
    function scrollView(body) {
        for (let i = 0; i < body.children.length; i++) {
            const child = body.children[i]
            if (child instanceof Flickable && child.visible && child.flickableDirection !== Flickable.HorizontalFlick)
                return child
        }
        return null
    }
    function fold(value) {
        return value.trim().toLowerCase().replace(/[áà]/g,"a").replace(/[éè]/g,"e").replace(/[íì]/g,"i")
            .replace(/[óò]/g,"o").replace(/[úùü]/g,"u")
    }
    function configure(settings) {
        // Cambiar fondo o tema se revela en círculo desde donde se tocó.
        const repaint = (settings.wallpaper !== undefined && settings.wallpaper !== options.wallpaper)
            || (settings.theme !== undefined && settings.theme !== options.theme)
        if (repaint && shell && typeof shell.revealChange === "function") shell.revealChange(() => apply(settings))
        else apply(settings)
    }
    function apply(settings) {
        const updated = withBundled(Object.assign({}, options, settings))
        if (JSON.stringify(updated) === JSON.stringify(options)) return
        if (save("appearance", updated)) {
            history = [{date:Date.now(), value:options}].concat(history).slice(0,8)
            save("appearances", history)
            options = updated
        }
    }

    function load(key, fallback) {
        const text = library.read(key)
        if (!text) return fallback
        try { return JSON.parse(text) }
        catch (error) { return fallback }
    }
    function save(key, value) {
        return library.write(key, JSON.stringify(value))
    }
    function two(number) {
        return String(number).padStart(2, "0")
    }
    function fileSize(size) {
        if (size < 1024) return size + " B"
        if (size < 1048576) return Math.ceil(size / 1024) + " KB"
        if (size < 1073741824) return (size / 1048576).toFixed(1) + " MB"
        return (size / 1073741824).toFixed(1) + " GB"
    }
    function duration(ms) {
        const s = Math.max(0, Math.floor(ms / 1000))
        return Math.floor(s / 60) + ":" + two(s % 60)
    }
    function weatherIcon(code) {
        const n = Number(code)
        if (n === 113) return "sun"
        if (n === 116) return "cloud-sun"
        if ([143, 248, 260].indexOf(n) >= 0) return "cloud-fog"
        if ([200, 386, 389, 392, 395].indexOf(n) >= 0) return "cloud-lightning"
        if ([179, 182, 185, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].indexOf(n) >= 0)
            return "cloud-snow"
        if (n >= 176) return "cloud-rain"
        return "cloud"
    }
}
