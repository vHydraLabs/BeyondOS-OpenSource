import RFB from "/core/rfb.js"

// El navegador elige el idioma; el español es el de origen.
const webText = {
    en: ["Enter the temporary key shown on the device where you started BeyondOS.", "Access key", "Wrong key. Try again.", "Sign in", "Shared test view. Avoid entering personal data or linking your accounts.", "Connecting to BeyondOS…", "Sign out", "Connection lost. Reconnecting…"],
    pt: ["Digite a chave temporária que aparece no equipamento onde você iniciou o BeyondOS.", "Chave de acesso", "Chave incorreta. Tente de novo.", "Entrar", "Visualização de teste compartilhada. Evite inserir dados pessoais ou vincular suas contas.", "Conectando ao BeyondOS…", "Sair", "Conexão perdida. Reconectando…"],
    fr: ["Saisissez la clé temporaire affichée sur l'appareil où vous avez lancé BeyondOS.", "Clé d'accès", "Clé incorrecte. Réessayez.", "Entrer", "Vue de test partagée. Évitez de saisir des données personnelles ou de lier vos comptes.", "Connexion à BeyondOS…", "Quitter", "Connexion perdue. Reconnexion…"],
    de: ["Gib den temporären Schlüssel ein, der auf dem Gerät mit BeyondOS angezeigt wird.", "Zugangsschlüssel", "Falscher Schlüssel. Erneut versuchen.", "Anmelden", "Gemeinsame Testansicht. Keine persönlichen Daten eingeben oder Konten verknüpfen.", "Verbindung mit BeyondOS…", "Abmelden", "Verbindung verloren. Neu verbinden…"]
}
const webLang = navigator.language.slice(0, 2)
const lost = webText[webLang] ? webText[webLang][7] : "Se perdió la conexión. Reconectando…"
const screen = document.getElementById("display")
const message = document.getElementById("state")
if (webText[webLang]) {
    document.documentElement.lang = webLang
    message.textContent = webText[webLang][5]
    document.querySelector("#leave button").textContent = webText[webLang][6]
}
const secure = location.protocol === "https:"
document.getElementById("leave").hidden = !secure
const socket = (secure ? "wss://" : "ws://") + location.host + "/websockify"
const desktop = new RFB(screen, socket, {shared: true})
desktop.scaleViewport = true
desktop.resizeSession = false
desktop.background = "#101012"
desktop.addEventListener("connect", () => {
    message.hidden = true
    desktop.focus()
})
desktop.addEventListener("disconnect", () => {
    message.textContent = lost
    message.hidden = false
    setTimeout(() => location.reload(), 3200)
})
