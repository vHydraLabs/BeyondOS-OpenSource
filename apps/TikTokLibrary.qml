import QtQuick
import "../BeyondUI"

GlassSheet {
    id: libraryView
    required property var feed
    property string mode: "profile"
    readonly property var regions: ["Paraguay", "México", "España", "Argentina"]
    readonly property bool search: mode === "search"
    readonly property string term: Theme.fold(query.text)
    readonly property var rows: {
        if (!opened) return []
        if (mode === "saved" || mode === "liked") return feed.collection.filter(r => r[mode])
            .map(r => feed.clips.find(c => c.key === r.key) || r)
        if (mode === "author") return feed.clips.filter(r => feed.clip && feed.clip.author === r.author)
        if (mode === "following") {
            const recent = feed.clips.filter(r => feed.follows.includes(r.author))
            return recent.concat(feed.pinnedClips.filter(r => !recent.some(c => c.key === r.key)))
        }
        return feed.clips.filter(r => Theme.fold([r.name,r.author,r.description,r.song].join(" ")).includes(term))
    }
    readonly property string videoId: {
        const match = query.text.trim().match(/^(?:https:\/\/(?:www\.)?tiktok\.com\/@[\w.]+\/video\/)?([0-9]{15,24})(?:[?#].*)?$/)
        return match ? match[1] : ""
    }
    function browse(section) {
        mode = section
        query.text = ""
        list.positionViewAtBeginning()
        show()
    }
    full: true
    title: ({region:"Para ti", saved:"Guardados", liked:"Me gusta", following:"Siguiendo",
             profile:"Mi perfil", search:"Buscar", author:feed.clip ? "@" + feed.clip.author : ""})[mode]
    Column {
        id: intro
        x: 16; width: parent.width - 32; spacing: 11
        visible: libraryView.mode !== "profile" && libraryView.mode !== "region"
        GlassField {
            id: query
            visible: libraryView.search; width: parent.width
            hint: Theme.tr("Buscar en el feed o pegar un enlace"); symbol: "magnifying-glass"
            onAccepted: {
                if (libraryView.videoId) libraryView.feed.openVideo(libraryView.videoId)
                else libraryView.forceActiveFocus()
            }
            onTextChanged: list.positionViewAtBeginning()
        }
        GlassButton {
            width: parent.width; visible: libraryView.search && !!libraryView.videoId
            label: Theme.tr("Abrir vídeo"); symbol: "play"
            onClicked: libraryView.feed.openVideo(libraryView.videoId)
        }
        Paragraph {
            font.pixelSize: 13
            text: libraryView.search ? Theme.tr("Buscá por autor, descripción o sonido entre los vídeos cargados.") :
                libraryView.mode === "following" ? Theme.tr("Vídeos de los autores que seguís en BeyondOS. Incluye el vídeo con el que empezaste a seguirlos.") :
                libraryView.mode === "author" ? Theme.tr("Vídeos de este autor en el feed actual.") : Theme.tr("Privado · Solo en este dispositivo")
        }
    }
    ElasticList {
        id: list; visible: intro.visible
        x: 16; width: parent.width - 32; y: intro.height + 14
        height: Math.max(0,parent.height - y)
        model: libraryView.rows
        delegate: Item {
            required property var modelData
            id: row
            readonly property bool removable: ["saved","liked","following"].includes(libraryView.mode)
            width: list.width; height: 85
            Rectangle {
                width: 62; height: 83; color: "#28282c"; radius: 6
                Glyph { anchors.centerIn: parent; symbol: "tiktok-logo" }
                Image { anchors.fill: parent; asynchronous: true; sourceSize.width: 150; source: modelData.cover || ""; fillMode: Image.PreserveAspectCrop; clip: true }
            }
            Column {
                x: 76; width: parent.width - 76 - (row.removable ? 50 : 0); spacing: 5; anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: "@" + modelData.author; font.weight: Font.Bold }
                Label { width: parent.width; text: modelData.description || modelData.name || ""; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 13; color: Theme.secondary }
            }
            MouseArea {
                anchors.fill: parent; anchors.rightMargin: row.removable ? 50 : 0
                onClicked: libraryView.feed.openVideo(modelData.key)
            }
            GlassButton {
                visible: row.removable; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                symbol: "x"; width: 40; height: 40; iconSize: 17
                Accessible.name: Theme.tr("Quitar de la lista")
                onClicked: {
                    if (libraryView.mode === "following") libraryView.feed.unfollow(modelData.author)
                    else libraryView.feed.unmark(modelData.key, libraryView.mode)
                }
            }
        }
        Label {
            visible: !list.count && !libraryView.videoId
            anchors.centerIn: parent; text: Theme.tr("Sin vídeos para mostrar"); color: Theme.secondary
        }
    }
    ElasticView {
        visible: !intro.visible; anchors.fill: parent; contentHeight: choices.implicitHeight + 30
        Column {
            id: choices; x: 15; width: parent.width-30; spacing: 16
            Column {
                width: parent.width; spacing: 9; visible: libraryView.mode === "profile"
                Rectangle {
                    width: 72; height: width; radius: 36; color: "#242527"; anchors.horizontalCenter: parent.horizontalCenter
                    Glyph { anchors.centerIn: parent; symbol: "user"; width: 40 }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.tr("Perfil local"); font.weight: Font.Bold; font.pixelSize: 18 }
                Row {
                    width: parent.width; topPadding: 10; bottomPadding: 9
                    Repeater {
                        model: ["Siguiendo","Guardados","Me gusta"]
                        Column {
                            required property int index
                            required property string modelData
                            width: parent.width/3; spacing: 3
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.weight: Font.Bold; font.pixelSize: 19
                                text: index === 0 ? libraryView.feed.follows.length :
                                    libraryView.feed.collection.filter(r => index === 1 ? r.saved : r.liked).length
                            }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 12; text: Theme.tr(modelData); color: Theme.secondary }
                            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: libraryView.browse(["following","saved","liked"][index]) }
                        }
                    }
                }
            }
            GroupCard {
                width: parent.width; visible: libraryView.mode === "profile"
                ActionRow { symbol: "magnifying-glass"; title: Theme.tr("Buscar o pegar un enlace"); onClicked: libraryView.browse("search") }
                ActionRow { symbol: "globe"; title: Theme.tr("Región"); value: libraryView.regions[libraryView.feed.region]; onClicked: libraryView.browse("region") }
            }
            GroupCard {
                width: parent.width; visible: libraryView.mode === "region"
                Repeater {
                    model: libraryView.regions
                    ActionRow {
                        required property string modelData
                        required property int index
                        symbol: libraryView.feed.region === index ? "check-circle" : "globe"
                        title: modelData; ink: libraryView.feed.region === index ? "#25f4ee" : "white"
                        onClicked: libraryView.feed.chooseRegion(index)
                    }
                }
            }
            Paragraph {
                text: Theme.tr("Para ti muestra vídeos públicos por región a través de TikWM. Los Me gusta, los guardados y los autores se guardan en BeyondOS. Los números del vídeo son los recuentos públicos.")
            }
        }
    }
}
