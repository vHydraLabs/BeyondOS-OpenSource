import QtQuick
import "../BeyondUI"

AppPage {
    id: notes
    title: Theme.tr("Notas"); action: "plus"; accent: Theme.options.autoAccent ? Theme.accent : "#ffdc80"
    offset: list.offset
    // En PC: la lista a la izquierda y la nota abierta a la derecha.
    readonly property bool wide: Theme.shell.desktopMode && width >= 640
    readonly property real side: wide ? 320 : width
    property var all: Theme.load("notes", [])
    property var photos: []
    property string editing: ""
    property bool preparing: false
    property bool dirty: false
    property bool pinned: false
    property string photo: ""
    property bool drawing: false

    function edit(item, from) {
        save()
        preparing = true
        editing = item.id || String(Date.now())
        heading.text = item.title || ""
        text.text = item.body || ""
        photo = item.photo || ""
        ink.strokes = item.strokes || []
        drawing = false
        pinned = !!item.pinned
        dirty = !item.id && !!(item.body || item.photo || item.title)
        preparing = false
        editor.show(from)
        if (!item.id && !photo) Qt.callLater(function() { heading.input.forceActiveFocus() })
    }
    function change() {
        if (!editing || preparing) return
        dirty = true
        autosave.restart()
    }
    function save() {
        if (!dirty || !editing || preparing) return
        autosave.stop()
        const next = all.filter(n => n.id !== editing)
        if (heading.text.trim() || text.text.trim() || photo) {
            next.unshift({id:editing, title:heading.text, body:text.text, photo:photo,
                          strokes:ink.strokes, pinned:pinned, modified:Date.now()})
        }
        next.sort((a,b) => Number(b.pinned) - Number(a.pinned) || b.modified - a.modified)
        if (Theme.save("notes", next)) {
            all = next
            dirty = false
        }
    }
    // Primero se cierra el editor y la tarjeta se arruga; recién después se borra el dato.
    function erase() {
        if (Motion.off) { remove(); return }
        list.crumpled = editing
        dirty = false
        confirm.dismiss()
        editor.dismiss()
        crumple.restart()
    }
    Timer { id: crumple; interval: Motion.ms(640); onTriggered: notes.remove() }
    function remove() {
        if (crumple.running) return
        const target = list.crumpled || editing
        list.crumpled = ""
        const next = all.filter(item => item.id !== target)
        if (Theme.save("notes", next)) {
            all = next
            dirty = false
            editing = ""
            confirm.dismiss()
            editor.dismiss()
        }
    }
    onTriggered: edit({})
    onOpened: item => edit(item)
    onForegroundChanged: if (!foreground && editing) save()
    Connections { target: Qt.application; function onAboutToQuit() { notes.save() } }
    Timer { id: autosave; interval: 380; onTriggered: notes.save() }
    Connections {
        target: library
        function onMediaReady(kind, items) { if (kind === "image") notes.photos = items }
    }

    GlassField {
        id: query
        x: 16; width: notes.side - 32; height: 48; hint: Theme.tr("Buscar en notas"); symbol: "magnifying-glass"
        onAccepted: notes.forceActiveFocus()
    }
    ElasticList {
        id: list
        anchors { fill: parent; topMargin: 64; leftMargin: 16; rightMargin: notes.width - notes.side + 16; bottomMargin: 74 }
        model: notes.all.filter(n => (n.title + " " + n.body).toLowerCase().includes(query.text.toLowerCase()))
        // Al borrar, la hoja se arruga: gira, se encoge y cae.
        property string crumpled: ""
        delegate: GlassCard {
            id: card
            required property var modelData
            required property int index
            Appear { id: enter; index: card.index; step: 55; distance: 110; duration: 560 }
            readonly property bool doomed: list.crumpled === modelData.id
            property real crush: doomed ? 1 : 0
            Behavior on crush { NumberAnimation { duration: Motion.ms(520); easing.type: Easing.InBack; easing.overshoot: 2 } }
            opacity: enter.opacity * (1 - crush)
            rotation: crush * 24; scale: 1 - crush * 0.75
            transform: Translate { y: enter.offset + card.crush * 140 }
            width: list.width; height: 120; interactive: true
                tint: modelData.pinned ? "#f9483d2e" : Theme.surface
            onClicked: notes.edit(modelData, card)
            Column {
                x: 18; y: 14; width: parent.width - (card.modelData.photo ? 112 : 40); spacing: 6
                Label {
                    width: parent.width; font.pixelSize: 18; font.weight: Font.DemiBold
                    text: card.modelData.title || (card.modelData.photo ? Theme.tr("Nota con foto") : Theme.tr("Sin título"))
                }
                Label {
                    width: parent.width; height: 37; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 2
                    text: card.modelData.body; color: Theme.secondary; verticalAlignment: Text.AlignTop
                }
                Label {
                    font.pixelSize: 12; color: notes.accent
                    text: (card.modelData.pinned ? Theme.tr("Fijada · ") : "") + Qt.formatDateTime(new Date(card.modelData.modified), "dd/MM · HH:mm")
                }
            }
            Image {
                visible: !!card.modelData.photo; width: 70; height: 84; clip: true; autoTransform: true
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                source: card.modelData.photo; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize: Qt.size(160,180)
            }
        }
        Column {
            visible: !list.count; anchors.centerIn: parent; spacing: 14
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: 60; symbol: "note-pencil"; ink: notes.accent }
            Label { text: query.text ? Theme.tr("Sin coincidencias") : Theme.tr("Aún no hay notas"); color: Theme.secondary }
        }
    }
    Row {
        anchors { bottom: parent.bottom; bottomMargin: 16 }
        x: (notes.side - width) / 2
        spacing: 12
        GlassButton { symbol: "music-note"; label: Theme.tr("Reunión"); onClicked: Theme.shell.openApp("mind", null, {tab:1}) }
        GlassButton { symbol: "plus"; label: Theme.tr("Nueva nota"); selected: true; accent: notes.accent; onClicked: notes.edit({}) }
    }

    Label {
        visible: notes.wide
        x: notes.side; width: parent.width - notes.side; anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter; color: Theme.secondary
        text: Theme.tr("Elegí una nota o creá una nueva")
    }

    sheets: [
        GlassSheet {
            id: editor
            pane: notes.wide; anchors.leftMargin: notes.wide ? notes.side : 0
            page: notes; full: true; title: Theme.tr("Nota"); action: "check"
            onTriggered: dismiss()
            onClosing: { notes.save(); if (!notes.dirty) notes.editing = "" }
            GlassField {
                id: heading
                x: 16; y: 6; width: parent.width - 32; hint: Theme.tr("Título")
                input.font.pixelSize: 21
                input.EnterKey.type: Qt.EnterKeyNext
                onTextChanged: notes.change()
                onAccepted: text.forceActiveFocus()
            }
            ElasticView {
                id: pageBody
                anchors { fill: parent; leftMargin: 20; rightMargin: 20; topMargin: 72; bottomMargin: 70 }
                contentHeight: text.y + text.height + 24
                InkPad {
                    id: ink
                    width: parent.width; height: visible ? width * 0.62 : 0
                    visible: !!notes.photo; photo: notes.photo; drawing: notes.drawing
                    onEdited: notes.change()
                }
                Label {
                    x: 0; y: text.y; visible: !text.text; font.pixelSize: 17
                    text: Theme.tr("Escribe aquí…"); color: "#92deebff"
                }
                TextEdit {
                    id: text
                    property bool beyondInput: true
                    property bool multiline: true
                    y: ink.visible ? ink.height + 12 : 0
                    width: parent.width; height: Math.max(130, contentHeight, pageBody.height - y - 12)
                    font.family: Theme.font; font.pixelSize: 17; color: Theme.text
                    selectionColor: "#377fa4"; selectByMouse: true; wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    onTextChanged: notes.change()
                    onCursorRectangleChanged: {
                        if (!activeFocus) return
                        const top = y + cursorRectangle.y
                        if (top < pageBody.contentY) pageBody.contentY = top
                        if (top + 32 > pageBody.contentY + pageBody.height)
                            pageBody.contentY = top + 32 - pageBody.height
                    }
                }
            }
            Row {
                visible: !notes.drawing
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                spacing: 8
                GlassButton {
                    symbol: "push-pin"; selected: notes.pinned; accent: notes.accent
                    onClicked: { notes.pinned = !notes.pinned; notes.change() }
                }
                GlassButton { symbol: "image"; onClicked: { library.scanMedia("image"); choosePhoto.show() } }
                GlassButton {
                    symbol: "pencil-simple"; visible: !!notes.photo
                    onClicked: { editor.forceActiveFocus(); notes.drawing = true; pageBody.contentY = 0 }
                }
                GlassButton {
                    symbol: "pencil-simple-line"; label: Theme.tr("Redactar"); fontSize: 12
                    onClicked: { notes.save(); Theme.shell.openApp("mind", null, {tab:1, text:text.text}) }
                }
                GlassButton { symbol: "trash-simple"; ink: Theme.danger; onClicked: confirm.show() }
            }
            Row {
                visible: notes.drawing
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                spacing: 6
                InkTools { pad: ink }
                GlassButton { symbol: "check"; selected: true; width: 40; height: width; onClicked: notes.drawing = false }
            }
        },
        GlassSheet {
            id: choosePhoto
            page: notes; title: Theme.tr("Insertar imagen"); sheetHeight: 498
            ElasticList {
                id: gallery
                anchors.fill: parent; anchors.margins: 14; model: notes.photos
                delegate: ListRow {
                    required property var modelData
                    width: gallery.width; title: modelData.name; preview: modelData.url
                    onClicked: {
                        notes.photo = modelData.url
                        ink.strokes = []
                        notes.change()
                        choosePhoto.dismiss()
                        pageBody.contentY = 0
                    }
                }
            }
        },
        GlassSheet {
            id: confirm
            page: notes; title: Theme.tr("¿Eliminar esta nota?"); sheetHeight: 186
            GlassButton {
                y: 20; anchors.horizontalCenter: parent.horizontalCenter
                label: Theme.tr("Eliminar nota"); symbol: "trash-simple"; ink: Theme.danger
                onClicked: notes.erase()
            }
        }
    ]
}
