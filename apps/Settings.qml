import QtQuick
import "../BeyondUI"

AppPage {
    id: settings
    property int tab: 0
    // En PC: lista a la izquierda y el detalle a la derecha, en vez de páginas apiladas.
    readonly property bool wide: Theme.shell.desktopMode && width >= 700
    readonly property real side: wide ? 380 : 0
    function closePanes() { panel.dismiss(); animations.dismiss(); details.dismiss(); beta.dismiss() }
    onWideChanged: { closePanes(); tab = 0; if (wide) Qt.callLater(section, "display", "Pantalla y brillo") }
    backdropBleed: !wide && details.opened ? 36 : 0   // About draws its picture under the status bar
    title: [Theme.tr("Ajustes"), Theme.tr("Personalización"), Theme.tr("Privacidad")][wide ? 0 : tab]
    action: "info"
    compact: !wide && tab !== 0
    accent: Theme.options.autoAccent ? Theme.accent : "#9bcfff"
    offset: wide ? 0 : tab === 0 ? scroll.contentY : tab === 1 ? appearance.contentY : privacy.contentY
    property var sys: Theme.shell.sys
    property var info: ({model:"BeyondOS", os:"", qt:"", total:0, ram:0, disk:0, space:0})
    Component.onCompleted: { backend.refreshUsage(); if (wide) Qt.callLater(section, "display", "Pantalla y brillo") }
    Connections { target: backend; function onUsageReady(data) { settings.info = data } }
    readonly property string query: Theme.fold(search.text)
    onForegroundChanged: if (foreground) backend.refreshStatus()
    onTriggered: details.show()
    onOpened: data => {
        if (data.style) {
            panel.dismiss()
            beta.dismiss()
            details.dismiss()
            settings.tab = 1
            search.text = ""
            appearance.contentY = 0
        }
    }

    function section(key, name) {
        settings.forceActiveFocus()
        if (wide) { closePanes(); tab = 0 }
        if (key === "motion") { animations.show(); return }
        panel.section = key
        panel.title = name
        panel.show()
    }
    navigateBack: function() {
        if (tab) tab = 0
        else if (search.text) search.text = ""
        else Theme.shell.home()
    }
    component Option: ActionRow {
        property string terms
        visible: !settings.query || Theme.fold(title + " " + terms).includes(settings.query)
    }
    GlassBand { id: searchBand; view: scroll; bar: search }
    GlassField {
        id: search
        source: searchBand.available && !Theme.light && scroll.contentY > scroll.originY + 16 ? searchBand : null
        sampleArea: Qt.vector4d(0,0,1,1)
        visible: settings.wide || settings.tab === 0
        x: 17; width: (settings.wide ? settings.side : parent.width) - 34; height: 46
        hint: Theme.tr("Buscar en Ajustes"); symbol: "magnifying-glass"
        onAccepted: settings.forceActiveFocus()
        onTextChanged: scroll.contentY = 0
    }
    ElasticView {
        id: scroll
        anchors { fill: parent; topMargin: 62; rightMargin: settings.wide ? settings.width - settings.side : 0 }
        bottomMargin: 0
        visible: settings.wide || settings.tab === 0
        contentHeight: sections.implicitHeight + 24
        Column {
            id: sections
            x: 17; width: parent.width - 34; spacing: 17
            GroupCard {
                id: connectivityRows
                Option {
                    title: "Wi-Fi"; symbol: "wifi-high"; ink: "#35d6cd"; terms: "redes internet contraseña wifi"
                    value: !settings.sys.hasWifi ? Theme.tr("No disponible") : settings.sys.wifi ? Theme.tr("Activo") : Theme.tr("Desactivado")
                    onClicked: Theme.shell.wifiOpen = true
                }
                Option {
                    title: "Bluetooth"; symbol: "bluetooth"; ink: "#45c8f1"; terms: "conectar auriculares dual"
                    value: !settings.sys.hasBluetooth ? Theme.tr("No disponible") : settings.sys.bluetooth ? Theme.tr("Activo") : Theme.tr("Desactivado")
                    onClicked: settings.section("bluetooth", title)
                }
                Option {
                    title: Theme.tr("Conexión entre dispositivos"); symbol: "devices"; ink: "#4ed79f"
                    terms: "compartir archivos sincronizar conectar"
                    onClicked: Theme.shell.openApp("connect")
                    visible: !Theme.shell.desktopMode && (!settings.query || Theme.fold(title + " " + terms).includes(settings.query))
                }
            }
            GroupCard {
                id: style
                Option {
                    title: Theme.tr("Pantalla de inicio, bloqueo y estilo"); ink: "#ff985d"; symbol: "device-mobile"
                    terms: "personalización reloj iconos carpetas widgets temas fondo color AOD"
                    onClicked: { settings.forceActiveFocus(); if (settings.wide) settings.closePanes(); settings.tab = 1 }
                }
                Option {
                    title: Theme.tr("Animaciones"); ink: "#b58cff"; symbol: "sparkle"
                    value: Motion.version
                    terms: "movimiento motion efectos estilo intensidad velocidad calidad fps"
                    onClicked: { settings.forceActiveFocus(); if (settings.wide) { settings.closePanes(); settings.tab = 0 } animations.show() }
                }
                Option {
                    title: Theme.tr("Pantalla y brillo"); ink: "#ffcf57"; symbol: "sun"
                    terms: "exterior luz legibilidad amoled negro"
                    onClicked: settings.section("display", title)
                }
                Option {
                    title: Theme.tr("Sonido y volumen"); ink: "#46ce7a"; symbol: "speaker-high"
                    terms: "audio altavoz auriculares silencio música"
                    onClicked: settings.section("sound", title)
                }
                Option {
                    title: Theme.tr("Notificaciones y ajustes rápidos"); ink: "#4bd2d5"; symbol: "bell-ringing"
                    terms: "avisos globos insignias isla"
                    onClicked: settings.section("notices", title)
                }
            }
            GroupCard {
                id: security
                Option {
                    title: Theme.tr("Usuarios"); ink: "#8fb4ff"; symbol: "user"
                    terms: "cuentas contraseña agregar administrador"
                    visible: Theme.shell.desktopMode && (!settings.query || Theme.fold(title + " " + terms).includes(settings.query))
                    onClicked: settings.section("users", title)
                }
                Option {
                    title: Theme.tr("Permisos"); symbol: "key"; ink: "#ffb678"
                    terms: "micrófono cámara archivos fotos vídeos acceso"
                    onClicked: settings.section("access", title)
                }
                Option {
                    title: Theme.tr("Seguridad y privacidad"); ink: "#42d2c6"; symbol: "shield-check"
                    terms: "huella biometría pin contraseña bloqueo IA transparencia"
                    onClicked: { settings.forceActiveFocus(); if (settings.wide) settings.closePanes(); settings.tab = 2 }
                }
                Option {
                    title: Theme.tr("Batería y rendimiento"); ink: "#64d779"; symbol: "battery-charging"
                    terms: "gpu energía ahorro gráficos carga"
                    onClicked: settings.section("power", title)
                }
                Option {
                    title: Theme.tr("Aplicaciones"); ink: "#8b9bff"; symbol: "grid-four"
                    terms: "abiertas recientes segundo plano"
                    onClicked: settings.section("apps", title)
                }
            }
            GroupCard {
                id: about
                Option {
                    title: Theme.tr("Almacenamiento"); symbol: "hard-drive"; ink: "#f2a278"
                    value: settings.info.space.toFixed(1) + Theme.tr(" GiB")
                    terms: "disco disponible capacidad"
                    onClicked: settings.section("storage", title)
                }
                Option {
                    title: Theme.tr("Acerca de BeyondOS"); ink: "#62aeff"; symbol: "info"
                    terms: "sistema información versión"
                    onClicked: { if (settings.wide) { settings.closePanes(); settings.tab = 0 } details.show() }
                }
            }
            Paragraph {
                visible: connectivityRows.height + style.height + security.height + about.height === 0
                horizontalAlignment: Text.AlignHCenter
                text: Theme.tr("Sin coincidencias")
            }
        }
    }
    Appearance {
        id: appearance
        anchors { fill: parent; leftMargin: settings.side }
        visible: settings.tab === 1
        onRestore: restoreSheet.show()
    }
    Privacy {
        id: privacy
        anchors { fill: parent; leftMargin: settings.side }
        visible: settings.tab === 2
        onEditPin: pinSheet.show()
        onPermissions: settings.section("access", "Permisos")
        onTransparency: Theme.shell.openApp("mind", null, {tab:3})
    }
    sheets: [
    SettingsPanel { id: panel; page: settings; pane: settings.wide; anchors.leftMargin: settings.side },
    AnimationSettings { id: animations; page: settings; pane: settings.wide; anchors.leftMargin: settings.side },
    AboutPhone { id: details; page: settings; info: settings.info; pane: settings.wide; anchors.leftMargin: settings.side
        onBetaRequested: beta.show() },
    BetaUpdates { id: beta; page: settings; pane: settings.wide; anchors.leftMargin: settings.side },
    GlassSheet {
        id: restoreSheet
        page: settings; title: Theme.tr("Restaurar aspecto"); sheetHeight: 540
        ElasticList {
            id: restoreList
            anchors { fill: parent; margins: 14 }
            model: Theme.history
            header: Item {
                width: restoreList.width; height: 66
                GlassButton {
                    width: parent.width; label: Theme.tr("Aspecto original")
                    onClicked: { Theme.configure(Theme.defaults); restoreSheet.dismiss() }
                }
            }
            delegate: ListRow {
                required property var modelData
                width: restoreList.width; symbol: "palette"; ink: modelData.value.accent
                title: Qt.formatDateTime(new Date(modelData.date), "dd/MM/yyyy · HH:mm:ss")
                subtitle: modelData.value.folders ? Theme.tr("Carpetas por color") : Theme.tr("Iconos individuales")
                onClicked: {
                    const previous = modelData.value
                    restoreSheet.dismiss()
                    Theme.configure(Object.assign({}, Theme.defaults, previous))
                }
            }
        }
    },
    GlassSheet {
        id: pinSheet
        page: settings; title: Theme.tr("PIN de pantalla"); full: true
        function apply(remove) {
            if (!remove && (updated.text.length !== 4 || updated.text !== repeatPin.text)) {
                errorLabel.text = "Introduce el mismo PIN de cuatro dígitos dos veces."
                return
            }
            device.setPin(original.text, remove ? "" : updated.text)
        }
        onClosing: { original.text = ""; updated.text = ""; repeatPin.text = ""; errorLabel.text = "" }
        Connections {
            target: device
            function onPinChanged(enabled) {
                if (!pinSheet.opened) return
                pinSheet.dismiss()
                Theme.shell.notify(enabled ? Theme.tr("PIN guardado") : Theme.tr("PIN desactivado"))
            }
            function onLockError(reason) { errorLabel.text = reason }
        }
        ElasticView {
            anchors.fill: parent; contentHeight: fields.implicitHeight + 34
            Column {
                id: fields
                x: 18; y: 16; width: parent.width - 36; spacing: 12
                GlassField {
                    id: original; input.EnterKey.type: Qt.EnterKeyNext; visible: Theme.shell.pinEnabled
                    width: parent.width; hint: Theme.tr("PIN actual"); secret: true; input.maximumLength: 4
                    onAccepted: updated.input.forceActiveFocus()
                }
                GlassField {
                    id: updated; input.EnterKey.type: Qt.EnterKeyNext; width: parent.width; hint: Theme.tr("Nuevo PIN de 4 dígitos"); secret: true; input.maximumLength: 4
                    onAccepted: repeatPin.input.forceActiveFocus()
                }
                GlassField {
                    id: repeatPin; width: parent.width; hint: Theme.tr("Repite el nuevo PIN"); secret: true; input.maximumLength: 4
                    onAccepted: pinSheet.apply(false)
                }
                Label { id: errorLabel; visible: !!text; width: parent.width; wrapMode: Text.Wrap; color: Theme.danger }
                GlassButton { width: parent.width; selected: true; label: Theme.tr("Guardar PIN"); onClicked: pinSheet.apply(false) }
                GlassButton { width: parent.width; visible: Theme.shell.pinEnabled; ink: Theme.danger; label: Theme.tr("Desactivar PIN"); onClicked: pinSheet.apply(true) }
            }
        }
    }]
}
