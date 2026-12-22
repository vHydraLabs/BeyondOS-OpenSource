import QtQuick
import QtMultimedia
import "../BeyondUI"

AppPage {
    id: messenger
    readonly property var account: whatsApp.state
    readonly property var person: whatsApp.contact
    readonly property var recording: whatsApp.voice
    readonly property bool online: !!account.online
    readonly property bool linked: !!account.linked
    readonly property bool viewing: foreground && chat.opened && !attachment.opened && !picker.opened &&
        !custom.opened && !options.opened && !stickers.opened && !videoCall.opened && !finder.opened
    property string chatId
    property string quoteId
    property string quoteText
    property bool ready: false
    property bool waiting: false
    property string pendingText: ""
    property string shared: ""
    property bool restoring: false
    property bool dirty: false
    function saveDraft() {
        draftDelay.stop()
        if (chatId && dirty && linked) {
            whatsApp.saveDraft(chatId, message.text)
            dirty = false
        }
    }
    function writeText(value) {
        restoring = true
        message.text = value
        message.input.cursorPosition = message.text.length
        restoring = false
    }
    function replyTo(mid, body) {
        quoteId = mid
        quoteText = body
        message.input.forceActiveFocus()
    }
    Timer { id: draftDelay; interval: 580; onTriggered: messenger.saveDraft() }
    Timer { id: pause; interval: 2800; onTriggered: if (chat.opened) whatsApp.typing(false) }
    property int category: 0
    readonly property var palettes: [["#63e399","#075541","#092b24"], ["#81c8ff","#194d79","#0c2239"],
        ["#c2a7ff","#563e83","#231733"], ["#ffaac4","#793858","#351a27"], ["#ffc077","#784020","#321f12"]]
    readonly property var defaults: ({palette:0, size:1, paper:1, corners:1})
    property var baseStyle: Object.assign({}, defaults, Theme.load("chatStyle", {}))
    readonly property var style: chatId && person.chat === chatId && person.style ?
        Object.assign({}, baseStyle, person.style) : baseStyle
    readonly property var colors: palettes[style.palette] || palettes[0]
    readonly property color mint: colors[0]
    function customize(change) {
        if (chatId) whatsApp.chatStyle(chatId, Object.assign({}, style, change))
        else {
            baseStyle = Object.assign({}, style, change)
            Theme.save("chatStyle", baseStyle)
        }
    }
    function editStyle() {
        nickname.text = chatId ? (person.nickname || "") : ""
        custom.show()
    }
    title: "WhatsApp"; accent: mint
    action: linked ? "plus" : ""
    offset: linked ? chats.offset : linking.contentY
    onTriggered: { number.text = ""; create.show() }

    function sync() {
        if (ready) whatsApp.view(viewing || (foreground && !chat.opened), chat.opened ? chatId : "")
    }
    function clearReply() { quoteId = ""; quoteText = "" }
    function open(id) {
        if (!id || !linked) return
        create.dismiss()
        accountSheet.dismiss()
        options.dismiss()
        custom.dismiss()
        stickers.dismiss()
        videoCall.dismiss()
        picker.dismiss()
        finder.dismiss()
        actions.dismiss()
        if (chatId !== id) {
            pause.stop()
            saveDraft()
            voicePlayer.stop()
            clearReply()
            waiting = false
            pendingText = ""
            chatId = id
            writeText(whatsApp.draft(id))
            transcript.follow = true
        }
        if (shared) {
            const combined = message.text ? message.text + "\n" + shared : shared
            if (combined.length <= 4096) {
                writeText(combined)
                dirty = true
                saveDraft()
            } else Theme.shell.notify("El borrador es demasiado largo para agregar el enlace.")
            shared = ""
        }
        if (attachment.opened) attachment.dismiss()
        chat.show()
        sync()
        Qt.callLater(transcript.positionViewAtEnd)
    }
    function play(path) {
        if (voicePlayer.source.toString() !== path) { voicePlayer.stop(); voicePlayer.source = path }
        if (voicePlayer.playbackState === MediaPlayer.PlayingState) voicePlayer.pause()
        else { if (Theme.shell.player.playing) Theme.shell.player.toggle(); voicePlayer.play() }
    }
    function sendText() {
        if (!online || waiting || !message.text.trim()) return
        if (message.text.length > 4096) {
            Theme.shell.notify("El mensaje supera los 4096 caracteres.")
            return
        }
        waiting = true
        pendingText = message.text
        saveDraft()
        whatsApp.send(message.text, quoteId, "text", "")
    }
    function choose(type) {
        options.dismiss()
        picker.forSticker = false
        picker.pick(type)
    }
    onOpened: payload => {
        if (payload.shareText) {
            if (!linked) { Theme.shell.notify("Vinculá WhatsApp para compartir el vídeo."); return }
            for (const sheet of [finder, actions, attachment, picker, stickers, options, custom, videoCall, accountSheet, create, chat])
                if (sheet.opened) sheet.dismiss()
            category = 0
            whatsApp.filterChats(0)
            search.text = ""
            shared = payload.shareText
            return
        }
        if (!payload.chat) return
        shared = ""
        open(payload.chat)
        if (payload.attachment && chat.opened)
            attachment.preview(payload.attachment, payload.kind || "photo", false)
    }
    onForegroundChanged: {
        if (!ready) return
        if (!foreground) {
            if (Theme.shell.currentKey !== "whatsapp") shared = ""
            saveDraft()
            voicePlayer.stop()
            if (!linked && (account.phase === "qr" || account.phase === "code" || account.phase === "connecting"))
                whatsApp.cancelLink()
        }
        sync()
    }
    onViewingChanged: sync()
    onLinkedChanged: if (ready && !linked) {
        shared = ""
        finder.dismiss()
        actions.dismiss()
        custom.dismiss()
        stickers.dismiss()
        videoCall.dismiss()
        attachment.dismiss()
        options.dismiss()
        picker.dismiss()
        accountSheet.dismiss()
        create.dismiss()
        chat.dismiss()
        number.text = ""
        search.text = ""
    }
    Component.onCompleted: { ready = true; whatsApp.filterChats(0); whatsApp.search(""); sync() }
    Component.onDestruction: {
        saveDraft()
        whatsApp.view(false, "")
        if (!linked) whatsApp.cancelLink()
    }
    Connections {
        target: whatsApp
        function onError(text) {
            messenger.waiting = false
            messenger.pendingText = ""
            attachment.saving = false
            messenger.sync()
            if (messenger.foreground) Theme.shell.notify(text)
        }
        function onOpenChat(id) { create.dismiss(); messenger.open(id) }
        function onVideoReady(id, qr) {
            if (id === messenger.chatId && videoCall.opened) {
                videoCall.qr = qr
                videoCall.ready = true
            }
        }
        function onScrollToEnd() { if (chat.opened) Qt.callLater(transcript.positionViewAtEnd) }
        function onAccepted(id) {
            if (id !== messenger.chatId) return
            if (stickers.opened) stickers.dismiss()
            else if (attachment.opened) attachment.dismiss()
            else if (messenger.pendingText && messenger.pendingText === message.text) {
                messenger.writeText("")
                messenger.dirty = true
                messenger.saveDraft()
            }
            messenger.pendingText = ""
            transcript.follow = true
            messenger.clearReply()
            messenger.waiting = false
            whatsApp.typing(false)
            Qt.callLater(transcript.positionViewAtEnd)
        }
    }
    MediaPlayer {
        id: voicePlayer
        audioOutput: AudioOutput {}
        onErrorOccurred: if (messenger.foreground) Theme.shell.notify("No se pudo reproducir el audio.")
    }

    WhatsAppLink {
        id: linking
        visible: !messenger.linked
        anchors.fill: parent
    }
    Item {
        visible: messenger.linked
        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
        Row {
            id: tools
            width: parent.width; spacing: 9
            GlassField {
                id: search
                width: parent.width - 58
                hint: Theme.tr("Buscar chats"); symbol: "magnifying-glass"
                onTextChanged: whatsApp.search(text)
            }
            GlassButton {
                symbol: "dots-three"; width: 49; height: 49; iconSize: 26
                Accessible.name: Theme.tr("Conexión y cuenta")
                onClicked: accountSheet.show()
            }
        }
        Label {
            id: offline
            y: tools.height + 9; height: messenger.online ? 0 : 30; width: parent.width
            visible: !messenger.online; text: messenger.account.info; color: Theme.secondary; font.pixelSize: 13
        }
        Row {
            id: filters
            y: offline.y + offline.height; spacing: 5
            Repeater {
                model: ["Todos","No leídos","Grupos","Fijados"]
                Rectangle {
                    required property int index
                    required property string modelData
                    readonly property bool active: messenger.category === index
                    height: 35; width: (filters.parent.width - 55) * [0.22,0.31,0.24,0.23][index]; radius: 18
                    color: active ? messenger.colors[1] : (Theme.light ? "#dcdfe6" : "#202123")
                    Label {
                        anchors.centerIn: parent; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter
                        text: modelData; color: parent.active ? "#ffffff" : (Theme.light ? "#3a3d46" : "#c7c7ca")
                        font.pixelSize: 13; font.weight: Font.DemiBold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10
                    }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
                        onTapped: {
                            messenger.category = index
                            whatsApp.filterChats(index)
                            chats.positionViewAtBeginning()
                        }
                    }
                }
            }
            GlassButton {
                width: 35; height: 35; symbol: "palette"; ink: messenger.mint; iconSize: 20
                tint: "transparent"; highlight: 0
                Accessible.name: Theme.tr("Personalizar chats"); onClicked: messenger.editStyle()
            }
        }
        Rectangle {
            id: shareHint; y: filters.y + filters.height + 8
            color: messenger.colors[2]; radius: 16; width: parent.width; height: visible ? 46 : 0
            visible: !!messenger.shared
            Label {
                x: 13; height: parent.height; width: parent.width - 62; color: messenger.mint; font.pixelSize: 14
                text: Theme.tr("Elegí un chat para preparar el enlace")
            }
            GlassButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 41; height: 41; symbol: "x"; onClicked: messenger.shared = ""
            }
        }
        ElasticList {
            id: chats
            y: shareHint.y + shareHint.height + 4; width: parent.width; height: Math.max(0,parent.height - y)
            model: whatsApp.chats; spacing: 0
            delegate: Item {
                id: line
                required property int index
                required property string chat
                required property string chatName
                required property string avatar
                required property string preview
                required property string timeLabel
                required property int unread
                required property string typing
                required property bool pinned
                required property string draft
                width: chats.width; height: 78; clip: true
                scale: tap.pressed ? 0.96 : 1
                Behavior on scale { SpringAnimation { spring: 6; damping: 0.33; epsilon: 0.002 } }
                readonly property bool loadAvatar: messenger.online && messenger.foreground && !messenger.chatId && visible
                onLoadAvatarChanged: if (loadAvatar && line.chat) whatsApp.avatar(line.chat)
                Rectangle {
                    width: parent.width; y: line.index === 0 ? 0 : -26
                    height: parent.height - y + (line.index === chats.count - 1 ? 0 : 26)
                    radius: 23; color: tap.pressed ? (Theme.light ? "#e1e4ea" : "#38383c") : (Theme.light ? "#ffffff" : "#131315")
                }
                ChatAvatar {
                    x: 15; anchors.verticalCenter: parent.verticalCenter
                    name: line.chatName; photo: line.avatar; width: 52
                }
                Label {
                    x: 80; y: 13; width: Math.max(1, stamp.x - x - 6)
                    text: line.chatName; color: Theme.primary
                    font.weight: Font.DemiBold; font.pixelSize: 16
                }
                Label {
                    x: 80; y: 41; width: Math.max(1, parent.width - x - (line.unread ? 56 : line.pinned ? 46 : 19))
                    text: line.typing || (line.draft ? Theme.tr("Borrador · ") + line.draft.replace(/\s+/g," ") : line.preview || Theme.tr("Sin mensajes"))
                    color: line.typing || line.draft ? messenger.mint : Theme.secondary; font.pixelSize: 14
                }
                Label {
                    id: stamp
                    anchors { right: parent.right; rightMargin: 18 }
                    y: 18
                    text: line.timeLabel; font.pixelSize: 12; color: line.unread ? messenger.mint : Theme.muted
                }
                Rectangle {
                    anchors { right: parent.right; rightMargin: 16 }
                    y: 43
                    width: Math.max(22, badge.implicitWidth + 12); height: 22; radius: 11
                    visible: line.unread > 0; color: messenger.mint
                    Label {
                        id: badge
                        anchors.centerIn: parent; text: line.unread > 99 ? "99+" : line.unread
                        color: "#103123"; font.pixelSize: 12; font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    x: 78; width: parent.width - 92; height: 1 / Screen.devicePixelRatio
                    anchors.bottom: parent.bottom; visible: line.index < chats.count - 1; color: Theme.divider
                }
                Glyph {
                    anchors { right: parent.right; rightMargin: 18 }
                    y: 43; width: 17; symbol: "solid-pin"; visible: line.pinned && !line.unread
                    ink: "#afb3b9"; rotation: 28
                }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
                    id: tap
                    property bool held: false
                    onPressedChanged: if (pressed) held = false
                    onTapped: if (!held) messenger.open(line.chat)
                    onLongPressed: {
                        held = true
                        const pinnedNow = line.pinned
                        whatsApp.pin(line.chat, !pinnedNow)
                        Theme.shell.notify(pinnedNow ? Theme.tr("Chat desfijado") : Theme.tr("Chat fijado en este dispositivo"))
                    }
                }
            }
            Column {
                visible: !chats.count; spacing: 16; width: parent.width - 36; anchors.centerIn: parent
                Glyph { anchors.horizontalCenter: parent.horizontalCenter; symbol: "chats"; width: 54; ink: messenger.mint }
                Paragraph {
                    horizontalAlignment: Text.AlignHCenter
                    text: search.text || messenger.category ? Theme.tr("No hay chats que coincidan.") : Theme.tr("Tus conversaciones aparecerán al sincronizarse el teléfono.")
                }
                GlassButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    label: Theme.tr("Nuevo chat"); symbol: "plus"; selected: true; accent: messenger.mint
                    onClicked: messenger.triggered()
                }
            }
        }
    }

    sheets: [
        GlassSheet {
            id: create; page: messenger
            title: Theme.tr("Nuevo chat"); sheetHeight: 254
            Column {
                width: parent.width - 36; x: 18; spacing: 13
                Paragraph { text: Theme.tr("Número de WhatsApp con prefijo internacional") }
                GlassField {
                    id: number
                    width: parent.width; hint: "+1 555 000 0000"; symbol: "phone"
                    input.inputMethodHints: Qt.ImhDialableCharactersOnly
                    onAccepted: whatsApp.startChat(text)
                }
                GlassButton {
                    label: Theme.tr("Abrir conversación"); width: parent.width; selected: true; accent: messenger.mint
                    enabled: !!number.text.trim()
                    onClicked: whatsApp.startChat(number.text)
                }
            }
        },
        GlassSheet {
            id: accountSheet; page: messenger
            title: Theme.tr("Este dispositivo"); sheetHeight: 302
            property bool confirm: false
            onClosing: confirm = false
            Column {
                width: parent.width - 42; x: 21; spacing: 14
                Label {
                    width: parent.width; text: messenger.online ? Theme.tr("Conectado a WhatsApp") : messenger.account.info
                    color: messenger.online ? messenger.mint : Theme.secondary
                }
                Paragraph {
                    text: accountSheet.confirm ? Theme.tr("Se borrarán los mensajes y adjuntos locales de WhatsApp. El teléfono conservará sus conversaciones.") :
                        "Cliente multidispositivo no oficial. Los mensajes llegan aunque cierres la aplicación, mientras BeyondOS siga encendido."
                }
                GlassButton {
                    width: parent.width
                    symbol: messenger.online ? "sign-out" : "arrows-clockwise"
                    label: messenger.online ? (accountSheet.confirm ? Theme.tr("Confirmar y cerrar sesión") : Theme.tr("Cerrar sesión")) : Theme.tr("Volver a conectar")
                    ink: messenger.online ? Theme.danger : messenger.mint
                    onClicked: {
                        if (!messenger.online) whatsApp.link("")
                        else if (accountSheet.confirm) whatsApp.unlink()
                        else accountSheet.confirm = true
                    }
                }
            }
        },
        GlassSheet {
            id: chat; page: messenger; full: true
            action: messenger.recording.phase ? "" : "video-camera"
            onTriggered: {
                videoCall.qr = ""
                videoCall.ready = false
                videoCall.show()
                whatsApp.prepareVideo()
            }
            headerContent: Item {
                anchors.fill: parent
                Rectangle {
                    anchors.fill: parent; anchors.leftMargin: -4; anchors.rightMargin: -2
                    anchors.topMargin: 6; anchors.bottomMargin: 6
                    visible: transcript.contentY > transcript.originY + 6
                    color: Theme.light ? "#d8ffffff" : "#be101416"; radius: height/2
                }
                ChatAvatar {
                    anchors.verticalCenter: parent.verticalCenter; width: 42
                    name: messenger.person.chatName || ""; photo: messenger.person.avatar || ""
                }
                Column {
                    x: 51; width: parent.width - x - 42; spacing: 2; anchors.verticalCenter: parent.verticalCenter
                    Label {
                        text: messenger.person.chatName || "WhatsApp"
                        width: parent.width; font.pixelSize: 17; font.weight: Font.DemiBold
                    }
                    Label {
                        text: !messenger.online ? Theme.tr("Sin conexión") : messenger.person.typing ||
                              (messenger.person.pinned ? Theme.tr("Chat fijado") : messenger.chatId.endsWith("@g.us") ? Theme.tr("Grupo") : Theme.tr("Opciones del chat"))
                        width: parent.width; font.pixelSize: 12; color: messenger.mint; visible: !!text
                    }
                }
                MouseArea {
                    anchors.fill: parent; anchors.rightMargin: 42
                    enabled: !messenger.recording.phase
                    onClicked: messenger.editStyle()
                }
                GlassButton {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    symbol: "magnifying-glass"; width: 42; height: 42; iconSize: 21
                    enabled: !messenger.recording.phase
                    Accessible.name: Theme.tr("Buscar en el chat")
                    onClicked: finder.browse()
                }
            }
            onClosing: {
                custom.dismiss()
                voicePlayer.stop()
                pause.stop()
                messenger.saveDraft()
                messenger.clearReply()
                messenger.chatId = ""
                messenger.waiting = false
                messenger.pendingText = ""
                messenger.writeText("")
                messenger.sync()
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: messenger.style.paper ? (Theme.light ? Qt.tint("#f2f3f7", Qt.alpha(messenger.mint, 0.12)) : messenger.colors[2]) : (Theme.light ? "#f2f3f7" : "#000000") }
                    GradientStop { position: 1; color: Theme.light ? "#e6e9ef" : "#030304" }
                }
                Image {
                    anchors.fill: parent
                    visible: messenger.style.paper === 3
                    source: visible ? "../assets/chat-paper.svg" : ""
                    fillMode: Image.Tile; opacity: 0.18; asynchronous: true
                }
                Image {
                    visible: messenger.style.paper === 2
                    anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: 0.28
                    source: visible ? (Theme.options.wallpaper || "../wallpaper.jpg") : ""
                    sourceSize.height: 1024; asynchronous: true
                }
            }
            ElasticList {
                id: transcript
                section.property: "day"
                section.delegate: Item {
                    required property string section
                    width: transcript.width; height: 42
                    Rectangle {
                        anchors.centerIn: parent; radius: 14
                        color: Theme.light ? "#cce2e5ec" : "#bc17171a"; width: dateTag.implicitWidth + 28; height: 27
                        Label { id: dateTag; anchors.centerIn: parent; text: parent.parent.section; font.pixelSize: 12; color: Theme.light ? "#3a3d46" : "#dddddf" }
                    }
                }
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: composer.top; margins: 13 }
                spacing: 5; bottomMargin: 2
                model: whatsApp.messages
                onHeightChanged: if (chat.opened && follow)
                    Qt.callLater(positionViewAtEnd)
                property bool follow: true
                onMovementStarted: follow = false
                onMovementEnded: follow = atYEnd || contentY + height > contentHeight + originY - 26
                onCountChanged: if (follow && chat.opened) Qt.callLater(positionViewAtEnd)
                header: Item {
                    width: transcript.width; height: whatsApp.hasOlder ? 58 : 0; visible: height > 0
                    GlassButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        label: Theme.tr("Mensajes anteriores"); onClicked: { transcript.follow = false; whatsApp.earlier() }
                    }
                }
                delegate: ChatBubble {
                    sentColor: messenger.colors[1]; accent: messenger.mint
                    textSize: [14,16,19][messenger.style.size]
                    rounding: [10,15,24][messenger.style.corners]
                    width: transcript.width; player: voicePlayer; group: messenger.chatId.endsWith("@g.us")
                    onPlay: url => messenger.play(url)
                    onQuote: (id, text) => messenger.replyTo(id, text)
                    onOptions: entry => { actions.entry = entry; actions.show() }
                    onExpand: (kind, url) => attachment.preview(url, kind, true, this)
                }
                // El mensaje nuevo sale del campo de texto, se estira y se acomoda.
                add: Transition {
                    id: sent
                    enabled: !Motion.off
                    ParallelAnimation {
                        NumberAnimation { property: "y"; from: sent.ViewTransition.destination.y + Motion.dist(150); duration: Motion.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.overshoot }
                        NumberAnimation { property: "scale"; from: 1 - 0.65 * Motion.amount; to: 1; duration: Motion.ms(520); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.ms(160) }
                    }
                }
                displaced: Transition { NumberAnimation { properties: "y"; duration: Motion.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
                // Indicador de escritura: tres puntos que saltan.
                footer: Item {
                    width: transcript.width
                    readonly property bool active: !!messenger.person.typing
                    height: active ? 42 : 0; visible: height > 1; clip: true
                    Behavior on height { NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
                    onActiveChanged: if (active && transcript.follow) Qt.callLater(transcript.positionViewAtEnd)
                    Rectangle {
                        y: 4; width: 68; height: 34; radius: 17; color: Theme.light ? "#ffffff" : "#2a2c30"
                        scale: parent.active ? 1 : 0.3; transformOrigin: Item.BottomLeft
                        Behavior on scale { SpringAnimation { spring: 5; damping: 0.25; epsilon: 0.002 } }
                        Row {
                            anchors.centerIn: parent; spacing: 6
                            Repeater {
                                model: 3
                                Rectangle {
                                    id: dot
                                    required property int index
                                    width: 8; height: 8; radius: 4; color: messenger.mint
                                    SequentialAnimation on y {
                                        running: !!messenger.person.typing && !Motion.reduced; loops: Animation.Infinite
                                        PauseAnimation { duration: dot.index * 130 }
                                        NumberAnimation { from: 0; to: -7; duration: 220; easing.type: Easing.OutQuad }
                                        NumberAnimation { to: 0; duration: 260; easing.type: Easing.InQuad }
                                        PauseAnimation { duration: (2 - dot.index) * 130 + 180 }
                                    }
                                }
                            }
                        }
                    }
                }
                Paragraph {
                    visible: !transcript.count
                    width: Math.max(1, parent.width - 54); anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: Theme.tr("Escribe un mensaje para empezar.")
                }
            }

            GlassButton {
                visible: !transcript.follow && !transcript.atYEnd && transcript.count
                anchors { right: parent.right; rightMargin: 15; bottom: composer.top; bottomMargin: 12 }
                width: 42; height: 42; symbol: "caret-down"; tint: Theme.light ? "#ffffff" : "#f32a3035"
                Accessible.name: Theme.tr("Ir al último mensaje")
                onClicked: { transcript.follow = true; transcript.positionViewAtEnd() }
            }
            Column {
                id: composer
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 11; rightMargin: 11 }
                spacing: 7
                GlassCard {
                    width: parent.width; height: 51; radius: 18
                    visible: !!messenger.quoteId
                    Glyph { x: 12; width: 19; symbol: "arrow-bend-up-left"; ink: messenger.mint; anchors.verticalCenter: parent.verticalCenter }
                    Label { x: 41; width: parent.width - 95; text: messenger.quoteText; anchors.verticalCenter: parent.verticalCenter }
                    GlassButton {
                        width: 36; height: 36; symbol: "x"; iconSize: 17
                        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                        onClicked: messenger.clearReply()
                    }
                }
                Row {
                    width: parent.width; spacing: 5; visible: !messenger.recording.phase
                    topPadding: 4; bottomPadding: 4
                    GlassButton {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        symbol: "plus"; width: 43; height: 46; enabled: messenger.online; tint: "transparent"; highlight: 0
                        Accessible.name: Theme.tr("Adjuntar")
                        onClicked: options.show()
                    }
                    ChatWrite {
                        id: message
                        width: parent.width - 150; hint: messenger.online ? Theme.tr("Mensaje") : Theme.tr("Sin conexión")
                        onAccepted: messenger.sendText()
                        onTextChanged: {
                            if (!messenger.ready || !messenger.chatId || messenger.restoring) return
                            messenger.dirty = true
                            draftDelay.restart()
                            if (!pause.running && messenger.online) whatsApp.typing(true)
                            pause.restart()
                        }
                    }
                    GlassButton {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        symbol: "sticker"; width: 41; height: 46; enabled: messenger.online && !messenger.waiting; tint: "transparent"; highlight: 0
                        Accessible.name: Theme.tr("Stickers")
                        onClicked: { stickers.custom = ""; stickers.show() }
                    }
                    GlassButton {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        width: 46; height: 46; selected: true; accent: messenger.mint
                        symbol: message.text.trim() ? "paper-plane-tilt" : "microphone"
                        enabled: messenger.online && !messenger.waiting
                        Accessible.name: message.text.trim() ? Theme.tr("Enviar") : Theme.tr("Grabar nota de voz")
                        onClicked: {
                            if (message.text.trim()) messenger.sendText()
                            else { message.input.focus = false; voicePlayer.stop(); whatsApp.record() }
                        }
                    }
                }
                Row {
                    width: parent.width; spacing: 7; visible: !!messenger.recording.phase
                    GlassButton {
                        symbol: "trash"; ink: Theme.danger; width: 48; height: 48
                        onClicked: { voicePlayer.stop(); whatsApp.stopRecording(true) }
                    }
                    VoiceWave {
                        width: parent.width - 110; height: 48
                        levels: messenger.recording.wave || []; seconds: messenger.recording.seconds || 0
                        recording: messenger.recording.phase === "recording"
                        active: voicePlayer.playbackState === MediaPlayer.PlayingState
                        progress: voicePlayer.duration ? voicePlayer.position / voicePlayer.duration : 0
                        onTapped: if (!recording && messenger.recording.url) messenger.play(messenger.recording.url)
                    }
                    GlassButton {
                        width: 48; height: 48; selected: true; accent: messenger.mint
                        symbol: messenger.recording.phase === "recording" ? "stop" : "paper-plane-tilt"
                        enabled: messenger.online && !messenger.waiting
                        onClicked: {
                            if (messenger.recording.phase === "recording") whatsApp.stopRecording(false)
                            else {
                                messenger.waiting = true
                                voicePlayer.stop()
                                whatsApp.send("", messenger.quoteId, "voice", "")
                            }
                        }
                    }
                }
            }
        },
        ChatFind {
            id: finder; page: messenger; chatName: messenger.person.chatName || Theme.tr("Buscar"); accent: messenger.mint
            onChosen: entry => { actions.entry = entry; actions.show() }
        },
        GlassSheet {
            id: actions; page: messenger; title: Theme.tr("Mensaje"); sheetHeight: videoId ? 475 : 415; backdropItem: chat.surface
            property var entry: ({})
            readonly property string videoId: {
                const match = (entry.body || "").match(/https:\/\/(?:www\.)?tiktok\.com\/@[\w.]+\/video\/([0-9]{15,24})\b/)
                return match ? match[1] : ""
            }
            onClosing: entry = ({})
            ElasticView {
                anchors.fill: parent; contentHeight: menu.height + 25
                Column {
                    id: menu; x: 16; width: parent.width - 32; spacing: 12
                    Label {
                        width: parent.width; text: actions.entry.body || actions.entry.caption || ""
                        wrapMode: Text.Wrap; maximumLineCount: 2; color: Theme.secondary
                    }
                    Row {
                        width: parent.width; visible: messenger.online
                        Repeater {
                            model: ["👍","❤️","😂","😮","😢","🙏"]
                            Rectangle {
                                required property string modelData
                                width: parent.width / 6; height: 44; radius: 20
                                color: actions.entry.own === modelData ? messenger.colors[1] : "transparent"
                                Label { anchors.centerIn: parent; text: modelData; font.pixelSize: 26 }
                                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
                                    onTapped: {
                                        whatsApp.react(actions.entry.mid, actions.entry.own === modelData ? "" : modelData)
                                        actions.dismiss()
                                    }
                                }
                            }
                        }
                    }
                    GroupCard {
                        ActionRow {
                            symbol: "arrow-bend-up-left"; ink: messenger.mint; title: Theme.tr("Responder")
                            onClicked: {
                                const entry = actions.entry
                                actions.dismiss()
                                messenger.replyTo(entry.mid, entry.body || entry.caption)
                            }
                        }
                        ActionRow {
                            visible: !!actions.videoId; symbol: "tiktok-logo"; title: Theme.tr("Abrir en TikTok"); ink: "#25f4ee"
                            onClicked: {
                                const id = actions.videoId
                                actions.dismiss()
                                Theme.shell.openApp("tiktok", null, {videoId:id})
                            }
                        }
                        ActionRow {
                            symbol: "copy"; visible: !!actions.entry.body; title: Theme.tr("Copiar texto"); ink: messenger.mint
                            onClicked: { backend.copyText(actions.entry.body); actions.dismiss(); Theme.shell.notify("Texto copiado") }
                        }
                        ActionRow {
                            symbol: actions.entry.starred ? "solid-star" : "star"; ink: "#ffcc55"
                            title: actions.entry.starred ? Theme.tr("Quitar de destacados") : Theme.tr("Destacar en este dispositivo")
                            onClicked: { whatsApp.star(actions.entry.mid, !actions.entry.starred); actions.dismiss() }
                        }
                    }
                }
            }
        },
        GlassSheet {
            id: options; page: messenger; backdropItem: chat.surface; title: Theme.tr("Adjuntar"); sheetHeight: 302
            GroupCard {
                x: 15; width: parent.width - 30
                ActionRow { tile: true; symbol: "images-square"; title: Theme.tr("Galería"); ink: "#e1a5ff"; onClicked: messenger.choose("image") }
                ActionRow { tile: true; symbol: "film-strip"; title: Theme.tr("Vídeo"); ink: "#ffbd86"; onClicked: messenger.choose("video") }
                ActionRow {
                    tile: true; symbol: "camera"; title: Theme.tr("Cámara"); ink: messenger.mint
                    onClicked: { options.dismiss(); Theme.shell.openApp("camera", null, {forChat:messenger.chatId}) }
                }
            }
        },
        GlassSheet {
            id: videoCall; page: messenger; backdropItem: chat.surface; title: Theme.tr("Videollamada")
            property string qr
            property bool ready: false
            sheetHeight: 440
            onClosing: qr = ""
            Column {
                x: 20; width: parent.width - 40; spacing: 15
                Paragraph {
                    text: !videoCall.ready ? Theme.tr("Buscando el contacto…") : videoCall.qr ?
                        "Escanea el QR con tu teléfono para abrir este chat en WhatsApp y toca la cámara para llamar." :
                        "Abre esta conversación en WhatsApp oficial y toca la cámara para iniciar la videollamada."
                }
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 170; height: width; smooth: false; visible: !!videoCall.qr; source: videoCall.qr
                }
                Paragraph { text: Theme.tr("El audio y el vídeo se gestionan en la app oficial."); font.pixelSize: 12 }
            }
        },
        GlassSheet {
            id: custom; page: messenger; title: messenger.chatId ? Theme.tr("Este chat") : Theme.tr("Todos los chats"); sheetHeight: messenger.chatId ? 618 : 510
            backdropItem: chat.opened ? chat.surface : messenger.background
            onClosing: nickname.text = ""
            ElasticView {
                anchors.fill: parent; contentHeight: preferences.height + 32
                Column {
                    id: preferences
                    x: 18; width: parent.width - 36; spacing: 10
                    Row {
                        visible: !!messenger.chatId
                        width: parent.width; spacing: 8
                        GlassField {
                            id: nickname; width: parent.width - 61; hint: Theme.tr("Alias local del chat")
                            input.maximumLength: 70
                            onAccepted: { whatsApp.setAlias(messenger.chatId, text); custom.dismiss() }
                        }
                        GlassButton {
                            symbol: "check"; selected: true; accent: messenger.mint
                            onClicked: { whatsApp.setAlias(messenger.chatId, nickname.text); custom.dismiss() }
                        }
                    }
                    Paragraph { visible: !!messenger.chatId; text: Theme.tr("Solo en este dispositivo. Guardá el campo vacío para restaurar el nombre."); font.pixelSize: 12 }
                    ActionRow {
                        visible: !!messenger.chatId
                        symbol: "push-pin"; ink: messenger.mint; title: Theme.tr("Fijar chat"); toggle: true
                        checked: !!messenger.person.pinned
                        onClicked: whatsApp.pin(messenger.chatId,!checked)
                    }
                    Label { text: Theme.tr("Color de los mensajes"); font.weight: Font.DemiBold }
                    Row {
                        spacing: 12
                        Repeater {
                            model: messenger.palettes
                            GlassButton {
                                required property var modelData
                                required property int index
                                width: Math.min(46, (preferences.width - 48)/5); height: width
                                tint: modelData[0]; ink: "#15151a"
                                symbol: index === messenger.style.palette ? "check" : ""
                                Accessible.name: ["Verde","Azul","Violeta","Rosa","Ámbar"][index]
                                onClicked: messenger.customize({palette:index})
                            }
                        }
                    }
                    Label { text: Theme.tr("Fondo") }
                    Segments {
                        width: parent.width; height: 44; options: ["Negro","Degradado","Sistema","Dibujos"]
                        selected: messenger.style.paper; accent: messenger.mint
                        onPicked: i => messenger.customize({paper:i})
                    }
                    Label { text: Theme.tr("Tamaño de letra") }
                    Segments {
                        width: parent.width; height: 44; options: ["Pequeña","Normal","Grande"]
                        selected: messenger.style.size; accent: messenger.mint
                        onPicked: i => messenger.customize({size:i})
                    }
                    Label { text: Theme.tr("Esquinas de burbujas") }
                    Segments {
                        width: parent.width; height: 44; options: ["Suaves","Clásicas","Redondas"]
                        selected: messenger.style.corners; accent: messenger.mint
                        onPicked: i => messenger.customize({corners:i})
                    }
                    GlassButton {
                        label: messenger.chatId ? Theme.tr("Usar aspecto general") : Theme.tr("Restaurar aspecto")
                        width: parent.width
                        onClicked: {
                            if (messenger.chatId) whatsApp.chatStyle(messenger.chatId,{})
                            else messenger.customize(messenger.defaults)
                        }
                    }
                }
            }
        },
        Stickers {
            id: stickers; page: messenger; backdropItem: chat.surface
            busy: messenger.waiting || !messenger.online || !messenger.foreground
            onBrowse: { picker.forSticker = true; picker.pick("image") }
            onReuse: key => {
                if (!messenger.foreground || !stickers.opened || messenger.waiting) return
                messenger.waiting = true
                whatsApp.view(true, messenger.chatId)
                whatsApp.reuseSticker(key, messenger.quoteId)
            }
            onSend: (path, image) => {
                if (!messenger.foreground || !stickers.opened || messenger.waiting) return
                messenger.waiting = true
                whatsApp.view(true, messenger.chatId)
                if (path) whatsApp.send("", messenger.quoteId, "sticker", path)
                else whatsApp.sendSticker(image, messenger.quoteId)
            }
        },
        MediaPicker {
            id: picker; page: messenger
            property bool forSticker: false
            onChosen: item => {
                if (forSticker) stickers.custom = item.url
                else attachment.preview(item.url, item.kind === "video" ? "video" : "photo", false)
            }
        },
        ChatAttachment {
            id: attachment; page: messenger
            onSendFile: (path, kind, text) => {
                whatsApp.view(messenger.foreground, messenger.chatId)
                whatsApp.send(text, messenger.quoteId, kind, path)
            }
            onSendEdited: (text, image) => {
                whatsApp.view(messenger.foreground, messenger.chatId)
                whatsApp.sendDrawing(text, messenger.quoteId, image)
            }
        }
    ]
}
