"""Exercise the real Qt Quick shaders on a private X display in the Linux image."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import unittest


class GlassTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("Xvfb"), "requires the Linux render environment")
    def test_economy_glass(self):
        # Other test modules create QCoreApplication. Use a fresh GUI process.
        with subprocess.Popen(["Xvfb", "-displayfd", "1", "-screen", "0", "400x300x24",
                               "-nolisten", "tcp"], stdout=subprocess.PIPE) as display:
            try:
                number = int(display.stdout.readline())
                subprocess.run([sys.executable, __file__], check=True, timeout=25,
                               env=dict(os.environ, DISPLAY=f":{number}", QT_QPA_PLATFORM="xcb",
                                        QSG_RHI_BACKEND="opengl", QT_SCALE_FACTOR="1"))
            finally:
                display.terminate()


def render():
    from PyQt6.QtCore import QUrl
    from PyQt6.QtGui import QGuiApplication
    from PyQt6.QtQml import QQmlComponent
    from PyQt6.QtQuick import QQuickView
    from PyQt6.QtTest import QTest

    app = QGuiApplication([])
    view = QQuickView()
    engine = view.engine()
    engine.globalObject().setProperty("library", engine.evaluate(
        """({read: key => key === "graphics" ? JSON.stringify("economy") : ""})"""))
    url = QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "Probe.qml"))
    component = QQmlComponent(engine)
    component.setData(b"""
        import QtQuick
        import "BeyondUI"
        Item {
            width: 240; height: 160
            property bool covered: false
            property bool valid: Theme.profile === "economy" && strip.available && strip.textureSize.width >= width
            function refresh() { cache.refresh() }
            Rectangle {
                id: pattern; anchors.fill: parent; color: "black"
                Repeater {
                    model: 60
                    Rectangle { required property int index; x: index * 2; width: 1; height: 160; color: "white" }
                }
                Rectangle { x: 180; width: 60; height: 160; color: "white" }
                Rectangle { anchors.fill: parent; visible: covered; color: "black" }
            }
            GlassTexture { id: cache; scene: pattern }
            GlassCard {
                anchors.fill: parent; source: cache
                tint: "transparent"; radius: 0; refraction: 0; highlight: 0
            }
            Flickable { id: scroll; width: 240; height: 100; contentHeight: 500; contentY: 100 }
            Item { id: title; width: 240; height: 40 }
            GlassBand { id: strip; view: scroll; bar: title; upper: true }
        }
    """, url)
    assert component.isReady(), component.errorString()
    root = component.create()
    view.setContent(url, component, root)
    view.show()
    QTest.qWait(350)
    assert root.property("valid"), "economy profile lost its live header"
    image = view.grabWindow()
    # A one-pixel grating must average to grey instead of aliasing to black or white.
    for x in range(25, 95):
        pixel = image.pixelColor(x, 80)
        assert 120 <= pixel.red() <= 136, pixel.name()
        assert pixel.red() == pixel.green() == pixel.blue()
    ramp = [image.pixelColor(x, 80).red() for x in range(150, 211)]
    assert ramp[0] < 3 and ramp[-1] > 252
    assert all(0 <= b - a <= 24 for a, b in zip(ramp, ramp[1:])), ramp
    root.setProperty("covered", True)
    QTest.qWait(80)
    assert view.grabWindow().pixelColor(210, 80).red() > 252
    root.refresh()
    QTest.qWait(120)
    assert view.grabWindow().pixelColor(210, 80).red() < 3
    view.close()


if __name__ == "__main__":
    render()
