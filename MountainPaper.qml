import QtQuick
import "BeyondUI"

Item {
    id: paper
    required property var shell
    property real zoom: 1
    signal textureInvalidated()
    scale: zoom
    onDayChanged: settled.restart()
    onWeatherChanged: settled.restart()
    // Wallpaper filter (lock screen "Dynamic" bar): [name, top tint, bottom tint]; index 0 leaves the picture untouched.
    property int filter: 0
    property real blurAmount: 0.6
    readonly property var filters: [
        ["Dinámico", "#00000000", "#00000000"], ["Cálido", "#44ff9a3c", "#44ff5a2e"], ["Frío", "#3c4aa8ff", "#3c2e4bff"],
        ["Duotono", "#78ff3d8b", "#7822b8ff"], ["Mono", "#a0808080", "#a0606060"], ["Noche", "#a0050a22", "#c0020410"], ["Luz", "#46ffffff", "#2cffe9c8"],
        ["Desenfoque", "#00000000", "#00000000"]
    ]
    readonly property bool blurOn: filters[Math.min(filter, filters.length - 1)][0] === "Desenfoque"
    onFilterChanged: { textureInvalidated(); blurSettle.restart() }
    onBlurAmountChanged: if (blurOn) blurSettle.restart()
    Timer { id: blurSettle; interval: 420; onTriggered: paper.textureInvalidated() }
    readonly property bool outdoor: Theme.options.outdoor
    readonly property bool adaptive: Theme.options.adaptive
    onOutdoorChanged: textureInvalidated()
    onAdaptiveChanged: textureInvalidated()
    Timer { id: settled; interval: 2080; onTriggered: paper.textureInvalidated() }
    readonly property real hour: shell.clock.now.getHours() + shell.clock.now.getMinutes() / 60
    readonly property real day: Math.max(0, Math.min(1, (hour - 5.3) / 2.1, (19.9 - hour) / 2.1))
    readonly property string weather: Theme.weatherIcon(shell.wx.code)
    readonly property bool wet: weather === "cloud-rain" || weather === "cloud-lightning"
    readonly property real twilight: 1 - Math.abs(day * 2 - 1)
    clip: true

    Image {
        id: wallImage
        anchors.fill: parent
        source: Theme.options.wallpaper || "wallpaper.jpg"
        fillMode: Image.PreserveAspectCrop
        autoTransform: true
        sourceSize.height: 1800
        asynchronous: true
        onStatusChanged: if (status === Image.Ready) paper.textureInvalidated()
    }
    // "Desenfoque" filter: two blurred copies cross-faded by strength (paper.blurAmount 0..1): soft first, then heavy
    BlurLayer {
        anchors.fill: parent; source: Theme.options.wallpaper || "wallpaper.jpg"
        decode: Qt.size(220, 476); reduction: 3
        level: paper.blurOn ? Math.min(1, paper.blurAmount * 2) : 0
        Behavior on level { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
    BlurLayer {
        anchors.fill: parent; source: Theme.options.wallpaper || "wallpaper.jpg"
        decode: Qt.size(72, 156); reduction: 6
        level: paper.blurOn ? Math.max(0, (paper.blurAmount - 0.5) * 2) : 0
        Behavior on level { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent
        visible: Theme.options.adaptive
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.rgba(0.025, 0.08, 0.22, (1 - paper.day) * 0.58 + (paper.wet ? 0.12 : 0))
                Behavior on color { ColorAnimation { duration: 2000 } }
            }
            GradientStop {
                position: 0.44
                color: paper.twilight > 0 ? Qt.rgba(1, 0.49, 0.18, paper.twilight * 0.33)
                    : paper.weather === "cloud-fog" ? "#618fb0b9" : paper.weather === "cloud-snow" ? "#6adde9f8"
                    : paper.wet ? "#22153549" : "#0028688a"
                Behavior on color { ColorAnimation { duration: 2000 } }
            }
            GradientStop { position: 1; color: Qt.rgba(0.04, 0.05, 0.2, (1 - paper.day) * 0.65) }
        }
    }
    Rectangle { anchors.fill: parent; visible: Theme.options.outdoor; color: "#57000814" }
    Rectangle {
        anchors.fill: parent; visible: paper.filter > 0
        gradient: Gradient {
            GradientStop { position: 0; color: paper.filters[Math.min(paper.filter, paper.filters.length - 1)][1] }
            GradientStop { position: 1; color: paper.filters[Math.min(paper.filter, paper.filters.length - 1)][2] }
        }
    }
    Rectangle {
        anchors.fill: parent; visible: !paper.adaptive
        gradient: Gradient {
            GradientStop { position: 0; color: "#53000000" }
            GradientStop { position: 0.32; color: "transparent" }
            GradientStop { position: 0.60; color: "transparent" }
            GradientStop { position: 1; color: "#34000000" }
        }
    }
}
