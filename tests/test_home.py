"""Check the same launcher catalogue and vector resources used by Qt Quick."""
import unittest
from pathlib import Path

from PyQt6.QtCore import QCoreApplication, QSize
from PyQt6.QtGui import QImageReader
from PyQt6.QtQml import QJSEngine

ROOT = Path(__file__).resolve().parents[1]


class DesktopTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])
        cls.engine = QJSEngine()
        script = (ROOT / "apps" / "Catalog.js").read_text().split("\n", 1)[1]
        result = cls.engine.evaluate(script)
        if result.isError():
            raise RuntimeError(result.toString())

    def evaluate(self, js):
        result = self.engine.evaluate(js)
        self.assertFalse(result.isError(), result.toString())
        return result.toVariant()

    def test_saved_layout_preserves_apps_after_upgrade(self):
        keys = self.evaluate("ordered([]).map(app => app.key)")
        updated = self.evaluate("ordered(['files','unknown','camera','files']).map(app => app.key)")
        self.assertEqual(updated[:2], ["files", "camera"])
        self.assertCountEqual(updated, keys)
        self.assertEqual(len(keys), len(set(keys)))

    def test_grouping_does_not_duplicate_dock(self):
        all_apps = self.evaluate("ordered([]).map(a => a.key)")
        sequence = self.evaluate("""(function(){
            const order = ordered(['settings','music','camera'])
            const result = []
            for (const node of byColor(order.slice(0,-4)))
                for (const child of node.children || [node]) result.push(child.key)
            return result.concat(order.slice(-4).map(a => a.key))
        })()""")
        self.assertCountEqual(all_apps, sequence)

    def test_vector_icons_load_in_qt(self):
        for key in self.evaluate("ordered([]).map(a => a.key)"):
            if key in ("clock", "calendar", "tiktok"):
                continue
            with self.subTest(app=key):
                reader = QImageReader(str(ROOT / "assets" / "launcher" / (key + ".svg")))
                reader.setScaledSize(QSize(96, 96))
                image = reader.read()
                self.assertFalse(image.isNull(), reader.errorString())
                self.assertEqual(image.size(), QSize(96, 96))
                self.assertTrue(any(image.pixelColor(x, y).alpha()
                                    for x in range(20, 78, 6) for y in range(20, 78, 6)))
