import QtQuick
import "../BeyondUI"

AppPage {
    id: calc
    title: Theme.tr("Calculadora")
    compact: true
    action: "clock-counter-clockwise"
    accent: Theme.options.autoAccent ? Theme.accent : "#ffbb78"
    property var history: Theme.load("calculations", [])
    property int mode: 0
    property bool degrees: Theme.load("degrees", true)
    onOpened: payload => { if (payload.mode !== undefined) mode = payload.mode }
    property var tokens: []
    property string input: Theme.load("answer", "0")
    property bool fresh: true
    property bool replace: false
    property string previous: ""
    property bool invalid: false
    readonly property string expression: tokens.join(" ").replace(/\./g, ",")
    onTriggered: records.show()

    function format(number) {
        return String(Number(number.toPrecision(12)))
    }
    function reset() {
        tokens = []
        previous = ""
        input = "0"
        fresh = true
        invalid = false
    }
    function evaluate(values) {
        let sum = 0
        let term = Number(values[0])
        for (let i = 1; i < values.length; i += 2) {
            const n = Number(values[i + 1])
            switch (values[i]) {
            case "×": term *= n; break
            case "÷": term /= n; break
            case "+": sum += term; term = n; break
            case "−": sum += term; term = -n; break
            }
        }
        return sum + term
    }
    function scientific(key) {
        if (key === "DEG" || key === "RAD") {
            degrees = !degrees
            Theme.save("degrees", degrees)
            return
        }
        if (invalid) reset()
        const n = Number(input)
        const angle = degrees ? n * Math.PI / 180 : n
        let result
        switch (key) {
        case "sin": result = Math.sin(angle); break
        case "cos": result = Math.cos(angle); break
        case "tan": result = Math.abs(Math.cos(angle)) < 1e-13 ? NaN : Math.tan(angle); break
        case "√": result = Math.sqrt(n); break
        case "ln": result = Math.log(n); break
        case "log": result = Math.log10(n); break
        case "x²": result = n * n; break
        case "π": result = Math.PI; break
        case "e": result = Math.E; break
        case "1/x": result = 1 / n; break
        case "n!":
            result = Number.isInteger(n) && n >= 0 && n <= 170 ? 1 : NaN
            if (isFinite(result)) for (let i=2; i<=n; ++i) result *= i
            break
        }
        invalid = !isFinite(result)
        if (invalid) return
        const constant = key === "π" || key === "e"
        const operation = constant ? key : key + "(" + input + ")"
        input = format(Math.abs(result) < 1e-14 && ["sin","cos","tan"].includes(key) ? 0 : result)
        previous = tokens.length ? "" : operation
        fresh = !tokens.length
        replace = true
        if (!constant) {
            history = [{text:operation, value:input}].concat(history).slice(0,60)
            Theme.save("calculations", history)
            Theme.save("answer", input)
        }
        resultMotion.restart()
    }
    function press(key) {
        const replacing = replace
        replace = false
        if (invalid || key === "AC") reset()
        if (key === "AC") return
        if (key === "⌫") {
            if (fresh && tokens.length) {
                input = tokens[tokens.length - 2]
                tokens = tokens.slice(0, -2)
            } else {
                input = input.includes("e") ? "0" : input.slice(0, -1)
                if (input === "-" || !input) input = "0"
            }
            fresh = false
            previous = ""
            return
        }
        if (key === "±") {
            input = format(-Number(input))
            fresh = false
        } else if (key === "%") {
            const op = tokens[tokens.length - 1]
            const base = op === "+" || op === "−" ? evaluate(tokens.slice(0, -1)) : 1
            input = format(base * Number(input) / 100)
            fresh = false
        } else if (["+", "−", "×", "÷"].indexOf(key) >= 0) {
            tokens = fresh && tokens.length ? tokens.slice(0, -1).concat(key) : tokens.concat([input, key])
            fresh = true
        } else if (key === "=") {
            const values = tokens.concat(input)
            const result = evaluate(values)
            previous = values.join(" ").replace(/\./g, ",") + " ="
            invalid = !isFinite(result)
            tokens = []
            fresh = true
            if (!invalid) {
                input = format(result)
                if (values.length < 3) { resultMotion.restart(); return }  // "=" sin operación: no ensucia el historial
                history = [{text: previous, value: input}].concat(history).slice(0, 60)
                Theme.save("calculations", history)
                Theme.save("answer", input)
            }
            resultMotion.restart()
            return
        } else {
            if (fresh || replacing) input = "0"
            fresh = false
            if (key === ",") {
                if (!input.includes(".") && !input.includes("e")) input += "."
            } else if (input.length < 14 && !input.includes("e")) {
                input = input === "0" ? key : input + key
            }
        }
        previous = ""
    }
    Keys.onPressed: event => {
        const map = {"*": "×", "/": "÷", "-": "−", ".": ","}
        const key = map[event.text] || event.text
        if (event.key === Qt.Key_Backspace) press("⌫")
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) press("=")
        else if (key && "0123456789,=+−×÷%".includes(key)) press(key)
        else return
        event.accepted = true
    }

    Segments {
        x: 16; width: parent.width - 32; height: 46
        options: ["Normal","Científica","Conversor"]; accent: calc.accent
        selected: calc.mode
        onPicked: index => { calc.mode = index; calc.forceActiveFocus() }
    }
    Converter {
        visible: calc.mode === 2
        anchors.fill: parent; anchors.topMargin: 58
    }
    Item {
        visible: calc.mode !== 2
        anchors.fill: parent
        anchors.margins: 16
        anchors.topMargin: 56
        Label {
            anchors { left: parent.left; right: parent.right; bottom: answer.top; bottomMargin: 4 }
            horizontalAlignment: Text.AlignRight
            color: Theme.secondary; elide: Text.ElideLeft
            text: calc.previous || calc.expression
            font.pixelSize: 21
        }
        Label {
            id: answer
            anchors { left: parent.left; right: parent.right; bottom: pad.top; bottomMargin: 12 }
            height: Math.min(104, parent.height * 0.17)
            horizontalAlignment: Text.AlignRight
            fontSizeMode: Text.Fit; minimumPixelSize: 18
            text: calc.invalid ? Theme.tr("Operación no válida") : calc.input.replace(".", ",")
            color: calc.invalid ? Theme.danger : Theme.text
            font { pixelSize: 76; weight: Font.Light; letterSpacing: -1.5 }
            transformOrigin: Item.Right
            SequentialAnimation on scale {
                id: resultMotion; running: false
                NumberAnimation { from: 0.84; to: 1; duration: 380; easing.type: Easing.OutBack }
            }
        }
        Grid {
            id: pad
            readonly property int lines: calc.mode === 1 ? 8 : 5
            readonly property real diameter: Math.floor(Math.min((parent.width - 3 * 8) / 4,
                (parent.height * 0.86 - rowSpacing * (lines - 1)) / lines))
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 4
            rowSpacing: calc.mode === 1 ? 4 : 8
            columnSpacing: Math.min(16, (parent.width - 4 * diameter) / 3)
            Repeater {
                model: (calc.mode === 1 ? ["sin","cos","tan",calc.degrees ? "DEG" : "RAD","√","ln","log","x²","π","e","n!","1/x"] : [])
                    .concat(["AC","±","%","÷","7","8","9","×","4","5","6","−","1","2","3","+","⌫","0",",","="])
                GlassButton {
                    required property string modelData
                    required property int index
                    readonly property bool scientificKey: calc.mode === 1 && index < 12
                    width: pad.diameter; height: width; radius: width / 2
                    fontSize: Math.min(scientificKey ? 19 : 34, Math.round(height * 0.42))
                    labelPadding: scientificKey ? 3 : 6
                    label: modelData === "⌫" ? "" : modelData
                    symbol: modelData === "⌫" ? "backspace" : ""
                    iconSize: Math.min(32, width * 0.48)
                    highlight: 0.34
                    selected: index % 4 === 3 && !scientificKey
                    accent: calc.accent
                    ink: scientificKey ? (Theme.light ? "#2a63d6" : "#c8e2ff") : ["AC","±","%"].includes(modelData) ? "white" : Theme.text
                    tint: selected ? calc.accent : scientificKey ? "#20252b" : ["AC","±","%"].includes(modelData) ? "#505053" : "#262628"
                    onClicked: if (scientificKey) calc.scientific(modelData); else calc.press(modelData)
                }
            }
        }
    }
    sheets: GlassSheet {
        id: records
        page: calc; title: Theme.tr("Historial"); sheetHeight: 500
        action: calc.history.length ? "trash-simple" : ""
        onTriggered: {
            calc.history = []
            Theme.save("calculations", [])
        }
        Label { visible: !calc.history.length; text: Theme.tr("Sin operaciones"); color: Theme.secondary; anchors.centerIn: parent }
        ElasticList {
            id: list
            anchors.fill: parent; anchors.margins: 12
            model: calc.history
            delegate: GlassCard {
                required property var modelData
                width: list.width; height: 76; radius: 20; interactive: true
                onClicked: {
                    calc.reset()
                    calc.input = modelData.value
                    records.dismiss()
                }
                Column {
                    x: 16; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; text: modelData.text; color: Theme.secondary; font.pixelSize: 14 }
                    Label { width: parent.width; text: modelData.value.replace(".", ","); font.pixelSize: 22 }
                }
            }
        }
    }
}
