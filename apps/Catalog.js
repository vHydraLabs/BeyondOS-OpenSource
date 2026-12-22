.pragma library

const apps = [
    {key:"gallery", name:"Galería", file:"Gallery", glyph:"images-square", top:"#ffffff", bottom:"#f5f8fc"},
    {key:"whatsapp", name:"WhatsApp", file:"WhatsApp", glyph:"whatsapp-logo", top:"#56dd89", bottom:"#0dab55"},
    {key:"tiktok", name:"TikTok", file:"TikTok", glyph:"tiktok-logo", top:"#202126", bottom:"#030305"},
    {key:"calc", name:"Calculadora", file:"Calculator", glyph:"calculator", top:"#646d7a", bottom:"#282c36"},
    {key:"notes", name:"Notas", file:"Notes", glyph:"note-pencil", top:"#ffe893", bottom:"#ffb52a"},
    {key:"clock", name:"Reloj", file:"Clock", glyph:"clock", top:"#2f3640", bottom:"#12151b"},
    {key:"weather", name:"Clima", file:"Weather", glyph:"cloud-sun", top:"#2771fb", bottom:"#73ccff"},
    {key:"maps", name:"Mapas", file:"Maps", glyph:"map-pin", top:"#6ee0a6", bottom:"#1ba462"},
    {key:"calendar", name:"Calendario", file:"Calendar", glyph:"calendar-dots", top:"#ffffff", bottom:"#e3edf7"},
    {key:"tasks", name:"Tareas", file:"Tasks", glyph:"list-checks", top:"#68debb", bottom:"#00a58b"},
    {key:"sketch", name:"Dibujo", file:"Sketch", glyph:"paint-brush", top:"#ffffff", bottom:"#ebeaf8"},
    {key:"mind", name:"Mind Space", file:"Mind", glyph:"brain", top:"#39356b", bottom:"#111537"},
    {key:"studio", name:"Estudio", file:"Studio", glyph:"magic-wand", top:"#fff", bottom:"#e6edfb"},
    {key:"scan", name:"OC", file:"Scan", glyph:"scan", top:"#2e6475", bottom:"#082536"},
    {key:"video", name:"Vídeo", file:"VideoEditor", glyph:"film-strip", top:"#ff9755", bottom:"#ed2762"},
    {key:"games", name:"Juegos", file:"Games", glyph:"game-controller", top:"#a891ff", bottom:"#7141ef"},
    {key:"connect", name:"Conectar", file:"Connect", glyph:"devices", top:"#66d7ff", bottom:"#1b78ed"},
    {key:"translate", name:"Traductor", file:"Translate", glyph:"translate", top:"#67cbff", bottom:"#3176fb"},
    {key:"store", name:"App Store", file:"AppStore", glyph:"storefront", top:"#6cc4ff", bottom:"#1565e8"},
    {key:"files", name:"Archivos", file:"Files", glyph:"folder", top:"#ffda57", bottom:"#ff930d"},
    {key:"music", name:"Música", file:"Music", glyph:"music-notes", top:"#ff9b90", bottom:"#fb254b"},
    {key:"camera", name:"Cámara", file:"Camera", glyph:"camera", top:"#f7f9fc", bottom:"#aeb9cb"},
    {key:"settings", name:"Ajustes", file:"Settings", glyph:"gear-six", top:"#dee5eb", bottom:"#92a0b4"}
]

