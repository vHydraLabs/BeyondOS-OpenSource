import QtQuick
import "../BeyondUI"

ElasticView {
    id: converter
    property bool currency: true
    property int base: 2
    readonly property var bases: [2,8,10,16]
    readonly property var codes: ["USD","PYG","EUR","ARS","BRL","GBP","CLP","UYU","PEN","BOB","MXN","COP","CAD","AUD","CNY","JPY","CHF","KRW","INR"]
    property bool pickingFirst: false
    property bool expanded: false
    readonly property var pair: Theme.pair
    readonly property var rates: Theme.shell.rates
    readonly property string amount: field.text.trim().toUpperCase()
    contentHeight: layout.implicitHeight + 30

    function convert(input, from, to) {
        const digits = "0123456789ABCDEF"
        const negative = input.startsWith("-")
        const value = negative ? input.slice(1) : input
        if (!value) return "—"
        const answer = [0]
        for (let i=0; i<value.length; i++) {
            let carry = digits.indexOf(value[i])
            if (carry < 0 || carry >= from) return "Número no válido"
            for (let j=0; j<answer.length; j++) {
                carry += answer[j] * from
                answer[j] = carry % to
                carry = Math.floor(carry / to)
            }
            while (carry > 0) { answer.push(carry % to); carry = Math.floor(carry / to) }
        }
        return (negative && answer.some(n => n !== 0) ? "-" : "") + answer.reverse().map(n => digits[n]).join("")
    }
    function setCodes(from, to) {
        Theme.pair = [from,to]
        Theme.save("currencyPair", Theme.pair)
        expanded = false
    }
    Column {
        id: layout
        x: 17; width: parent.width - 34; spacing: 13
        Segments {
            width: parent.width; options: ["Divisas","Sistemas numéricos"]
            selected: converter.currency ? 0 : 1
            onPicked: value => {
                converter.currency = value === 0
                field.text = value === 0 ? "1" : "255"
                converter.expanded = false
            }
        }
        GlassField {
            id: field
            width: parent.width; text: "1"; hint: converter.currency ? Theme.tr("Importe") : Theme.tr("Número")
            input.maximumLength: 96
            input.font.pixelSize: 22
            onAccepted: converter.forceActiveFocus()
        }
        Row {
            width: parent.width; visible: converter.currency; spacing: 8
            GlassButton {
                width: (parent.width - 62) / 2; label: converter.pair[0]; symbol: "caret-down"
                onClicked: { converter.pickingFirst = true; converter.expanded = !converter.expanded; converter.forceActiveFocus() }
            }
            GlassButton { symbol: "arrows-clockwise"; onClicked: converter.setCodes(converter.pair[1],converter.pair[0]) }
            GlassButton {
                width: (parent.width - 62) / 2; label: converter.pair[1]; symbol: "caret-down"
                onClicked: { converter.pickingFirst = false; converter.expanded = !converter.expanded; converter.forceActiveFocus() }
            }
        }
        Grid {
            width: parent.width; columns: 4; spacing: 5; visible: converter.expanded
            Repeater {
                model: converter.codes
                GlassButton {
                    required property string modelData
                    width: (parent.width - 15) / 4; height: 38; label: modelData; fontSize: 13
                    onClicked: converter.setCodes(converter.pickingFirst ? modelData : converter.pair[0],
                                                  converter.pickingFirst ? converter.pair[1] : modelData)
                }
            }
        }
        GlassCard {
            width: parent.width; height: 143; visible: converter.currency
            Label { x: 16; y: 14; text: Theme.tr("Resultado en ") + converter.pair[1]; color: Theme.secondary }
            Label {
                x: 16; y: 38; width: parent.width - 32; font.pixelSize: 36
                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 16; font.weight: Font.DemiBold
                text: Theme.exchange(converter.amount, converter.rates.values)
            }
            Label {
                x: 16; y: 103; font.pixelSize: 12; color: Theme.secondary
                text: converter.rates.updated ? Theme.tr("Coinbase · ") + Qt.formatDateTime(new Date(converter.rates.updated),"dd/MM · HH:mm") : Theme.tr("Esperando cotizaciones")
            }
        }
        GlassButton {
            visible: converter.currency; width: parent.width; symbol: "arrow-clockwise"
            label: Theme.shell.ratesUnavailable ? Theme.tr("Sin conexión · Reintentar") : Theme.tr("Actualizar cotizaciones")
            onClicked: device.fetchRates()
        }
        Segments {
            visible: !converter.currency; width: parent.width; options: ["BIN","OCT","DEC","HEX"]
            selected: converter.base; onPicked: index => converter.base = index
        }
        Repeater {
            model: converter.currency ? [] : ["Binario","Octal","Decimal","Hexadecimal"]
            GlassCard {
                id: result
                required property int index
                required property string modelData
                width: parent.width; height: output.implicitHeight + 55
                Label { x: 16; y: 10; text: result.modelData; font.pixelSize: 13; color: Theme.secondary }
                Label {
                    id: output
                    x: 16; y: 35; width: parent.width - 32; font.pixelSize: 18
                    wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                    text: converter.convert(converter.amount, converter.bases[converter.base], converter.bases[result.index])
                }
            }
        }
    }
}
