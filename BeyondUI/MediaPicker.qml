import QtQuick

GlassSheet {
    id: picker
    property string kind: "image"
    property var items: []
    property bool loading: false
    signal chosen(var item)
    title: kind === "image" ? Theme.tr("Elegir foto") : kind === "audio" ? Theme.tr("Elegir grabación") : Theme.tr("Elegir vídeo")
    full: true
    function pick(type) {
        if (type !== "audio" && !library.allowed("photos")) { Theme.shell.notify("Activá Fotos y vídeos en Ajustes → Permisos."); return }
        items = []
        kind = type
        loading = true
        library.scanMedia(kind)
        show()
    }
    Connections {
        target: library
        function onMediaReady(type, entries) {
            if (type === picker.kind && picker.opened) {
                picker.items = entries
                picker.loading = false
            }
        }
    }
    ElasticList {
        id: list
        spacing: 0
        anchors.fill: parent; anchors.margins: 14
        model: picker.items
        delegate: GroupedRow {
            required property var modelData
            width: list.width
            title: modelData.name; subtitle: modelData.date + "  ·  " + Theme.fileSize(modelData.size)
            preview: picker.kind === "image" ? modelData.url : ""
            symbol: picker.kind === "audio" ? "waveform" : "film-strip"
            onClicked: { picker.dismiss(); picker.chosen(modelData) }
        }
        Paragraph {
            width: parent.width - 18; anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter
            visible: !picker.items.length
            text: picker.loading ? Theme.tr("Cargando…") : Theme.tr("La carpeta está vacía")
        }
    }
}
