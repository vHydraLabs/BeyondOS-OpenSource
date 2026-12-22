import QtQuick
import "BeyondUI"
import "apps/Catalog.js" as Catalog

FocusScope {
    id: search
    required property var shell
    required property Item desktop
    required property Item desktopScene
    required property real inset
    property bool drawer: false
    readonly property string query: Theme.fold(field.text)
    readonly property var results: Catalog.apps.concat(Catalog.installedStore(Theme.options.storeApps), desktop.installed)
        .filter(item => Theme.fold(item.name + " " + (item.key || "")).includes(query))
        .sort((a,b) => a.name.localeCompare(b.name))
    readonly property bool compact: height - inset < 295
    property real reveal: 1
    Component.onCompleted: {
        Qt.callLater(function() { if (visible && !search.drawer && search.height > 480) field.input.forceActiveFocus() })
    }
    opacity: Math.min(1, reveal * 1.5)
    function open(item) {
        const rect = item.key && desktop.iconRect(item.key)
        const point = rect ? Qt.point(rect.x + rect.width / 2, rect.y + rect.height / 2) :
                             Qt.point(width / 2, height * 0.6)
        if (item.key) shell.openApp(item.key, point, null, rect ? rect.width : 0)
        else {
            shell.dismissPanel()
            shell.launchExternal(item, point)
        }
    }
    Keys.onEscapePressed: shell.dismissPanel()
    GlassTexture { id: blur; scene: search.desktopScene; reduction: 2.5 }
    GlassCard {
        anchors.fill: parent
        source: blur; radius: 0; highlight: 0; shadow: false; tint: "#93000000"
        MouseArea { anchors.fill: parent; onClicked: search.shell.dismissPanel() }
    }
    Item {
        y: (search.compact ? 7 : 45) - 60 * (1 - search.reveal)
        width: parent.width; height: Math.max(112, parent.height - y - search.inset - 34)
        GlassField {
            id: field
            x: 17; width: parent.width - 92
            symbol: "magnifying-glass"; hint: Theme.tr("Buscar apps")
            source: blur; tint: "#66000000"; highlight: 0.88
            onAccepted: if (search.query && search.results.length) search.open(search.results[0])
            onTextChanged: resultsGrid.positionViewAtBeginning()
        }
        GlassButton {
            anchors.right: parent.right; anchors.rightMargin: 17
            symbol: "x"; width: 49; height: 49; tint: "#55000000"; highlight: 0.61
            onClicked: search.shell.dismissPanel(); Accessible.name: Theme.tr("Cerrar búsqueda")
        }
        Label {
            visible: !search.compact; x: 22; y: 65; width: parent.width - 44
            text: !search.query ? Theme.tr("Todas las apps") : search.results.length ? Theme.tr("Resultados") : Theme.tr("Sin coincidencias")
            font.weight: Font.DemiBold; font.pixelSize: 16
        }
        Column {
            id: letters
            visible: !search.query && search.results.length > 12
            anchors.right: parent.right; anchors.rightMargin: 1
            y: resultsGrid.y; height: resultsGrid.height; width: 16
            Repeater {
                model: 26
                Label {
                    required property int index
                    width: 16; height: letters.height / 26
                    text: String.fromCharCode(65 + index); font.pixelSize: 9; color: Theme.secondary
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
        MouseArea {
            x: letters.x - 6; y: letters.y; width: letters.width + 10; height: letters.height
            visible: letters.visible
            function jump(mouse) {
                const letter = String.fromCharCode(65 + Math.max(0, Math.min(25, Math.floor(mouse.y / (height / 26)))))
                const at = search.results.findIndex(a => a.name.toUpperCase().charAt(0) >= letter)
                if (at >= 0) resultsGrid.positionViewAtIndex(at, GridView.Beginning)
            }
            onPressed: mouse => jump(mouse)
            onPositionChanged: mouse => jump(mouse)
        }
        GridView {
            id: resultsGrid
            x: 10; y: search.compact ? 55 : 103; width: parent.width - 20
            readonly property real available: Math.max(0, parent.height - y)
            readonly property int rows: Math.max(1, Math.floor(available / 86))
            height: Math.min(available, rows * 102)
            model: search.results
            cellWidth: width / Math.max(3, Math.floor(width / 88)); cellHeight: Math.max(82, Math.floor(height / rows))
            snapMode: GridView.SnapToRow
            clip: true; boundsBehavior: Flickable.DragAndOvershootBounds
            delegate: Item {
                id: result
                required property var modelData
                required property int index
                Appear { id: enter; index: result.index; step: 24; distance: 120; duration: 560 }
                width: resultsGrid.cellWidth; height: resultsGrid.cellHeight
                opacity: enter.opacity
                scale: (hit.pressed ? 0.86 : 1) * enter.scale
                transform: Translate { y: enter.offset }
                Behavior on scale { SpringAnimation { spring: 6; damping: 0.3; epsilon: 0.001 } }
                Loader {
                    width: 59; height: width; y: 2; anchors.horizontalCenter: parent.horizontalCenter
                    sourceComponent: result.modelData.key ? internal : external
                    Component {
                        id: internal
                        SquircleIcon { app: result.modelData; now: search.desktop.now }
                    }
                    Component {
                        id: external
                        Image { source: "image://icon/" + result.modelData.icon }
                    }
                }
                Label {
                    width: parent.width - 5; anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter; y: 66
                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10; font.pixelSize: 12
                    text: Theme.tr(result.modelData.name)
                }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; id: hit; onTapped: search.open(result.modelData) }
            }
        }
    }
}
