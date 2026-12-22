import QtQuick

Item {
    id: header
    property Flickable view: null
    GlassBand { id: band; view: header.view; bar: header; upper: true }
    // In light theme the captured strip is black wherever the page is transparent (the grey-to-black smear), and the
    // shader ignores alpha, so there is no lens: content simply clips under the header.
    // Pages whose backdrop lives behind the scroll view (not in its content) turn this off: the captured strip would be empty/black.
    property bool lensEnabled: true
    readonly property Item lens: lensEnabled && band.available && !Theme.light ? band : null
    // Pages with their own live backdrop (Clima) refract that instead of the scroll content
    property Item skySource: null
    property Item skyScene: null
    readonly property Item glassLens: skySource ? skySource : lens
    function areaOf(item) {
        if (!skySource || !skyScene || skyScene.width <= 0) return item.parentArea
        const p = item.mapToItem(skyScene, 0, 0)
        return Qt.vector4d(p.x / skyScene.width, p.y / skyScene.height, item.width / skyScene.width, item.height / skyScene.height)
    }
    property string title
    property string action
    property string backSymbol: "caret-left"
    property bool large: false
    // Liquid Glass behind the title is only kept for the weather app.
    property bool glassTitle: false
    property real offset: 0
    readonly property real collapse: large ? Math.max(0, Math.min(1, offset / 68)) : 1
    readonly property real slide: collapse * collapse * (3 - 2 * collapse)
    signal back()
    signal triggered()
    implicitHeight: 100 - 38 * slide

    // Continue the scroll surface under the controls using the same narrow texture.
    GlassCard {
        id: bar
        anchors.fill: parent
        // Pages with their own backdrop blur that backdrop, not the scroll content
        visible: header.skySource ? false : !!header.lens   // sky pages use the page's progressive veil
        source: header.glassLens; sampleArea: header.skySource ? header.areaOf(bar) : Qt.vector4d(0,0,1,1)
        radius: 0; shadow: false; refraction: 0; highlight: 0
        tint: header.skySource ? "#33000000" : "#b0000000"; tintEnd: header.skySource ? "#33000000" : "#03000000"
    }
    GlassCard {
        id: pill
        visible: !!header.title && header.glassTitle
        anchors.verticalCenter: parent.verticalCenter
        x: heading.x - 15
        width: Math.min(heading.width, Math.ceil(heading.paintedWidth)) + 30
        height: Math.min(header.height - 6, Math.max(44, heading.paintedHeight + 14))
        radius: height / 2
        source: header.glassLens; sampleArea: header.areaOf(pill); shadow: false
        tint: header.skySource ? "#38000000" : header.lens ? "#6a000000" : "#17ffffff"
        tintEnd: header.skySource ? "#48000000" : header.lens ? "#81000000" : "#04ffffff"; highlight: 0.86
    }
    GlassButton {
        id: backButton
        x: 10; anchors.verticalCenter: parent.verticalCenter
        width: 44; height: 44
        symbol: header.backSymbol; iconSize: 25
        source: header.glassLens; sampleArea: header.areaOf(backButton)
        tint: header.skySource ? "#30000000" : header.lens ? "#48000000" : "#13ffffff"; highlight: 0.78
        opacity: Math.max(0, (header.slide - 0.55) / 0.45)
        visible: opacity > 0.03
        enabled: opacity > 0.45
        Accessible.name: Theme.tr("Volver")
        onClicked: header.back()
    }
    Label {
        id: heading
        x: 28 + 50 * Math.min(1, header.slide * 1.6)
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height - 8
        width: Math.max(0, parent.width - x - (header.action ? 87 : 27))
        text: Theme.tr(header.title)
        font.pixelSize: 37 - 17 * header.slide
        font.weight: Font.DemiBold
        fontSizeMode: Text.Fit; minimumPixelSize: 13
        wrapMode: Text.WordWrap; maximumLineCount: 2
        font.letterSpacing: -1.28 + header.slide * 0.91
        color: Theme.primary
    }
    GlassButton {
        id: actionButton
        visible: !!header.action
        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        width: 44; height: 44
        symbol: header.action
        source: header.glassLens; sampleArea: header.areaOf(actionButton)
        tint: header.skySource ? "#30000000" : header.lens ? "#48000000" : "#13ffffff"; highlight: 0.78
        onClicked: header.triggered()
    }
}
