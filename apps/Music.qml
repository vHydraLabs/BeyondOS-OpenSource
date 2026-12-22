import QtQuick
import "../BeyondUI"

AppPage {
    id: music
    title: Theme.tr("Música")
    action: "list"
    accent: player.index % 2 === 0 ? "#ffb69d" : "#90e2ff"
    property var player: Theme.shell.player
    offset: scroll.contentY
    onForegroundChanged: if (foreground) library.scanMedia("audio")
    Component.onCompleted: library.scanMedia("audio")
    onTriggered: { library.scanMedia("audio"); queue.show() }
    onOpened: payload => {
        if (payload.items) player.playAt(payload.items, payload.index)
    }

    ElasticView {
        id: scroll
        anchors.fill: parent
        contentHeight: deck.implicitHeight + 28
        Column {
            id: deck
            x: 22; width: parent.width - 44; spacing: 12
            AlbumCover {
                id: cover
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(270, deck.width * 0.75, Math.max(160, music.height * 0.33))
                playing: music.player.playing && music.foreground && !queue.opened
                track: music.player.index
                interactive: true
                onClicked: music.player.toggle()
            }
            Column {
                width: parent.width; spacing: 3
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: music.player.title; font.pixelSize: 27; font.weight: Font.DemiBold
                }
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: music.player.artist; font.pixelSize: 15; color: Theme.secondary
                }
            }
            Item {
                id: seek
                width: parent.width; height: 48
                property real position: drag.pressed ? Math.max(0, Math.min(1, drag.mouseX / width)) : music.player.progress
                Rectangle {
                    x: 6; y: 13; width: parent.width - 12; height: drag.pressed ? 10 : 6
                    radius: 5; color: "#54ffffff"
                    Behavior on height { NumberAnimation { duration: 120 } }
                    Rectangle { height: parent.height; width: parent.width * seek.position; radius: 5; color: music.accent }
                    Rectangle {
                        x: parent.width * seek.position - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: drag.pressed ? 21 : 13; height: width; radius: width / 2
                        Behavior on width { SpringAnimation { spring: 4; damping: 0.34 } }
                        Rectangle {
                            anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: music.accent
                            opacity: 0.25
                            SequentialAnimation on scale {
                                running: cover.playing && Theme.profile !== "economy"
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.7; to: 1.1; duration: 680; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0.7; duration: 680; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }
                MouseArea {
                    id: drag; anchors.fill: parent
                    enabled: music.player.hasSession; preventStealing: true
                    onReleased: mouse => music.player.seek(mouse.x / width)
                }
                Label { y: 28; font.pixelSize: 12; color: Theme.secondary; text: Theme.duration(seek.position * music.player.duration) }
                Label {
                    y: 28; anchors.right: parent.right; font.pixelSize: 12; color: Theme.secondary
                    text: Theme.duration(music.player.duration)
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
                GlassButton {
                    anchors.verticalCenter: parent.verticalCenter; width: 54; height: 54
                    symbol: "skip-back"; onClicked: music.player.skip(-1)
                }
                GlassButton {
                    width: 74; height: 74; iconSize: 32; selected: true; accent: music.accent
                    symbol: music.player.playing ? "pause" : "play"
                    onClicked: music.player.toggle()
                }
                GlassButton {
                    anchors.verticalCenter: parent.verticalCenter; width: 54; height: 54
                    symbol: "skip-forward"; onClicked: music.player.skip(1)
                }
            }
            Row {
                width: parent.width; spacing: 10
                GlassButton {
                    width: parent.width - 56; label: Theme.tr("Biblioteca"); symbol: "music-notes"
                    onClicked: { library.scanMedia("audio"); queue.show() }
                }
                GlassButton {
                    symbol: "repeat"; selected: music.player.repeatOne
                    onClicked: music.player.repeatOne = !music.player.repeatOne
                }
            }
        }
    }

    sheets: GlassSheet {
        id: queue
        page: music; full: true; title: Theme.tr("Biblioteca"); action: "arrow-clockwise"
        onTriggered: library.scanMedia("audio")
        ElasticList {
            id: songs
            spacing: 0
            anchors.fill: parent; anchors.margins: 16
            model: music.player.tracks
            delegate: GroupedRow {
                required property var modelData
                width: songs.width; symbol: "music-note"; ink: music.accent
                property bool current: music.player.hasSession && music.player.track.url === modelData.url
                title: modelData.title
                subtitle: modelData.bundled ? "BeyondOS" : modelData.name
                trailing: current && music.player.playing ? "pause" : "play"
                tint: current ? "#383444" : Theme.surface
                onClicked: {
                    if (current) music.player.toggle()
                    else music.player.playAt(music.player.tracks, index)
                    queue.dismiss()
                }
            }
        }
    }
}