// Optional apps, installed from the App Store. kind decides how each one runs, in order of preference:
//   native  - QML client talking to the service's own API (no web)
//   desktop - official Linux client installed from Flathub (flatpak); shows up through the .desktop launcher
//   web     - only when the service has no usable API or desktop client; opens in WebApp
const store = [
    {key:"spotify", name:"Spotify", file:"Spotify", glyph:"spotify-logo", top:"#3be477", bottom:"#0b7a34", kind:"native", category:"Música",
     blurb:"Biblioteca, búsqueda y control de reproducción con la API oficial. Requiere tu Client ID y Premium para controlar."},
    {key:"bluesky", name:"Bluesky", file:"Bluesky", glyph:"butterfly", top:"#4fa8ff", bottom:"#0a5fd6", kind:"native", category:"Redes sociales",
     blurb:"Lo popular y cualquier perfil, con la API pública del protocolo AT. Sin cuenta."},
    {key:"mastodon", name:"Mastodon", file:"Mastodon", glyph:"mastodon-logo", top:"#8c8dff", bottom:"#4c3fd6", kind:"native", category:"Redes sociales",
     blurb:"Líneas públicas de cualquier servidor y etiquetas. Sin cuenta."},
    {key:"telegram", name:"Telegram", glyph:"telegram-logo", top:"#54b9f5", bottom:"#1a82d0", kind:"desktop", flatpak:"org.telegram.desktop", category:"Mensajería",
     blurb:"Cliente oficial de escritorio (Flathub). Solo Linux."},
    {key:"discord", name:"Discord", glyph:"discord-logo", top:"#7b89ff", bottom:"#4552d8", kind:"desktop", flatpak:"com.discordapp.Discord", category:"Mensajería",
     blurb:"Cliente oficial de escritorio (Flathub). Solo Linux x86_64."},
    {key:"signal", name:"Signal", glyph:"shield-check", top:"#5a8dff", bottom:"#2250d6", kind:"desktop", flatpak:"org.signal.Signal", category:"Mensajería",
     blurb:"Cliente oficial de escritorio (Flathub). Solo Linux x86_64."},
    {key:"freetube", name:"YouTube (FreeTube)", glyph:"youtube-logo", top:"#ff6b6b", bottom:"#c71818", kind:"desktop", flatpak:"io.freetubeapp.FreeTube", category:"Vídeo y streaming",
     blurb:"Cliente de escritorio de YouTube sin cuenta ni anuncios. YouTube no ofrece cliente propio."},
    {key:"instagram", name:"Instagram", glyph:"instagram-logo", top:"#ffb15c", bottom:"#d6249f", kind:"web", url:"https://www.instagram.com/", category:"Redes sociales",
     blurb:"Meta cerró la API de feed para cuentas personales (Basic Display, dic. 2024). Solo existe la versión web."},
    {key:"x", name:"X", glyph:"x-logo", top:"#3a3a3f", bottom:"#000000", kind:"web", url:"https://x.com/", category:"Redes sociales",
     blurb:"La API de lectura es de pago. Solo versión web."},
    {key:"facebook", name:"Facebook", glyph:"facebook-logo", top:"#4a9cff", bottom:"#0c5adb", kind:"web", url:"https://m.facebook.com/", category:"Redes sociales",
     blurb:"Sin API de feed para clientes de terceros. Solo versión web."},
    {key:"twitch", name:"Twitch", glyph:"twitch-logo", top:"#a77bff", bottom:"#6a2fe0", kind:"web", url:"https://www.twitch.tv/", category:"Vídeo y streaming",
     blurb:"Sin cliente de escritorio oficial en Linux. Versión web."},
    {key:"pinterest", name:"Pinterest", glyph:"pinterest-logo", top:"#ff5b5b", bottom:"#c20f1f", kind:"web", url:"https://www.pinterest.com/", category:"Redes sociales",
     blurb:"Versión web."},
    {key:"reddit", name:"Reddit", glyph:"reddit-logo", top:"#ff8a4a", bottom:"#e8400a", kind:"web", url:"https://www.reddit.com/", category:"Redes sociales",
     blurb:"Reddit rechaza toda consulta sin cuenta (probado: .json, .rss y API dan 403) y su OAuth exige aprobación. Solo versión web."},
    {key:"linkedin", name:"LinkedIn", glyph:"linkedin-logo", top:"#4aa6e8", bottom:"#0a66c2", kind:"web", url:"https://www.linkedin.com/", category:"Redes sociales",
     blurb:"Versión web."},
    {key:"netflix", name:"Netflix", glyph:"netflix-logo", top:"#e8383f", bottom:"#7a0710", kind:"web", url:"https://www.netflix.com/", category:"Vídeo y streaming",
     blurb:"El DRM exige un navegador compatible. Versión web."}
]

const categories = ["Redes sociales", "Mensajería", "Música", "Vídeo y streaming"]
const kindRank = {native: 0, desktop: 1, web: 2}

// Store listing: grouped by category, and inside each group native first, then desktop, then web.
function storeSorted() {
    return store.slice().sort((a, b) => categories.indexOf(a.category) - categories.indexOf(b.category) ||
        kindRank[a.kind] - kindRank[b.kind] || a.name.localeCompare(b.name))
}

function find(key) { return apps.find(app => app.key === key) || store.find(app => app.key === key) }

// Store apps that show up on the home screen: installed, and run by BeyondOS itself (native or web).
function installedStore(installed) {
    const keys = Array.isArray(installed) ? installed : []
    return store.filter(app => app.kind !== "desktop" && keys.includes(app.key))
}

// Keep installed updates reachable when a saved layout predates new apps.
function ordered(keys, installed) {
    const extra = installedStore(installed)
    if (!Array.isArray(keys) || !keys.length) return apps.slice(0, -4).concat(extra, apps.slice(-4))
    const entries = []
    for (const key of keys) {
        const app = find(key)
        if (app && !entries.includes(app) && (!app.kind || extra.includes(app))) entries.push(app)
    }
    const rest = apps.concat(extra).filter(app => !entries.includes(app))
    return entries.slice(0, -4).concat(rest, entries.slice(-4))
}

function byColor(entries) {
    const groups = {}
    for (const entry of entries) {
        const rgb = [1,3,5].map(i => parseInt(entry.bottom.slice(i,i+2), 16))
        const r = rgb[0], g = rgb[1], b = rgb[2]
        const max = Math.max(r,g,b), diff = max - Math.min(r,g,b)
        const h = diff === 0 ? 0 : (max === r ? (g-b)/diff + 6 : max === g ? (b-r)/diff + 2 : (r-g)/diff + 4) % 6
        const name = diff < 38 ? "Neutros" : h < 1.3 || h >= 5.2 ? "Cálidos" : h < 3.3 ? "Verdes" : h < 4.2 ? "Azules" : "Violetas"
        if (!groups[name]) groups[name] = []
        groups[name].push(entry)
    }
    return Object.keys(groups).map(name => groups[name].length === 1 ? groups[name][0] : {name:name, children:groups[name]})
}
