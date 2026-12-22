"""Probe the real QML spring at fixed times without relying on display refresh."""
from pathlib import Path
import unittest

from PyQt6.QtCore import QCoreApplication, QUrl
from PyQt6.QtQml import QQmlComponent, QQmlEngine


class LaunchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])
        cls.engine = QQmlEngine()

    def setUp(self):
        path = Path(__file__).resolve().parents[1] / "BeyondUI" / "LaunchSpring.qml"
        self.component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(path)))
        self.assertTrue(self.component.isReady(), self.component.errorString())
        self.motion = self.component.create()
        self.engine.globalObject().setProperty("m", self.engine.newQObject(self.motion))

    def run_js(self, code):
        result = self.engine.evaluate(code)
        self.assertFalse(result.isError(), result.toString())
        return result.toVariant()

    def test_retarget(self):
        self.run_js("m.settle(1); m.ticker.stop(); m.elapsed=0.09")
        before = self.run_js("[m.travel,m.speed]")
        self.assertGreater(before[1], 0)
        self.run_js("m.settle(0); m.ticker.stop(); m.elapsed=0")
        after = self.run_js("[m.travel,m.speed]")
        for start, end in zip(before, after):
            self.assertAlmostEqual(start, end)
        self.assertLess(abs(self.run_js("m.elapsed=0.44; m.travel")), .002)

    def test_drag_release(self):
        self.run_js("m.travel=1; m.grab(); m.follow(.45,2.0)")
        self.assertAlmostEqual(self.run_js("m.travel"), .73)
        self.assertAlmostEqual(self.run_js("m.speed"), -1.2)
        self.run_js("m.settle(0); m.ticker.stop()")
        fast = self.run_js("m.ticker.duration")
        self.run_js("m.travel=1; m.grab(); m.follow(.45,0); m.settle(0); m.ticker.stop()")
        self.assertLess(fast, self.run_js("m.ticker.duration"))
        self.run_js("m.settle(1); m.ticker.stop()")
        self.assertAlmostEqual(self.run_js("m.elapsed=.48; m.travel"), 1, delta=.002)
        self.assertLess(self.run_js("m.lift"), .001)

    def test_opening_overshoot_is_bounded(self):
        self.run_js("m.settle(1); m.ticker.stop()")
        peak = self.run_js("m.elapsed=Math.PI/m.frequency; m.travel")
        self.assertGreater(peak, 1)
        self.assertLess(peak, 1.02)
