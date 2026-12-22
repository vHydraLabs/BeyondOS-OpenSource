"""Offline checks with isolated folders, synthetic frames and no sensor access."""
import tempfile
import unittest
from pathlib import Path

from PyQt6.QtCore import QCoreApplication
from PyQt6.QtGui import QImage, QColor
from PyQt6.QtTest import QTest

from camera import CameraStream, framed
from library import Library
from threads import pools


class NativeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.lib = Library()
        self.lib.home = Path(folder.name).resolve()
        self.lib.data_dir = self.lib.home / "prefs"

    def tearDown(self):
        pools["save"].waitForDone()
        pools["disk"].waitForDone()

    def test_frame(self):
        image = QImage(1280, 720, QImage.Format.Format_RGB32)
        image.fill(QColor("black"))
        image.setPixelColor(640, 360, QColor("red"))
        crop = framed(image, 2, 1, 0)
        self.assertEqual((crop.width(), crop.height()), (360, 360))
        self.assertEqual(crop.pixelColor(180, 180), QColor("red"))
        rotated = framed(image, 3, 0, 1)
        self.assertEqual((rotated.width(), rotated.height()), (240, 426))

    def test_access_persists_and_stops_preview(self):
        camera = CameraStream()
        camera.isolated = True
        camera.access = self.lib.allowed
        self.lib.accessChanged.connect(camera.accessChanged)
        self.lib.allow("camera", False)
        camera.start(None, "camera")
        self.assertIsNone(camera.sink)
        self.assertFalse(self.lib.allowed("camera"))
        self.assertTrue(self.lib.allowed("scan"))
        pools["save"].waitForDone()
        restored = Library()
        restored.data_dir = self.lib.data_dir
        restored.prepare()
        pools["disk"].waitForDone()
        QTest.qWait(20)
        self.assertFalse(restored.allowed("camera"))
        restored.allow("camera", True)
        self.assertTrue(restored.allowed("camera"))

    def test_copy_stays_in_home_and_never_replaces(self):
        source = self.lib.home / "sample.txt"
        source.write_text("hello")
        dest = self.lib.home / "dest"
        dest.mkdir()
        self.lib._copy(source, dest)
        target = dest / source.name
        self.assertEqual(target.read_text(), "hello")
        source.write_text("changed")
        self.lib._copy(source, dest)
        self.assertEqual(target.read_text(), "hello")
        with tempfile.TemporaryDirectory() as outside:
            link = self.lib.home / "link"
            link.symlink_to(outside)
            self.lib._copy(source, link)
            self.assertFalse((link / source.name).exists())
        self.lib.allow("files", False)
        target.unlink()
        self.lib._copy(source, dest)
        self.assertFalse(target.exists())
        self.assertNotEqual(self.lib._text(source), "changed")
