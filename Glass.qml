import QtQuick
import "BeyondUI"

// Compatibility for pages which still import the original root-level component.
GlassCard {
    property bool live: false
    property point at: Qt.point(x, y)
    radius: 44
}
