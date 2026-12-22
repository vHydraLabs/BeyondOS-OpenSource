import QtQuick

// El único teclado del sistema. Las medidas son fracciones del ancho (w) y del alto (h),
// tomadas de la referencia. No guarda ni registra lo que se escribe.
Item {
    id: keyboard
    property var target
    property real bottomInset: 0          // franja del indicador de inicio: solo fondo
    property bool caps: false
    property bool locked: false
    property int page: 0                  // 0 letras, 1 símbolos, 2 más símbolos
    property bool emoji: false
    signal done()                         // cerrar el teclado y aceptar
    signal submit()                       // aceptar sin cerrar (enviar, siguiente)

    onTargetChanged: if (target) { emoji = false; caps = false; locked = false; page = 0; release() }

    readonly property bool secret: !!target && (target.echoMode !== undefined && target.echoMode !== TextInput.Normal
                                                || !!(target.inputMethodHints & (Qt.ImhHiddenText | Qt.ImhSensitiveData)))
    readonly property bool multiline: !!target && (target.multiline === true || target.textFormat !== undefined)
    readonly property int enterType: target ? target.EnterKey.type : Qt.EnterKeyDefault
    readonly property string enterSymbol: enterType === Qt.EnterKeySearch ? "magnifying-glass"
        : enterType === Qt.EnterKeySend ? "paper-plane-tilt"
        : enterType === Qt.EnterKeyNext ? "arrow-right"
        : enterType === Qt.EnterKeyDone ? "check" : "key-return"

    readonly property bool light: Theme.light
    readonly property color ink: light ? "#0d0d0f" : "#ffffff"
    readonly property color faint: light ? "#55565b" : "#b4b5ba"
    readonly property color keyFill: light ? "#f7f7f7" : "#4b4c51"
    readonly property color utilFill: light ? "#9e9fa3" : "#2e2f33"
    readonly property color enterFill: "#394cf5"

    readonly property real edge: Math.max(2, width * 0.006)
    readonly property real gap: width * 0.0175
    readonly property real pitch: (width - 2 * edge + gap) / 10
    readonly property var rowY: [167, 286, 435, 585, 735]
    readonly property var rowH: [97, 122, 122, 123, 122]
    function vertical(units) { return height * units / 877 }
    function letterSize(keyHeight) { return Math.round(Math.min(width * 0.047, keyHeight * 0.55)) }

    // ---- Distribución: fila, columna y ancho en unidades de tecla ----
    readonly property var layout: {
        const out = []
        const add = (row, col, span, kind, text, alts, hint) =>
            out.push({row: row, col: col, span: span, kind: kind, text: text || "", alts: alts || [], hint: hint || ""})
        const line = (row, text, offset, hints, accents) => Array.from(text).forEach((c, i) => {
            const hint = hints && hints[i] !== " " ? hints[i] || "" : ""
            const alts = ((accents && accents[c]) || []).slice()
            if (hint) alts.push(hint)
            add(row, offset + i, 1, "char", c, alts, hint)
        })
        const marks = {a: ["á", "à", "ä", "â"], e: ["é", "è", "ë", "ê"], i: ["í", "ì", "ï", "î"],
                       o: ["ó", "ò", "ö", "ô"], u: ["ú", "ü", "ù", "û"], n: ["ñ"], c: ["ç"]}
        if (emoji) {
            const sets = ["😀😂🤣😊😍🥰😘😎🤩😢", "😭😡🤔😴🙄😅😉😜🤗🥳", "👍👎👏🙏💪👌🤞🤝👋🙌", "🔥✨💯🎉💙🎶🚀"]
            sets.forEach((set, row) => set.match(/[\uD800-\uDBFF][\uDC00-\uDFFF]|[^]/g).forEach((c, i) => add(row, i, 1, "emoji", c)))
            add(3, 8.67, 1.33, "erase")
        } else {
            line(0, "1234567890", 0)
            if (page === 0) {
                const spanish = Theme.lang === "es"
                line(1, "qwertyuiop", 0, null, marks)
                line(2, spanish ? "asdfghjklñ" : "asdfghjkl", spanish ? 0 : 0.5, "-/:;()$&@", marks)
                add(3, 0, 1.33, "shift")
                line(3, "zxcvbnm", 1.5, "~.,?!'\"", marks)
            } else {
                line(1, page === 1 ? "-/:;()$&@\"" : "[]{}#%^*+=", 0)
                line(2, page === 1 ? "_\\|<>~€£#%" : "`°·•×÷±«»§", 0)
                add(3, 0, 1.33, "page", page === 1 ? "#+=" : "123")
                line(3, ".,?!¿¡'", 1.5)
            }
            add(3, 8.67, 1.33, "erase")
        }
        add(4, 0, 1.055, "mode", page || emoji ? "ABC" : "123")
        add(4, 1.055, 1.055, "smile")
        add(4, 2.11, 1.06, "char", ",")
        add(4, 3.17, 4.43, "space", Theme.tr("espacio"))
        add(4, 7.6, 1.07, "char", ".")
        add(4, 8.67, 1.33, "enter")
        return out
    }

    // ---- Escritura ----
    function type(key) {
        if (!target) return
        const start = target.selectionStart
        const end = target.selectionEnd
        if (start < end) target.remove(start, end)
        if (key === "delete") {
            if (start === end && start > 0) {
                const pair = /[\uD800-\uDBFF][\uDC00-\uDFFF]$/.test(target.text.slice(Math.max(0, start - 2), start))
                target.remove(start - (pair ? 2 : 1), start)
            }
        } else {
            target.insert(start, key)
            if (!locked) caps = false
        }
    }
    function pressShift() {
        if (locked) { locked = false; caps = false }
        else if (caps && doubleTap.running) locked = true
        else { caps = !caps; doubleTap.restart() }
    }
    Timer { id: doubleTap; interval: 350 }
    function enter() {
        if (enterType === Qt.EnterKeySend || enterType === Qt.EnterKeyNext) submit()
        else if (multiline) type("\n")
        else done()
    }
    function tapped(data, label) {
        if (data.kind === "char" || data.kind === "emoji") type(label)
        else if (data.kind === "space") type(" ")
        else if (data.kind === "shift") pressShift()
        else if (data.kind === "page") page = page === 1 ? 2 : 1
        else if (data.kind === "mode") {
            const letters = page > 0 || emoji
            emoji = false
            page = letters ? 0 : 1
        } else if (data.kind === "smile") { page = 0; emoji = !emoji }
        else if (data.kind === "enter") enter()
    }

    // ---- Vista previa y alternativas ----
    property Item hot: null               // tecla bajo el dedo
    property var choices: []              // alternativas abiertas (pulsación larga)
    property int choice: 0
    function release() { hot = null; choices = [] }

    MouseArea { anchors.fill: parent; anchors.bottomMargin: -keyboard.bottomInset }
    GlassCard {
        width: parent.width
        height: parent.height + keyboard.bottomInset + radius
        radius: Math.min(30, parent.width * 0.07)
        source: Theme.texture
        adaptTint: false
        tint: keyboard.light ? "#f0c3c4c8" : "#ee1b1c1f"
        tintEnd: tint
        highlight: 0; refraction: 0; shadow: false
    }

    // Barra superior: edición y ocultar.
    Row {
        width: parent.width; height: keyboard.vertical(167)
        Repeater {
            model: ["Todo", "Cortar", "Copiar", "Pegar", "Ocultar"]
            Item {
                id: action
                required property string modelData
                required property int index
                width: keyboard.width * (index === 4 ? 0.12 : 0.22); height: parent.height
                enabled: !!keyboard.target && (index === 4 || (!keyboard.secret && (index === 0 ||
                    (index === 3 ? keyboard.target.canPaste : keyboard.target.selectionStart !== keyboard.target.selectionEnd))))
                opacity: enabled ? press.pressed ? 0.45 : 1 : 0.35
                Accessible.role: Accessible.Button
                Accessible.name: Theme.tr(modelData)
                Label {
                    anchors.centerIn: parent; visible: action.index < 4
                    text: Theme.tr(action.modelData); color: keyboard.ink
                    font.pixelSize: Math.round(Math.min(keyboard.width * 0.038, action.height * 0.46))
                }
                Glyph {
                    anchors.centerIn: parent; visible: action.index === 4
                    width: Math.min(keyboard.width * 0.055, action.height * 0.6)
                    symbol: "caret-down"; ink: keyboard.ink
                }
                TapHandler {
                    id: press
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        const field = keyboard.target
                        if (!field) return
                        if (action.index === 4) { field.focus = false; return }
                        if (keyboard.secret) return
                        if (action.index === 0) field.selectAll()
                        if (action.index === 1) field.cut()
                        if (action.index === 2) field.copy()
                        if (action.index === 3) field.paste()
                    }
                }
            }
        }
    }

    Repeater {
        model: keyboard.layout
        Item {
            id: key
            required property var modelData
            readonly property string kind: modelData.kind
            readonly property bool shifted: keyboard.caps && kind === "char"
            readonly property string label: shifted ? modelData.text.toUpperCase() : modelData.text
            readonly property bool utility: kind === "mode" || kind === "smile" || kind === "page" || kind === "erase"
                                            || kind === "shift" && !keyboard.caps
            readonly property color fill: kind === "enter" ? keyboard.enterFill : utility ? keyboard.utilFill
                                          : kind === "shift" ? (keyboard.light ? "#f7f7f7" : "#f2f2f4") : keyboard.keyFill
            readonly property color mark: kind === "enter" ? "#ffffff"
                                          : kind === "shift" && keyboard.caps ? "#0d0d0f" : keyboard.ink
            property bool down: false
            property bool longUsed: false
            property point from
            property point last
            objectName: "key:" + (modelData.text && kind !== "space" ? modelData.text : kind)
            Accessible.role: Accessible.Button
            Accessible.name: kind === "erase" ? Theme.tr("Borrar") : kind === "shift" ? Theme.tr("Mayúsculas")
                : kind === "enter" ? "Enter" : kind === "smile" ? "Emojis" : label
            x: keyboard.edge + modelData.col * keyboard.pitch
            y: keyboard.vertical(keyboard.rowY[modelData.row])
            width: modelData.span * keyboard.pitch - keyboard.gap
            height: keyboard.vertical(keyboard.rowH[modelData.row])

            function lift(commit) {
                if (!down) return
                down = false
                hold.stop(); repeat.stop()
                const alternative = keyboard.hot === key && keyboard.choices.length ? keyboard.choices[keyboard.choice] : ""
                if (keyboard.hot === key) keyboard.release()
                if (!commit || kind === "erase") return
                if (alternative) keyboard.type(alternative)
                else if (!longUsed && last.x > -width * 0.3 && last.x < width * 1.3 && last.y > -height * 0.5 && last.y < height * 1.5)
                    keyboard.tapped(modelData, label)
            }

            Rectangle {
                anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: -1
                radius: face.radius; color: keyboard.light ? "#8b8c91" : "#80000000"
            }
            Rectangle {
                id: face
                anchors.fill: parent
                radius: Math.min(keyboard.width * 0.019, parent.height * 0.24)
                color: !key.down ? key.fill : key.kind === "enter" ? Qt.darker(key.fill, 1.3)
                       : key.utility ? keyboard.keyFill : keyboard.utilFill
            }
            Label {
                visible: !!key.modelData.hint
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.07
                text: key.modelData.hint; color: keyboard.faint
                font.pixelSize: Math.round(Math.min(keyboard.width * 0.025, key.height * 0.27))
            }
            Label {
                visible: !!key.label && key.kind !== "enter"
                anchors.centerIn: parent
                anchors.verticalCenterOffset: key.modelData.hint ? parent.height * 0.11 : 0
                text: key.label; color: key.mark
                font.pixelSize: key.kind === "emoji" ? Math.round(keyboard.letterSize(key.height) * 1.2)
                    : key.kind === "space" || key.kind === "mode" || key.kind === "page"
                      ? Math.round(keyboard.letterSize(key.height) * 0.8) : keyboard.letterSize(key.height)
            }
            Glyph {
                readonly property string icon: key.kind === "erase" ? "backspace" : key.kind === "smile" ? "smiley"
                    : key.kind === "enter" ? keyboard.enterSymbol
                    : key.kind === "shift" ? (keyboard.caps ? "arrow-fat-up-fill" : "arrow-fat-up") : ""
                visible: !!icon; anchors.centerIn: parent
                width: Math.round(Math.min(keyboard.width * 0.06, key.height * 0.62))
                symbol: icon; ink: key.mark
            }
            Rectangle {   // bloqueo de mayúsculas
                visible: key.kind === "shift" && keyboard.locked
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: parent.height * 0.1
                width: parent.width * 0.4; height: 2; radius: 1; color: key.mark
            }

            PointHandler {
                id: finger
                margin: keyboard.gap / 2
                onActiveChanged: {
                    if (!active) { key.lift(true); return }
                    key.down = true; key.longUsed = false
                    key.from = point.position; key.last = point.position
                    if (key.kind === "erase") { keyboard.type("delete"); repeat.interval = 400; repeat.start(); return }
                    keyboard.release()
                    keyboard.hot = key
                    hold.restart()
                }
                onPointChanged: {
                    if (!active || !key.down) return
                    key.last = point.position
                    if (keyboard.hot !== key || !keyboard.choices.length) return
                    if (Math.abs(point.position.x - key.from.x) < 8) return
                    const at = key.mapToItem(keyboard, point.position.x, 0).x
                    keyboard.choice = Math.max(0, Math.min(keyboard.choices.length - 1,
                                                           Math.floor((at - popup.x - popup.pad) / popup.cell)))
                }
            }
            Timer {
                id: hold
                interval: 380
                onTriggered: {
                    if (key.kind === "enter" && keyboard.enterType === Qt.EnterKeySend && keyboard.multiline) {
                        key.longUsed = true
                        keyboard.type("\n")
                    } else if (key.modelData.alts.length && keyboard.hot === key) {
                        keyboard.choice = 0
                        keyboard.choices = keyboard.caps ? key.modelData.alts.map(c => c.toUpperCase()) : key.modelData.alts
                    }
                }
            }
            Timer {
                id: repeat
                repeat: true
                onTriggered: { interval = 70; if (key.down) keyboard.type("delete"); else stop() }
            }
            Component.onDestruction: if (keyboard.hot === key) keyboard.release()
        }
    }

    // Vista previa de la letra (nunca en contraseñas).
    Rectangle {
        id: bubble
        objectName: "preview"
        readonly property Item key: keyboard.hot
        visible: !!key && !keyboard.secret && !keyboard.choices.length && key.kind === "char" && key.modelData.row > 0
                 && key.modelData.row < 4
        width: key ? key.width * 1.5 : 0; height: key ? key.height * 1.25 : 0
        x: key ? Math.max(2, Math.min(keyboard.width - width - 2, key.x + (key.width - width) / 2)) : 0
        y: key ? key.y - height - 2 : 0
        radius: keyboard.width * 0.028
        color: keyboard.light ? "#ffffff" : "#6a6b71"
        border { width: 1; color: keyboard.light ? "#26000000" : "#30ffffff" }
        Label {
            anchors.centerIn: parent
            text: bubble.key ? bubble.key.label : ""; color: keyboard.ink
            font.pixelSize: bubble.key ? Math.round(keyboard.letterSize(bubble.key.height) * 1.45) : 1
        }
    }
    Rectangle {
        id: popup
        objectName: "alternatives"
        readonly property Item key: keyboard.hot
        readonly property real pad: 4
        readonly property real cell: keyboard.pitch * 1.05
        visible: !!key && keyboard.choices.length > 0
        width: keyboard.choices.length * cell + pad * 2; height: key ? key.height * 1.25 : 0
        x: key ? Math.max(2, Math.min(keyboard.width - width - 2, key.x + (key.width - cell) / 2 - pad)) : 0
        y: key ? key.y - height - 2 : 0
        radius: keyboard.width * 0.028
        color: keyboard.light ? "#ffffff" : "#5c5d63"
        border { width: 1; color: keyboard.light ? "#26000000" : "#30ffffff" }
        Row {
            x: popup.pad; y: popup.pad; height: parent.height - popup.pad * 2
            Repeater {
                model: keyboard.choices
                Rectangle {
                    id: option
                    required property string modelData
                    required property int index
                    width: popup.cell; height: parent.height
                    radius: popup.radius - popup.pad
                    color: keyboard.choice === index ? keyboard.enterFill : "transparent"
                    Label {
                        anchors.centerIn: parent; text: option.modelData
                        color: keyboard.choice === option.index ? "#ffffff" : keyboard.ink
                        font.pixelSize: popup.key ? keyboard.letterSize(popup.key.height) : 1
                    }
                }
            }
        }
    }
}
