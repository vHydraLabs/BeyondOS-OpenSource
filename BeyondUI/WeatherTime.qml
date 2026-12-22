import QtQuick

Label {
    id: digits
    required property string icon
    property bool motion: true
    readonly property int weather: icon === "cloud-snow" ? 2 : icon === "cloud-fog" ? 3 :
                                  (icon === "cloud-rain" || icon === "cloud-lightning") ? 1 : 0
    required property Item backdrop
    required property vector4d area
    layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
    layer.smooth: true
    layer.effect: ShaderEffect {
        property var source
        property var paper: digits.backdrop
        property vector4d area: digits.area
        property size dims: Qt.size(width, height)
        property real kind: digits.motion && Theme.profile !== "economy" ? digits.weather : 0
        property real phase: 0
        NumberAnimation on phase {
            from: 0; to: 600; duration: 600000; loops: Animation.Infinite
            running: digits.visible && digits.layer.enabled && digits.weather > 0 && digits.motion && Theme.profile !== "economy"
        }
        fragmentShader: "../weather.frag.qsb"
    }
}
