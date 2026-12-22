import QtQuick
import "../BeyondUI"

// Realistic animated sky. Everything is procedurally rendered once into sprites (volumetric cloud puffs with
// lit tops / shaded bellies, sun corona + god rays, shaded moon, rain streaks, soft flakes) and then animated.
Item {
    id: sky
    property string icon: "cloud"
    property bool night: false
    property bool running: true
    property real windKmh: 0          // sustained wind speed
    property real windFrom: 270       // meteorological direction the wind blows FROM (deg)
    readonly property real windMs: windKmh / 3.6
    // Smoothed so a data refresh eases the wind instead of snapping it
    property real windS: windMs
    Behavior on windS { NumberAnimation { duration: 2500; easing.type: Easing.InOutSine } }
    // +1 = blows toward screen-right, -1 = toward screen-left (west wind pushes east)
    readonly property real windSign: isNaN(windFrom) ? 1 : (-Math.sin(windFrom * Math.PI / 180) >= 0 ? 1 : -1)
    clip: true
    readonly property bool clear: icon === "sun"
    readonly property bool partly: icon === "cloud-sun"
    readonly property bool rain: icon === "cloud-rain" || icon === "cloud-lightning"
    readonly property bool snow: icon === "cloud-snow"
    readonly property bool fog: icon === "cloud-fog"
    readonly property bool storm: icon === "cloud-lightning"
    readonly property bool overcast: rain || snow || fog || icon === "cloud"
    readonly property bool low: Theme.profile === "performance" || Theme.profile === "economy"

    // [top, upper, lower, horizon]
    readonly property var palette: night
        ? (storm ? ["#05070d", "#0c111c", "#171e2c", "#252d3d"] : overcast ? ["#080b13", "#111826", "#1d2636", "#2a3447"]
                 : ["#02040e", "#071030", "#12245a", "#243c78"])
        : storm ? ["#1b1f27", "#2d333e", "#434b59", "#5f6877"]
        : rain ? ["#38424f", "#4d5a69", "#6b7a8b", "#8d9aa8"]
        : snow ? ["#7a8aa0", "#9aa9bc", "#c0ccda", "#dfe6ee"]
        : fog ? ["#7a8792", "#9ba7b1", "#bcc5cc", "#d9dfe3"]
        : icon === "cloud" ? ["#456a92", "#6a8fb4", "#9db8d1", "#cddce8"]
        : partly ? ["#1a62b8", "#3b86d6", "#7db9e8", "#cfe8f6"]
        : ["#0b57b4", "#2a7fd8", "#6db4ea", "#cbe6f7"]
    readonly property var cloudTone: night
        ? (overcast ? ["#59667c", "#343e52", "#161c29"] : ["#7d8db0", "#3f4e72", "#1b2440"])
        : storm ? ["#8e97a4", "#5a6370", "#313944"]
        : rain ? ["#c2cad3", "#8f9aa8", "#5b6672"]
        : snow ? ["#f6f9fc", "#d6dee9", "#a7b4c5"]
        : fog ? ["#eef1f3", "#cfd6db", "#a6b0b8"]
        : icon === "cloud" ? ["#eef3f8", "#bfcbd8", "#8394a8"]
        : ["#ffffff", "#ecf3fb", "#b3c4da"]

    // ---- Procedural painters (Canvas items draw directly; toDataURL crashes Qt on Metal) ----
    function rng(seed) {
        let s = seed * 2654435761 % 4294967296
        return function() { s = (s * 1664525 + 1013904223) % 4294967296; return s / 4294967296 }
    }
    function drawCloud(ctx, w, h, seed, tone) {
        ctx.reset()
        const rand = rng(seed + 11)
        const n = 17
        const puffs = []
        for (let i = 0; i < n; i++) {
            const t = i / (n - 1), dome = Math.sin(Math.PI * t)
            puffs.push({x: w * (0.2 + 0.6 * t), y: h * 0.7 - dome * h * 0.13 + (rand() - 0.5) * h * 0.06,
                        r: h * (0.11 + 0.13 * Math.pow(dome, 0.6) + 0.05 * rand())})
        }
        function layer(dx, dy, scale, color, alpha) {
            for (const p of puffs) {
                const g = ctx.createRadialGradient(p.x + dx * p.r, p.y + dy * p.r, 0, p.x + dx * p.r, p.y + dy * p.r, p.r * scale)
                g.addColorStop(0, Qt.rgba(color.r, color.g, color.b, alpha))
                g.addColorStop(0.55, Qt.rgba(color.r, color.g, color.b, alpha * 0.55))
                g.addColorStop(1, Qt.rgba(color.r, color.g, color.b, 0))
                ctx.fillStyle = g
                ctx.fillRect(p.x - p.r * 2, p.y - p.r * 2, p.r * 4, p.r * 4)
            }
        }
        layer(0, 0.2, 1.15, Qt.color(tone[2]), 0.95)     // shaded belly
        layer(-0.05, -0.05, 1.0, Qt.color(tone[1]), 0.95) // body
        layer(-0.18, -0.34, 0.8, Qt.color(tone[0]), 0.95) // sunlit crown
        // Flatten and feather the base
        ctx.globalCompositeOperation = "destination-out"
        const fade = ctx.createLinearGradient(0, h * 0.66, 0, h * 0.98)
        fade.addColorStop(0, "rgba(0,0,0,0)"); fade.addColorStop(1, "rgba(0,0,0,1)")
        ctx.fillStyle = fade; ctx.fillRect(0, h * 0.62, w, h * 0.4)
        ctx.globalCompositeOperation = "source-over"
    }
    function drawSun(ctx, w, h) {
            const c = ctx; c.reset()
            const m = w / 2
            // Long soft rays
            c.save(); c.translate(m, m)
            for (let i = 0; i < 16; i++) {
                c.rotate(Math.PI * 2 / 16)
                const g = c.createLinearGradient(0, 0, m, 0)
                g.addColorStop(0, "rgba(255,244,200,0.34)"); g.addColorStop(1, "rgba(255,244,200,0)")
                c.fillStyle = g; c.beginPath(); c.moveTo(0, -3); c.lineTo(m, -(i % 2 ? 6 : 14)); c.lineTo(m, (i % 2 ? 6 : 14)); c.lineTo(0, 3); c.fill()
            }
            c.restore()
            let g = c.createRadialGradient(m, m, 0, m, m, m)
            g.addColorStop(0, "rgba(255,252,235,1)"); g.addColorStop(0.1, "rgba(255,246,205,0.95)")
            g.addColorStop(0.22, "rgba(255,224,140,0.55)"); g.addColorStop(0.5, "rgba(255,200,110,0.16)"); g.addColorStop(1, "rgba(255,190,100,0)")
            c.fillStyle = g; c.fillRect(0, 0, w, h)
    }
    function drawMoon(ctx, w, h) {
            const c = ctx; c.reset(); const m = w / 2
            let g = c.createRadialGradient(m, m, 30, m, m, m)
            g.addColorStop(0, "rgba(190,210,255,0.35)"); g.addColorStop(0.35, "rgba(150,175,235,0.10)"); g.addColorStop(1, "rgba(120,150,220,0)")
            c.fillStyle = g; c.fillRect(0, 0, w, h)
            c.save(); c.beginPath(); c.arc(m, m, 52, 0, Math.PI * 2); c.clip()
            g = c.createRadialGradient(m - 18, m - 20, 4, m, m, 56)
            g.addColorStop(0, "#fbfcff"); g.addColorStop(0.7, "#d9e1f0"); g.addColorStop(1, "#a9b7d1")
            c.fillStyle = g; c.fillRect(0, 0, w, h)
            c.fillStyle = "rgba(120,135,165,0.28)"
            for (const [x, y, r] of [[-14, -10, 14], [12, 8, 18], [-4, 24, 9], [22, -20, 8], [-26, 10, 7]]) {
                c.beginPath(); c.arc(m + x, m + y, r, 0, Math.PI * 2); c.fill()
            }
            // Terminator shading for volume
            g = c.createRadialGradient(m + 30, m + 24, 20, m + 30, m + 24, 90)
            g.addColorStop(0, "rgba(20,30,60,0)"); g.addColorStop(1, "rgba(20,30,60,0.45)")
            c.fillStyle = g; c.fillRect(0, 0, w, h)
            c.restore()
    }
    function drawMist(ctx, w, h) {
            const c = ctx; c.reset()
            for (let i = 0; i < 9; i++) {
                const x = 40 + i * 54, y = 80 + Math.sin(i * 1.7) * 18, r = 60 + (i % 3) * 14
                const g = c.createRadialGradient(x, y, 0, x, y, r)
                g.addColorStop(0, "rgba(255,255,255,0.55)"); g.addColorStop(1, "rgba(255,255,255,0)")
                c.fillStyle = g; c.fillRect(x - r, y - r, r * 2, r * 2)
            }
    }

    // ---- Sky gradient with horizon haze ----
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0;    color: sky.palette[0]; Behavior on color { ColorAnimation { duration: 900 } } }
            GradientStop { position: 0.38; color: sky.palette[1]; Behavior on color { ColorAnimation { duration: 900 } } }
            GradientStop { position: 0.75; color: sky.palette[2]; Behavior on color { ColorAnimation { duration: 900 } } }
            GradientStop { position: 1;    color: sky.palette[3]; Behavior on color { ColorAnimation { duration: 900 } } }
        }
    }
    // Stars with a few brighter twinkles
    Repeater {
        model: sky.night && !sky.overcast ? (sky.low ? 40 : 90) : 0
        Rectangle {
            required property int index
            readonly property real a: Math.abs(Math.sin(index * 12.9898) * 43758.5453) % 1
            readonly property real b: Math.abs(Math.sin(index * 78.233) * 12345.678) % 1
            x: a * sky.width; y: b * sky.height * 0.62
            width: 0.8 + a * a * 2.2; height: width; radius: width / 2
            color: a > 0.8 ? "#cfe0ff" : a < 0.2 ? "#ffe6c8" : "white"
            opacity: 0.3 + 0.6 * b
            SequentialAnimation on opacity {
                running: sky.running && index % 3 === 0; loops: Animation.Infinite
                NumberAnimation { to: 0.12; duration: 1100 + a * 2600; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.3 + 0.6 * b; duration: 1100 + b * 2600; easing.type: Easing.InOutSine }
            }
        }
    }
    // Sun with slowly rotating rays, or moon
    Item {
        id: body
        visible: !sky.overcast
        x: sky.width * 0.72 - width / 2; y: sky.height * 0.1 - height / 2
        width: sky.night ? 260 : 420; height: width
        opacity: sky.clear ? 1 : 0.9
        Canvas {
            id: bodyCanvas
            width: 420; height: 420
            anchors.centerIn: parent
            scale: body.width / 420
            property bool isNight: sky.night
            onIsNightChanged: requestPaint()
            onPaint: { const c = getContext("2d"); if (isNight) sky.drawMoon(c, width, height); else sky.drawSun(c, width, height) }
            RotationAnimation on rotation {
                running: sky.running && !sky.night && sky.visible; loops: Animation.Infinite
                from: 0; to: 360; duration: 240000
            }
        }
        SequentialAnimation on scale {
            running: sky.running; loops: Animation.Infinite
            NumberAnimation { from: 0.97; to: 1.04; duration: 4200; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.97; duration: 4200; easing.type: Easing.InOutSine }
        }
    }
    // Overcast blanket so the sky feels covered, not just dotted with clouds
    Rectangle {
        visible: sky.overcast
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: parent.height * 0.6
        gradient: Gradient {
            GradientStop { position: 0; color: sky.cloudTone[1] }
            GradientStop { position: 1; color: "transparent" }
        }
        opacity: sky.storm ? 0.75 : 0.55
    }
    // Clouds: three parallax depths
    Repeater {
        model: sky.clear ? 3 : sky.partly ? 6 : sky.storm ? 10 : 9
        Canvas {
            id: cloud
            required property int index
            readonly property real depth: (index % 3) / 2          // 0 far .. 1 near
            readonly property real seed: Math.abs(Math.sin((index + 1) * 91.17) * 977.3) % 1
            readonly property real size: (sky.overcast ? 360 : 280) * (0.7 + depth * 0.9) * (0.85 + seed * 0.4)
            readonly property var tone: sky.cloudTone
            onToneChanged: requestPaint()
            onPaint: sky.drawCloud(getContext("2d"), width, height, index % 3 * 7 + 1, tone)
            width: 460; height: 220
            scale: size / 460; transformOrigin: Item.TopLeft
            y: sky.height * (0.02 + 0.3 * ((index * 0.31 + seed * 0.4) % 1)) + depth * 30
            opacity: (sky.overcast ? 0.95 : 0.8) * (0.55 + depth * 0.45)
            readonly property real span: (sky.storm ? 55000 : 130000) / Math.max(0.75, Math.min(1.5, 0.9 + sky.windS / 16)) * (1.25 - depth * 0.7) * (0.8 + seed * 0.4)
            readonly property real startX: ((index * 0.29 + seed) % 1) * (sky.width + size) - size
            x: startX
            SequentialAnimation on x {
                running: sky.running && sky.width > 0
                NumberAnimation { to: sky.width; duration: Math.max(1000, cloud.span * (1 - (cloud.startX + cloud.size) / (sky.width + cloud.size))) }
                SequentialAnimation { loops: Animation.Infinite
                    NumberAnimation { from: -cloud.size; to: sky.width; duration: cloud.span }
                }
            }
        }
    }
    // Fog banks and ground mist
    Repeater {
        model: sky.fog ? 5 : sky.rain || sky.snow ? 2 : 0
        Canvas {
            id: mist
            required property int index
            width: 512; height: 160
            scale: sky.width * 1.5 / 512; transformOrigin: Item.TopLeft
            onPaint: sky.drawMist(getContext("2d"), width, height)
            readonly property real fullH: height * scale
            y: sky.fog ? sky.height * (0.14 + index * 0.17) : sky.height - fullH * (0.9 - index * 0.25)
            opacity: sky.fog ? 0.5 : 0.28
            SequentialAnimation on x {
                running: sky.running; loops: Animation.Infinite
                NumberAnimation { from: -sky.width * 0.5; to: 0; duration: 22000 + index * 4000; easing.type: Easing.InOutSine }
                NumberAnimation { to: -sky.width * 0.5; duration: 22000 + index * 4000; easing.type: Easing.InOutSine }
            }
        }
    }
    // Rain: physically based particle system (see rainLayer.step for the model)
    //  - drop sizes follow a Marshall-Palmer distribution for the rain rate
    //  - fall speed is the Gunn-Kinzer terminal velocity of each diameter
    //  - horizontal speed relaxes toward the local wind with tau = vt / g (heavy drops lag the gusts)
    //  - gusts are coherent travelling fronts, not per-drop noise
    //  - streaks are motion blur (speed x exposure), perspective scales speed/size/opacity
    //  - impacts make flattened ripples plus ballistic crown droplets
    Rectangle {   // wet-ground sheen
        visible: sky.rain
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.24
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: sky.night ? "#1a8fa6c8" : "#2eb4c8dc" }
        }
    }
    Canvas {
        id: rainLayer
        anchors.fill: parent
        visible: sky.rain
        renderTarget: Canvas.FramebufferObject
        renderStrategy: Canvas.Cooperative
        property var drops: []
        property var ripples: []
        property var sparks: []
        property double clock: 0
        property double last: 0
        readonly property real rate: sky.storm ? 30 : 6                       // mm/h
        readonly property real lambda: 4.1 * Math.pow(rate, -0.21)            // Marshall-Palmer, 1/mm
        readonly property int count: sky.low ? (sky.storm ? 90 : 60) : (sky.storm ? 260 : 170)
        readonly property real exposure: 0.045                                // s of motion blur

        function vTerm(dMm) { return 9.65 - 10.3 * Math.exp(-0.6 * dMm) }   // Gunn-Kinzer, m/s
        // Wind (m/s, signed) at screen x: mean + turbulence + gust fronts travelling with the wind
        function windAt(x, t) {
            const w = sky.windS * 0.3 + 0.25   // visual scale: real gale slants are far too violent on a small screen
            const turb = 0.12 * Math.sin(t * 0.45 + x * 0.004) + 0.07 * Math.sin(t * 1.0 - x * 0.007 + 1.7)
            const front = Math.sin(t * 0.11 - x * sky.windSign * 0.0015)
            const gust = front > 0 ? 0.35 * front * front * front : 0
            return sky.windSign * Math.max(0, w * (0.85 + turb + gust))
        }
        function spawn(initial) {
            const H = height, W = width
            const z = Math.pow(Math.random(), 1.35)                           // more distant drops than near ones
            const d = Math.min(5.5, 0.5 - Math.log(1 - Math.random()) / lambda)
            const vt = vTerm(d), ppm = 45 + 85 * z
            const gy = H * (0.78 + 0.2 * z)
            const vx = windAt(W / 2, clock)
            const shift = Math.abs(vx) * ppm * (gy / (vt * ppm))              // drift while falling the full height
            const x = vx >= 0 ? Math.random() * (W + shift) - shift : Math.random() * (W + shift)
            return {x: x, y: initial ? Math.random() * gy : -Math.random() * 60 - 20, z: z, d: d, vt: vt, ppm: ppm, vx: vx, gy: gy}
        }
        function splash(p) {
            if (ripples.length < 70 && Math.random() < 0.35 + 0.15 * p.d)
                ripples.push({x: p.x, y: p.gy + (Math.random() - 0.5) * 3, age: 0, life: 0.45 + 0.1 * p.d, r: (3 + 3.5 * p.d) * (0.5 + p.z)})
            if (p.d > 1.3 && sparks.length < 160) {
                const n = 2 + Math.floor(Math.random() * 3)
                for (let i = 0; i < n; i++)
                    sparks.push({x: p.x, y: p.gy, vx: (Math.random() - 0.5) * 1.6 * p.ppm + p.vx * p.ppm * 0.3,
                                 vy: -(0.8 + Math.random() * 1.6) * p.ppm, life: 0.3 + Math.random() * 0.2, age: 0, z: p.z, ppm: p.ppm})
            }
        }
        onPaint: {
            const now = Date.now()
            const dt = last ? Math.min(0.05, (now - last) / 1000) : 0.016
            last = now; clock += dt
            const ctx = getContext("2d")
            ctx.reset()
            if (!sky.rain || width <= 0) return
            while (drops.length < count) drops.push(spawn(true))
            if (drops.length > count) drops.length = count
            const night = sky.night
            const rgb = night ? "190,210,240" : "225,235,248"
            const buckets = [[], [], [], []]
            for (let i = 0; i < drops.length; i++) {
                const p = drops[i]
                const tau = Math.max(0.05, p.vt / 9.81)
                p.vx += (windAt(p.x, clock) - p.vx) * (1 - Math.exp(-dt / tau))
                const lim = 0.6 * p.vt
                if (Math.abs(p.vx) > lim) p.vx = lim * (p.vx < 0 ? -1 : 1)   // keep the slant under ~31 degrees
                p.x += p.vx * p.ppm * dt
                p.y += p.vt * p.ppm * dt
                if (p.y >= p.gy) { splash(p); drops[i] = spawn(false); continue }
                buckets[Math.min(3, Math.floor(p.z * 4))].push(p)
            }
            ctx.lineCap = "round"
            for (let b = 0; b < 4; b++) {
                const zc = (b + 0.5) / 4
                ctx.lineWidth = 0.7 + zc * 1.6
                const a = 0.16 + zc * 0.42
                // tail (faint) then head (bright) = intensity falloff of a blurred streak
                for (let pass = 0; pass < 2; pass++) {
                    ctx.strokeStyle = "rgba(" + rgb + "," + (pass ? Math.min(0.9, a * 1.7) : a) + ")"
                    ctx.beginPath()
                    for (const p of buckets[b]) {
                        const dx = p.vx * p.ppm * exposure, dy = p.vt * p.ppm * exposure
                        const k = pass ? 0.4 : 1
                        ctx.moveTo(p.x, p.y); ctx.lineTo(p.x - dx * k, p.y - dy * k)
                    }
                    ctx.stroke()
                }
            }
            // Ripples: expanding flattened rings
            ctx.lineWidth = 1
            for (let i = ripples.length - 1; i >= 0; i--) {
                const r = ripples[i]
                r.age += dt
                if (r.age >= r.life) { ripples.splice(i, 1); continue }
                const f = r.age / r.life
                ctx.strokeStyle = "rgba(" + rgb + "," + (0.38 * (1 - f)) + ")"
                ctx.save(); ctx.translate(r.x, r.y); ctx.scale(1, 0.26)
                ctx.beginPath(); ctx.arc(0, 0, r.r * (0.25 + f), 0, Math.PI * 2); ctx.stroke()
                ctx.restore()
            }
            // Crown droplets: ballistic (gravity in the same m -> px scale as the drop)
            ctx.fillStyle = "rgba(" + rgb + ",0.55)"
            for (let i = sparks.length - 1; i >= 0; i--) {
                const s = sparks[i]
                s.age += dt
                if (s.age >= s.life) { sparks.splice(i, 1); continue }
                s.vy += 9.81 * s.ppm * dt
                s.x += s.vx * dt; s.y += s.vy * dt
                ctx.globalAlpha = 1 - s.age / s.life
                ctx.fillRect(s.x, s.y, 1.2 + s.z, 1.2 + s.z)
            }
            ctx.globalAlpha = 1
        }
    }
    Timer {
        running: sky.rain && sky.running && sky.visible && sky.width > 0
        interval: sky.low ? 33 : 16; repeat: true
        onTriggered: rainLayer.requestPaint()
        onRunningChanged: if (!running) rainLayer.last = 0
    }
    // Snow
    Repeater {
        model: sky.snow ? (sky.low ? 36 : 90) : 0
        Rectangle {
            id: flake
            required property int index
            readonly property real seed: Math.abs(Math.sin(index * 53.31) * 9371.2) % 1
            readonly property real depth: (index % 3) / 2
            color: "white"
            width: 3 + depth * 6 + seed * 3; height: width; radius: width / 2
            opacity: 0.45 + depth * 0.5
            x: seed * sky.width
            NumberAnimation on y {
                running: sky.running && sky.height > 0; loops: Animation.Infinite
                from: -30; to: sky.height + 30; duration: 11000 - depth * 6000 + seed * 4000
            }
            transform: Translate {
                SequentialAnimation on x {
                    running: sky.running; loops: Animation.Infinite
                    NumberAnimation { from: -18; to: 18; duration: 2200 + flake.seed * 1800; easing.type: Easing.InOutSine }
                    NumberAnimation { to: -18; duration: 2200 + flake.seed * 1800; easing.type: Easing.InOutSine }
                }
            }
        }
    }
    // Lightning: jagged bolt + sky flash
    Canvas {
        id: bolt
        anchors.fill: parent; opacity: 0; visible: sky.storm
        property real startX: 0.5
        onPaint: {
            const c = getContext("2d"); c.reset()
            let x = width * startX, y = 0
            c.lineCap = "round"; c.lineJoin = "round"
            function path(w, a) {
                c.strokeStyle = "rgba(220,230,255," + a + ")"; c.lineWidth = w
                c.beginPath(); c.moveTo(width * startX, 0)
                let px = width * startX, py = 0
                const r = sky.rng(Math.floor(startX * 1000))
                while (py < height * 0.55) { px += (r() - 0.5) * 46; py += 18 + r() * 26; c.lineTo(px, py) }
                c.stroke()
            }
            path(9, 0.18); path(4, 0.5); path(1.6, 1)
        }
    }
    Rectangle { id: flash; anchors.fill: parent; color: "#e6edff"; opacity: 0; visible: sky.storm }
    SequentialAnimation {
        running: sky.storm && sky.running; loops: Animation.Infinite
        PauseAnimation { duration: 3800 }
        ScriptAction { script: { bolt.startX = 0.15 + Math.random() * 0.7; bolt.requestPaint() } }
        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation { target: flash; property: "opacity"; to: 0.5; duration: 50 }
                NumberAnimation { target: flash; property: "opacity"; to: 0.08; duration: 90 }
                NumberAnimation { target: flash; property: "opacity"; to: 0.35; duration: 50 }
                NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 520 }
            }
            SequentialAnimation {
                NumberAnimation { target: bolt; property: "opacity"; to: 1; duration: 40 }
                PauseAnimation { duration: 140 }
                NumberAnimation { target: bolt; property: "opacity"; to: 0; duration: 320 }
            }
        }
        PauseAnimation { duration: 2200 }
    }
    // Soft vignette keeps UI text legible on bright skies
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: sky.night ? "#00000000" : "#14000000" }
            GradientStop { position: 1; color: sky.night ? "#26000000" : "#38000000" }
        }
    }
}
