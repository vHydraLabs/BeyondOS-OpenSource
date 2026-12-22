import QtQuick
import QtMultimedia
import "../BeyondUI"

Rectangle {
    id: stage
    required property var feed
    required property bool commentsOpen
    signal dismissComments()
    readonly property alias output: picture
    readonly property var currentClip: feed.clip
    readonly property var player: feed.player
    readonly property bool shortScreen: height < 650
    readonly property bool minimal: height < 450
    readonly property bool wide: width > height * 1.24
    readonly property color pink: "#fe2c55"
    readonly property bool buffering: feed.loading || player.mediaStatus === MediaPlayer.LoadingMedia
    property bool expanded: false
    property bool fast: false
    property real displacement: 0
    color: "black"; clip: true

    function reset() {
        single.stop()
        fast = false
        expanded = false
        burst.stop()
        heart.opacity = 0
    }
    function arrive(delta) {
        settle.stop()
        displacement = delta * Math.min(movie.height, Math.max(0, movie.height - Math.abs(displacement)))
        settle.restart()
    }
    function move(delta) {
        const key = feed.activeId
        feed.step(delta)
        if (key === feed.activeId) settle.restart()
    }
    function love(x, y) {
        feed.bookmark("liked", true)
        heart.x = x - heart.width / 2
        heart.startY = y - heart.height / 2
        heart.y = heart.startY
        heart.rotation = x > width / 2 ? 12 : -12
        burst.restart()
    }
    function stamp(ms) {
        const s = Math.floor(ms / 1000)
        return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2)
    }
    onFastChanged: if (player) player.playbackRate = fast ? 2 : 1
    onCommentsOpenChanged: reset()
    Connections {
        target: stage.feed
        function onWatchingChanged() { if (!stage.feed.watching) stage.reset() }
    }
    NumberAnimation { id: settle; target: stage; property: "displacement"; to: 0; duration: 260; easing.type: Easing.OutCubic }
    Timer { id: single; interval: 220; onTriggered: if (stage.feed.watching) stage.feed.paused = !stage.feed.paused }
    Timer { id: throttle; interval: 420 }
    Timer {
        id: speed; interval: 440
        onTriggered: if (stage.feed.playing && drag.pressed && Math.abs(stage.displacement) < 6) stage.fast = true
    }

    component TapIcon: Item {
        id: tapIcon
        property string symbol
        property string label
        property string caption
        property color ink: "white"
        property int size: 28
        signal tapped()
        implicitWidth: 48; implicitHeight: 46
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: tapped()
        scale: handler.pressed ? 0.85 : 1
        Behavior on scale { SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.002 } }
        Column {
            anchors.centerIn: parent; spacing: 1
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: tapIcon.size; symbol: tapIcon.symbol; ink: tapIcon.ink }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!text; text: tapIcon.caption; font.pixelSize: stage.shortScreen ? 11 : 12
                font.weight: Font.Bold; style: Text.Raised; styleColor: "#64000000"
            }
        }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: handler; onTapped: tapIcon.tapped() }
    }

    Item {
        id: movie
        width: stage.commentsOpen && stage.wide ? Math.round(parent.width * 0.46) : parent.width
        height: stage.commentsOpen ? (stage.wide ? parent.height : Math.round(parent.height * 0.37)) : footer.y
        Behavior on width { NumberAnimation { duration: 255; easing.type: Easing.OutCubic } }
        clip: true
        Behavior on height { NumberAnimation { duration: 255; easing.type: Easing.OutCubic } }

        // Only one decoder ever plays. The neighbouring cover travels with the finger.
        Image {
            id: neighbour
            readonly property var row: stage.feed.clips[stage.displacement > 0 ? stage.feed.position - 1 :
                                                    stage.feed.nextIndex(stage.feed.position + 1)]
            visible: Math.abs(stage.displacement) > 0.5
            y: stage.displacement + (stage.displacement > 0 ? -height : height)
            width: movie.width; height: movie.height
            source: row && stage.feed.watching ? row.cover || "" : ""
            asynchronous: true; sourceSize.width: 540; fillMode: Image.PreserveAspectCrop
        }
        Item {
            id: media
            y: stage.displacement; width: parent.width; height: parent.height
            Image {
                anchors.fill: parent; asynchronous: true; sourceSize.width: 540
                source: stage.currentClip && stage.feed.watching ? stage.currentClip.cover || "" : ""
                fillMode: Image.PreserveAspectCrop
                visible: !picture.visible && !stage.feed.failed
            }
            VideoOutput {
                id: picture
                anchors.fill: parent
                visible: !!stage.feed.localUrl && !stage.feed.failed && !stage.buffering && sourceRect.width > 0
                fillMode: !stage.commentsOpen && !stage.wide && sourceRect.height > sourceRect.width * 1.28 ?
                          VideoOutput.PreserveAspectCrop : VideoOutput.PreserveAspectFit
            }
            Rectangle {
                anchors.fill: parent; visible: !stage.commentsOpen
                gradient: Gradient {
                    GradientStop { position: 0; color: "#93000000" }
                    GradientStop { position: 0.23; color: "transparent" }
                    GradientStop { position: 0.57; color: "transparent" }
                    GradientStop { position: 1; color: stage.expanded ? "#ef000000" : "#ad000000" }
                }
            }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            property real start
            property real startX
            property double then
            onPressed: mouse => {
                settle.stop()
                start = mouse.y
                startX = mouse.x
                then = Date.now()
                if (!stage.commentsOpen && stage.currentClip && !single.running) speed.restart()
            }
            onPositionChanged: mouse => {
                if (stage.commentsOpen || !stage.currentClip || stage.fast) return
                const dy = mouse.y - start
                if (Math.abs(dy) > 7) {
                    single.stop(); speed.stop()
                    stage.displacement = dy > 0 && !stage.feed.position ? dy * 0.22 : dy
                }
            }
            onCanceled: { speed.stop(); stage.fast = false; settle.restart() }
            onReleased: mouse => {
                speed.stop()
                if (stage.fast) { stage.fast = false; return }
                if (stage.commentsOpen) { stage.dismissComments(); return }
                const dy = mouse.y - start
                if (!stage.currentClip) return
                if (Math.abs(dy) > Math.min(80, height * 0.16) || (Math.abs(dy) > 25 && Date.now() - then < 260)) {
                    single.stop()
                    stage.move(dy < 0 ? 1 : -1)
                } else {
                    settle.restart()
                    if (Math.abs(dy) > 8 || Math.abs(mouse.x - startX) > 9) return
                    if (stage.expanded) stage.expanded = false
                    else if (single.running) { single.stop(); stage.love(mouse.x, mouse.y) }
                    else single.start()
                }
            }
            onWheel: wheel => {
                const amount = wheel.pixelDelta.y || wheel.angleDelta.y
                if (!stage.commentsOpen && !throttle.running && Math.abs(amount) >= 10) {
                    stage.move(amount < 0 ? 1 : -1)
                    throttle.start()
                }
            }
        }
        Glyph {
            id: heart; property real startY: 0; symbol: "solid-love"; width: 118; opacity: 0; ink: stage.pink
            SequentialAnimation {
                id: burst
                PropertyAction { target: heart; property: "opacity"; value: 1 }
                NumberAnimation { target: heart; property: "scale"; from: 0.3; to: 1; duration: 270; easing.type: Easing.OutBack }
                ParallelAnimation {
                    NumberAnimation { target: heart; property: "opacity"; to: 0; duration: 355; easing.type: Easing.InQuad }
                    NumberAnimation { target: heart; property: "y"; to: heart.startY - 86; duration: 355; easing.type: Easing.OutQuad }
                }
            }
        }
        Item {
            anchors.fill: parent; visible: !stage.commentsOpen
            opacity: stage.fast ? 0 : Math.max(0, 1 - Math.abs(stage.displacement) / Math.max(1, height * 0.5))
            TapIcon {
                x: 5; y: 4; symbol: stage.feed.muted ? "speaker-slash" : "speaker-high"
                label: stage.feed.muted ? Theme.tr("Activar sonido") : Theme.tr("Silenciar"); size: 24
                onTapped: stage.feed.muted = !stage.feed.muted
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: 3; spacing: 15
                Repeater {
                    model: ["Siguiendo", "Para ti"]
                    Item {
                        required property int index
                        required property string modelData
                        width: tab.implicitWidth + 4; height: 47
                        Label {
                            id: tab; anchors.centerIn: parent; text: Theme.tr(parent.modelData)
                            color: "white"; opacity: parent.index ? 1 : 0.72
                            font.pixelSize: stage.width < 350 ? 15 : 17; font.weight: Font.Bold
                            style: Text.Raised; styleColor: "#60000000"
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 39
                            width: 27; height: 3; radius: 2; color: "white"; visible: parent.index === 1
                        }
                        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: stage.feed.libraryPage(index ? "region" : "following") }
                    }
                }
            }
            TapIcon {
                anchors.right: parent.right; anchors.rightMargin: 5; y: 4
                symbol: "magnifying-glass"; size: 29; label: Theme.tr("Buscar")
                onTapped: stage.feed.libraryPage("search")
            }
            Column {
                id: actions
                visible: !!stage.currentClip && !scrub.pressed
                anchors { right: parent.right; rightMargin: 5; bottom: parent.bottom; bottomMargin: 17 }
                spacing: Math.min(stage.shortScreen ? 9 : 15, Math.max(1,(parent.height - 420) / 10))
                width: 54
                Item {
                    visible: !stage.minimal
                    width: parent.width; height: 59
                    TikTokAvatar {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 46; name: stage.currentClip ? stage.currentClip.author : ""
                        photo: stage.currentClip ? stage.currentClip.avatar || "" : ""
                        border.width: 1.5; border.color: "white"
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 35
                        width: 22; height: 22; radius: 11; color: stage.feed.following ? "white" : stage.pink
                        Glyph { anchors.centerIn: parent; width: 16; symbol: stage.feed.following ? "check" : "plus"; ink: stage.feed.following ? stage.pink : "white" }
                    }
                    Accessible.name: Theme.tr("Seguir en este dispositivo")
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: stage.feed.follow() }
                }
                Repeater {
                    model: 4
                    TapIcon {
                        required property int index
                        width: actions.width; height: stage.minimal ? Math.max(32,Math.min(49,(movie.height-77)/4)) : stage.shortScreen ? 51 : 57
                        symbol: ["solid-love","solid-talk","solid-save","solid-share"][index]
                        size: stage.minimal ? 23 : stage.shortScreen ? 30 : 34
                        label: ["Me gusta local","Comentarios",Theme.tr("Guardar"),"Compartir"][index]
                        caption: stage.currentClip && height >= 41 ? stage.feed.countText([stage.currentClip.hearts, stage.currentClip.comments, stage.currentClip.saves,stage.currentClip.shares][index] || 0) : ""
                        ink: index === 0 && stage.feed.mark.liked ? stage.pink : index === 2 && stage.feed.mark.saved ? "#ffcf32" : "white"
                        onTapped: {
                            if (index === 0) stage.feed.bookmark("liked")
                            if (index === 1) stage.feed.showComments()
                            if (index === 2) stage.feed.bookmark("saved")
                            if (index === 3) stage.feed.share()
                        }
                    }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !stage.minimal
                    width: 44; height: 44; radius: 22; color: "#181818"
                    border.color: "#4c4c4c"; border.width: 1
                    TikTokAvatar {
                        anchors.centerIn: parent; width: 30
                        name: stage.currentClip ? stage.currentClip.author : ""
                        photo: stage.currentClip ? stage.currentClip.avatar || "" : ""
                        RotationAnimator on rotation {
                            from: 0; to: 360; loops: Animation.Infinite; duration: 8500
                            running: stage.feed.playing && actions.visible
                        }
                    }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: stage.feed.muted = !stage.feed.muted }
                }
            }
            Column {
                id: details
                visible: !!stage.currentClip && !scrub.pressed
                anchors { left: parent.left; leftMargin: 14; bottom: parent.bottom; bottomMargin: 19 }
                width: stage.wide ? Math.max(130, (parent.width - picture.contentRect.width) / 2 - 22) : parent.width - 87; spacing: 6
                Label {
                    width: parent.width; font.pixelSize: 17; font.weight: Font.Bold
                    text: stage.currentClip ? "@" + stage.currentClip.author : ""
                    style: Text.Raised; styleColor: "#90000000"
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: stage.feed.libraryPage("author") }
                }
                Label {
                    width: parent.width; text: stage.currentClip ? stage.currentClip.description : ""; visible: !!text
                    wrapMode: Text.Wrap; font.pixelSize: 14; maximumLineCount: stage.expanded ? Math.max(3,Math.floor((movie.height-200)/20)) : 2
                    style: Text.Raised; styleColor: "#90000000"
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: stage.expanded = !stage.expanded }
                }
                Row {
                    width: parent.width; spacing: 6
                    Glyph { width: 17; symbol: "music-notes-simple"; anchors.verticalCenter: parent.verticalCenter }
                    Label {
                        width: parent.width - 23; font.pixelSize: 13; font.weight: Font.DemiBold
                        text: stage.currentClip ? (stage.currentClip.song || Theme.tr("Sonido original")) + " · " + (stage.currentClip.artist || stage.currentClip.author) : ""
                    }
                }
            }
            Rectangle { height: 2; color: "#45ffffff"; width: parent.width; y: parent.height-height }
            Rectangle {
                height: scrub.pressed ? 6 : 2; y: parent.height-height; color: "white"
                width: parent.width * (scrub.pressed ? scrub.fraction : stage.player.duration ? stage.player.position / stage.player.duration : 0)
                Rectangle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; visible: scrub.pressed }
            }
            MouseArea {
                id: scrub; anchors.bottom: parent.bottom; width: parent.width; height: 16
                enabled: stage.player.seekable && !!stage.feed.localUrl
                readonly property real fraction: Math.max(0, Math.min(1, mouseX / Math.max(1,width)))
                onReleased: stage.player.position = Math.min(stage.player.duration-1, stage.player.duration*fraction)
            }
            Label {
                visible: scrub.pressed; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 67
                text: stage.stamp(stage.player.duration*scrub.fraction) + "  /  " + stage.stamp(stage.player.duration)
                font.weight: Font.Bold; font.pixelSize: 20
            }
        }
        Glyph {
            visible: stage.feed.paused && !stage.buffering && !stage.feed.failed
            anchors.centerIn: parent; width: 62; opacity: 0.8; symbol: "solid-play"
        }
        Label {
            visible: stage.fast; y: 20; anchors.horizontalCenter: parent.horizontalCenter
            text: "2×  ▸▸"; font.pixelSize: 17; font.weight: Font.Bold
        }
        Column {
            visible: stage.buffering || stage.feed.waitingNext || !!stage.feed.feedInfo || stage.feed.failed || !!stage.feed.resolveToken
            anchors.centerIn: parent; width: parent.width - 110; spacing: 12
            Item {
                width: 46; height: 20; anchors.horizontalCenter: parent.horizontalCenter
                visible: !stage.feed.failed && (stage.buffering || !!stage.feed.feedToken || !!stage.feed.resolveToken)
                Repeater {
                    model: ["#25f4ee", "#fe2c55"]
                    Rectangle {
                        required property int index
                        required property string modelData
                        id: dot; width: 14; height: 14; radius: 7; color: modelData
                        SequentialAnimation on x {
                            running: stage.feed.watching && dot.visible; loops: Animation.Infinite
                            NumberAnimation { from: dot.index ? 32 : 0; to: dot.index ? 0 : 32; duration: 410; easing.type: Easing.InOutSine }
                            NumberAnimation { from: dot.index ? 0 : 32; to: dot.index ? 32 : 0; duration: 410; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
            Paragraph {
                horizontalAlignment: Text.AlignHCenter; visible: !!text; color: "white"
                text: stage.feed.failed ? Theme.tr("No se pudo reproducir el vídeo.") : stage.feed.feedInfo
            }
            GlassButton {
                visible: stage.feed.failed || (!stage.currentClip && !stage.feed.feedToken && !stage.feed.resolveToken)
                anchors.horizontalCenter: parent.horizontalCenter; label: Theme.tr("Reintentar"); symbol: "arrow-clockwise"
                onClicked: stage.feed.retry()
            }
        }
    }

    Row {
        id: footer; width: parent.width; height: stage.shortScreen ? 55 : 61
        visible: !stage.commentsOpen
        anchors.bottom: parent.bottom
        Repeater {
            model: ["Inicio", "Guardados", "", "Bandeja", "Perfil"]
            Item {
                required property int index
                required property string modelData
                width: footer.width / 5; height: footer.height
                Column {
                    anchors.centerIn: parent; spacing: 1; visible: parent.index !== 2
                    Glyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 25; ink: index === 0 ? "white" : "#c5c5c9"
                        symbol: ["solid-home","bookmark","","chat-teardrop-text","user"][index]
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Theme.tr(modelData); font.pixelSize: 10; font.weight: Font.DemiBold
                        color: index === 0 ? "white" : "#c5c5c9"
                    }
                }
                Item {
                    visible: parent.index === 2; anchors.centerIn: parent; width: 46; height: 30
                    Rectangle { width: 32; height: 30; radius: 9; color: "#25f4ee" }
                    Rectangle { x: 14; width: 32; height: 30; radius: 9; color: stage.pink }
                    Rectangle {
                        width: 37; anchors.centerIn: parent; height: 30; radius: 8
                        Glyph { anchors.centerIn: parent; symbol: "plus"; ink: "black"; width: 22 }
                    }
                }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds;
                    onTapped: {
                        if (index === 0) stage.feed.reload()
                        if (index === 1) stage.feed.libraryPage("saved")
                        if (index === 2) Theme.shell.openApp("camera")
                        if (index === 3) stage.feed.inbox()
                        if (index === 4) stage.feed.libraryPage("profile")
                    }
                }
            }
        }
    }
}
