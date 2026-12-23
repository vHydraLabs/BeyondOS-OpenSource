import QtQuick
import "../BeyondUI"

// Bloqueo de PC. Reposo: reloj sobre el fondo. Al tocar una tecla: cuenta y contraseña. AOD: negro y reloj tenue.
FocusScope {
    id: screen
    required property var sheet
    required property var shell
    readonly property var users: shell.users
    readonly property var people: users ? users.users : []
    readonly property bool aod: shell.aod
    property bool asking: false
    property string chosen: users ? users.me : ""
    property string error: ""
    property bool waiting: false
    property point drift: Qt.point(0, 0)
    readonly property var person: people.find(p => p.name === chosen) || null
    // Otra persona siempre pasa por el servicio de cuentas, tenga o no contraseña.
    readonly property bool other: !!users && !!chosen && chosen !== users.me
    readonly property bool needsSecret: other ? !!person && person.password : shell.pinEnabled

    function reset() { asking = false; secret.text = ""; error = ""; waiting = false; chosen = users ? users.me : "" }
    function begin() {
        shell.wake()
        if (!needsSecret && people.length < 2) { sheet.unlock(); return }
        asking = true
        if (needsSecret) secret.input.forceActiveFocus()
        else forceActiveFocus()
    }
    function submit() {
        if (waiting) return
        error = ""
        if (!needsSecret && !other) { sheet.unlock(); return }
        waiting = true
        if (users) users.login(chosen, secret.text)
        else device.verify(secret.text)
    }
    function failed(message) { waiting = false; error = message; secret.text = ""; secret.input.forceActiveFocus() }
    Component.onCompleted: { if (users) users.refresh(); forceActiveFocus() }
    onAodChanged: if (aod) reset()
    Connections {
        target: screen.sheet
        function onLockedChanged() {
            screen.reset()
            if (screen.sheet.locked) { if (screen.users) screen.users.refresh(); Qt.callLater(screen.forceActiveFocus) }
        }
        function onBootingChanged() { if (!screen.sheet.booting) screen.forceActiveFocus() }
    }
    Connections {
        target: screen.users
        ignoreUnknownSignals: true
        function onChanged() { if (!screen.asking) screen.chosen = screen.users.me }
        function onFinished(op, ok, message) {
            if (!screen.waiting) return
            if (!ok) screen.failed(message)
            else if (op === "login") screen.sheet.unlock()
        }
    }
    Connections {
        target: device
        enabled: !screen.users
        function onUnlocked() { if (screen.waiting) screen.sheet.unlock() }
        function onLockError(message) { if (screen.waiting) screen.failed(message) }
    }
    Keys.onPressed: event => {
        if (sheet.booting || !sheet.locked) return
        event.accepted = true
        if (event.key === Qt.Key_Escape) reset()
        else if (!asking) begin()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) submit()
    }
    // El AOD se mueve un poco cada minuto para no marcar la pantalla.
    Timer {
        interval: 60000; repeat: true; running: screen.aod
        onTriggered: screen.drift = Qt.point(Math.random() * 80 - 40, Math.random() * 60 - 30)
    }

    Image {
        id: paper
        anchors.fill: parent
        source: Theme.options.wallpaper || "../wallpaper.jpg"
        fillMode: Image.PreserveAspectCrop; asynchronous: true
        sourceSize.width: 1920
        onStatusChanged: if (status === Image.Ready) Qt.callLater(frost.refresh)
    }
    GlassTexture { id: frost; scene: paper; reduction: 3 }
    ShaderEffect {
        anchors.fill: parent
        property var source: frost
        opacity: screen.asking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(280) } }
    }
    Rectangle {
        anchors.fill: parent; color: "black"
        opacity: screen.asking ? 0.4 : 0.18
        Behavior on opacity { NumberAnimation { duration: Motion.ms(280) } }
    }
    Rectangle {
        anchors.fill: parent; color: "black"; visible: opacity > 0
        opacity: screen.aod ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(650) } }
    }
    MouseArea { anchors.fill: parent; onClicked: if (!screen.asking) screen.begin() }

    Column {
        x: (parent.width - width) / 2 + (screen.aod ? screen.drift.x : 0)
        y: screen.aod ? parent.height * 0.34 + screen.drift.y : screen.asking ? parent.height * 0.07 : parent.height * 0.16
        opacity: screen.aod ? 0.55 : 1
        Behavior on y { NumberAnimation { duration: Motion.ms(520); easing.type: Easing.OutCubic } }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(screen.shell.clock.now, "HH:mm"); color: "white"
            font { pixelSize: screen.asking ? 76 : Math.min(180, screen.height * 0.2); weight: Font.Light; letterSpacing: -3 }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: screen.shell.clock.now.toLocaleDateString(Theme.locale, Theme.longDate)
            color: "white"; font.pixelSize: 22
        }
    }
    Label {
        visible: !screen.asking && !screen.aod
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 46 }
        text: Theme.tr("Pulsa una tecla para entrar"); color: "white"; font.pixelSize: 14
    }

    Column {
        visible: screen.asking && !screen.aod
        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.36; spacing: 18
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; spacing: 22
            Repeater {
                model: screen.people
                Column {
                    id: face
                    required property var modelData
                    readonly property bool picked: modelData.name === screen.chosen
                    width: 100; spacing: 8
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: face.picked ? 92 : 68; height: width; radius: width / 2
                        color: face.picked ? Theme.accent : "#59ffffff"
                        Behavior on width { NumberAnimation { duration: Motion.ms(180) } }
                        Label { anchors.centerIn: parent; text: face.modelData.full.charAt(0).toUpperCase(); font.pixelSize: parent.width * 0.42; color: face.picked ? "#10202c" : "white" }
                        TapHandler {
                            onTapped: {
                                screen.chosen = face.modelData.name; secret.text = ""; screen.error = ""
                                if (screen.needsSecret) secret.input.forceActiveFocus()
                                else screen.forceActiveFocus()
                            }
                        }
                    }
                    Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: face.modelData.full; color: "white" }
                }
            }
        }
        GlassField {
            id: secret
            visible: screen.needsSecret
            anchors.horizontalCenter: parent.horizontalCenter; width: 320; secret: true
            hint: screen.users ? "Contraseña" : "PIN"; symbol: "key"
            onAccepted: screen.submit()
            Keys.onEscapePressed: screen.reset()
        }
        GlassButton {
            anchors.horizontalCenter: parent.horizontalCenter
            label: screen.waiting ? Theme.tr("Comprobando…") : Theme.tr("Entrar")
            enabled: !screen.waiting; selected: true
            onClicked: screen.submit()
        }
        Label { anchors.horizontalCenter: parent.horizontalCenter; visible: !!screen.error; text: Theme.tr(screen.error); color: Theme.danger }
    }
}
