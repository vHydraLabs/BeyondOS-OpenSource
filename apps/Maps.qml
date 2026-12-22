import QtQuick
import "../BeyondUI"

AppPage {
    id: app
    title: Theme.tr("Mapas"); accent: Theme.options.autoAccent ? Theme.accent : "#5bd1a0"
    property real lat: -25.2637
    property real lon: -57.5759
    property int zoom: 14
    property var me: null
    property var dest: null
    property var route: []
    property string info: ""
    property string status: ""
    property var places: Theme.load("places", [])
    property var recents: Theme.load("recents", [])
    property real drop: 0
    readonly property bool favorite: !!dest && places.some(p => Math.abs(p.lat - dest.lat) < 1e-5 && Math.abs(p.lon - dest.lon) < 1e-5)
    onDestChanged: if (dest) dropAnim.restart()
    NumberAnimation { id: dropAnim; target: app; property: "drop"; from: 320; to: 0; duration: Motion.ms(900); easing.type: Easing.OutBounce }
    // Vuelo suave: se aleja, viaja y vuelve a acercarse.
    property real fly: 1
    property real fromLat
    property real fromLon
    property real toLat
    property real toLon
    function flyTo(la, lo) {
        flight.stop()
        if (Motion.reduced) { lat = la; lon = lo; return }
        fromLat = lat; fromLon = lon; toLat = la; toLon = lo
        flight.restart()
    }
    onFlyChanged: if (flight.running) {
        lat = fromLat + (toLat - fromLat) * fly
        lon = fromLon + (toLon - fromLon) * fly
        soar = Math.sin(Math.PI * fly)
    }
    property real soar: 0
    NumberAnimation { id: flight; target: app; property: "fly"; from: 0; to: 1; duration: Motion.ms(1300); easing.type: Easing.InOutCubic; onStopped: app.soar = 0 }
    function remember(d, label) {
        const item = {label: label, name: d.name, lat: d.lat, lon: d.lon}
        recents = [item].concat(recents.filter(r => r.label !== label)).slice(0, 6)
        Theme.save("recents", recents)
    }
    function toggleFavorite() {
        if (!dest) return
        places = favorite ? places.filter(p => !(Math.abs(p.lat - dest.lat) < 1e-5 && Math.abs(p.lon - dest.lon) < 1e-5))
                          : [{label: dest.name.split(",")[0], name: dest.name, lat: dest.lat, lon: dest.lon}].concat(places).slice(0, 12)
        Theme.save("places", places)
    }
    function goTo(p) {
        dest = {lat: p.lat, lon: p.lon, name: p.name}
        flyTo(p.lat, p.lon); route = []; info = ""; status = ""
    }
    function openWaze() { if (dest) Qt.openUrlExternally("https://waze.com/ul?ll=" + dest.lat + "," + dest.lon + "&navigate=yes") }
    readonly property real world: 256 * Math.pow(2, zoom)
    function px(lo) { return (lo + 180) / 360 * world }
    function py(la) { const s = Math.sin(la * Math.PI / 180); return (0.5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)) * world }
    function unlon(x) { return x / world * 360 - 180 }
    function unlat(y) { const n = Math.PI - 2 * Math.PI * y / world; return 180 / Math.PI * Math.atan(0.5 * (Math.exp(n) - Math.exp(-n))) }
    readonly property real cx: px(lon)
    readonly property real cy: py(lat)
    function get(url, ok, fail) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== 4) return
            if (x.status === 200) { try { ok(JSON.parse(x.responseText)) } catch (e) { fail() } } else fail()
        }
        x.open("GET", url)
        x.setRequestHeader("Accept-Language", "es")
        x.setRequestHeader("User-Agent", "BeyondOS-Maps/1.0")
        x.send()
    }
    function locate() {
        status = "Buscando tu ubicación…"
        get("https://ipwho.is/", d => {
            if (d.success === false) { status = "No se pudo ubicar"; return }
            me = {lat: d.latitude, lon: d.longitude}
            lat = d.latitude; lon = d.longitude; status = ""
        }, () => status = "No se pudo ubicar")
    }
    function search() {
        const q = field.text.trim()
        if (!q) return
        app.forceActiveFocus()
        status = "Buscando…"
        get("https://nominatim.openstreetmap.org/search?format=json&limit=1&q=" + encodeURIComponent(q), r => {
            if (!r.length) { status = "Sin resultados"; return }
            dest = {lat: parseFloat(r[0].lat), lon: parseFloat(r[0].lon), name: r[0].display_name}
            flyTo(dest.lat, dest.lon); route = []; info = ""; status = ""
            remember(dest, q)
        }, () => status = "Error de red")
    }
    function navigate() {
        if (!dest) return
        const from = me || {lat: lat, lon: lon}
        status = "Calculando ruta…"
        get("https://router.project-osrm.org/route/v1/driving/" + from.lon + "," + from.lat + ";" + dest.lon + "," + dest.lat +
            "?overview=full&geometries=geojson", r => {
            if (!r.routes || !r.routes.length) { status = "Sin ruta"; return }
            const rt = r.routes[0]
            route = rt.geometry.coordinates
            info = (rt.distance / 1000).toFixed(1) + " km  ·  " + Math.round(rt.duration / 60) + Theme.tr(" min")
            status = ""
            routeLine.requestPaint()
        }, () => status = "No se pudo calcular la ruta")
    }
    function openExternal() { if (dest) Qt.openUrlExternally("https://www.google.com/maps/dir/?api=1&destination=" + dest.lat + "," + dest.lon) }
    onZoomChanged: routeLine.requestPaint()
    onLatChanged: routeLine.requestPaint()
    onLonChanged: routeLine.requestPaint()
    Component.onCompleted: locate()

    Item {
        id: map
        anchors.fill: parent
        clip: true
        signal textureInvalidated()
        scale: 1 - 0.22 * app.soar
        Timer { id: refresh; interval: 90; onTriggered: map.textureInvalidated() }
        Connections {
            target: app
            function onCxChanged() { refresh.restart() }
            function onCyChanged() { refresh.restart() }
            function onRouteChanged() { refresh.restart() }
        }
        readonly property int tile: 256
        readonly property int cols: Math.ceil(width / tile) + 2
        readonly property int rows: Math.ceil(height / tile) + 2
        readonly property int tx0: Math.floor((app.cx - width / 2) / tile)
        readonly property int ty0: Math.floor((app.cy - height / 2) / tile)
        Repeater {
            model: map.cols * map.rows
            Image {
                required property int index
                readonly property int tx: map.tx0 + index % map.cols
                readonly property int ty: map.ty0 + Math.floor(index / map.cols)
                readonly property int n: Math.pow(2, app.zoom)
                x: Math.round(tx * map.tile - app.cx + map.width / 2)
                y: Math.round(ty * map.tile - app.cy + map.height / 2)
                width: map.tile; height: map.tile
                asynchronous: true; cache: true
                onStatusChanged: if (status === Image.Ready) refresh.restart()
                source: ty >= 0 && ty < n ? "image://tiles/" + app.zoom + "/" + (((tx % n) + n) % n) + "/" + ty : ""
            }
        }
        Canvas {
            id: routeLine
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d")
                c.clearRect(0, 0, width, height)
                if (!app.route.length) return
                c.strokeStyle = "#2f7bff"; c.lineWidth = 6; c.lineJoin = "round"; c.lineCap = "round"
                c.beginPath()
                for (let i = 0; i < app.route.length; i++) {
                    const X = app.px(app.route[i][0]) - app.cx + width / 2
                    const Y = app.py(app.route[i][1]) - app.cy + height / 2
                    if (i) c.lineTo(X, Y); else c.moveTo(X, Y)
                }
                c.stroke()
            }
        }
        Rectangle {
            visible: !!app.me; width: 16; height: 16; radius: 8; color: "#2f7bff"; border.color: "white"; border.width: 3
            x: app.me ? app.px(app.me.lon) - app.cx + map.width / 2 - 8 : 0
            y: app.me ? app.py(app.me.lat) - app.cy + map.height / 2 - 8 : 0
        }
        // Onda donde aterriza el marcador.
        Rectangle {
            visible: !!app.dest && app.drop < 60 && ripple.running
            property real p: 0
            NumberAnimation on p { id: ripple; running: false; from: 0; to: 1; duration: Motion.ms(900) }
            readonly property bool landed: app.drop < 1
            onLandedChanged: if (landed && app.dest) ripple.restart()
            width: 20 + 110 * p; height: width * 0.45; radius: height / 2
            color: "transparent"; border.width: 3; border.color: "#ff453a"; opacity: 1 - p
            x: app.dest ? app.px(app.dest.lon) - app.cx + map.width / 2 - width / 2 : 0
            y: app.dest ? app.py(app.dest.lat) - app.cy + map.height / 2 - height / 2 : 0
        }
        Glyph {
            visible: !!app.dest; width: 34; symbol: "map-pin"; ink: "#ff453a"
            x: app.dest ? app.px(app.dest.lon) - app.cx + map.width / 2 - 17 : 0
            y: app.dest ? app.py(app.dest.lat) - app.cy + map.height / 2 - 34 - app.drop : 0
        }
        DragHandler {
            property real sx; property real sy
            onActiveChanged: if (active) { sx = app.cx; sy = app.cy }
            onTranslationChanged: if (active) {
                app.lon = app.unlon(sx - translation.x)
                app.lat = Math.max(-85, Math.min(85, app.unlat(sy - translation.y)))
            }
        }
        PinchHandler {
            target: null
            property int z0
            onActiveChanged: if (active) z0 = app.zoom
            onScaleChanged: if (active) app.zoom = Math.max(3, Math.min(18, z0 + Math.round(Math.log(scale) / Math.LN2)))
        }
    }
    Label {
        anchors { left: parent.left; leftMargin: 8; bottom: parent.bottom; bottomMargin: 4 }
        visible: !card.visible; font.pixelSize: 10; color: Theme.secondary
        text: "© OpenStreetMap"
    }
    GlassTexture { id: blur; scene: map; reduction: 2 }
    GlassField {
        id: field
        source: blur; sampleArea: parentArea
        x: 14; y: 8; width: parent.width - 28
        hint: Theme.tr("Buscar lugar o dirección"); symbol: "magnifying-glass"
        onAccepted: app.search()
    }
    ListView {
        id: chips
        x: 14; y: 64; width: parent.width - 28; height: 38
        orientation: ListView.Horizontal; spacing: 8; clip: true
        visible: !app.dest && count > 0
        model: app.places.map(p => ({label: p.label, name: p.name, lat: p.lat, lon: p.lon, star: true})).concat(app.recents)
        add: Transition { NumberAnimation { properties: "opacity,scale"; from: 0; to: 1; duration: 220 } }
        delegate: GlassButton {
            required property var modelData
            source: blur; height: 36; fontSize: 13
            label: modelData.label; symbol: modelData.star ? "star" : "clock"
            onClicked: app.goTo(modelData)
        }
    }
    Column {
        anchors { right: parent.right; rightMargin: 14; bottom: card.top; bottomMargin: 12 }
        spacing: 8
        GlassButton { source: blur; width: 46; height: 46; symbol: "plus"; onClicked: app.zoom = Math.min(18, app.zoom + 1) }
        GlassButton { source: blur; width: 46; height: 46; symbol: "minus"; onClicked: app.zoom = Math.max(3, app.zoom - 1) }
        GlassButton { source: blur; width: 46; height: 46; symbol: "crosshair"; onClicked: { if (app.me) app.flyTo(app.me.lat, app.me.lon); else app.locate() } }
    }
    GlassCard {
        id: card
        source: blur; sampleArea: parentArea
        tint: "#3a14181e"; tintEnd: "#5214181e"; highlight: 0.7; refraction: 1.15; radius: 28
        x: 14; width: parent.width - 28; height: app.dest || app.status ? 108 : 0
        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
        visible: height > 0
        clip: false
        Behavior on height { SpringAnimation { spring: Motion.snappy.spring; damping: Motion.bouncy.damping; epsilon: 0.3 } }
        Label {
            x: 16; y: 12; width: parent.width - 32; elide: Text.ElideRight; font.weight: Font.DemiBold
            text: app.status || (app.dest ? app.dest.name : "")
        }
        Label { x: 16; y: 36; visible: !!app.info; color: Theme.secondary; text: app.info }
        Row {
            x: 12; y: 58; spacing: 8; visible: !!app.dest
            GlassButton { source: blur; height: 40; symbol: "compass"; label: "Ir"; selected: true; onClicked: app.navigate() }
            GlassButton { source: blur; height: 40; symbol: "arrow-square-out"; label: "Google"; onClicked: app.openExternal() }
            GlassButton { source: blur; height: 40; symbol: "arrow-square-out"; label: "Waze"; onClicked: app.openWaze() }
            GlassButton { source: blur; height: 40; symbol: "star"; selected: app.favorite; onClicked: app.toggleFavorite() }
        }
    }
}
