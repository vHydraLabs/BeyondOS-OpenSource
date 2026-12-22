"""Bloqueo de la sesión, temas y cotizaciones de BeyondOS."""
import colorsys
import hashlib
import hmac
import http.client
import json
import math
import os
import re
import secrets
import shutil
import subprocess
import time
import urllib.request

from PyQt6.QtCore import QIODevice, QObject, QSaveFile, QSize, QUrl, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QColor, QImageReader

from library import ROOT
from threads import enqueue

LUMA_COLS, LUMA_ROWS = 8, 12


class Device(QObject):
    paletteReady = pyqtSignal(str, "QVariantList")
    pinChanged = pyqtSignal(bool)
    unlocked = pyqtSignal()
    lockError = pyqtSignal(str)
    fingerprintDone = pyqtSignal(bool)
    rates = pyqtSignal("QVariantMap")
    ratesFailed = pyqtSignal()

    def __init__(self, library):
        super().__init__()
        self._file = library.data_dir / ".screen-lock"
        self._attempts = 0
        self._retry_after = 0
        self._verifying = False
        self._pin_pending = False
        self._fetching = False

    @pyqtSlot(result=bool)
    def protected(self):
        return self._file.exists()

    @staticmethod
    def _derive(pin, salt):
        return hashlib.scrypt(pin.encode(), salt=salt, n=16384, r=8, p=1, dklen=32)

    def _check(self, pin):
        if self._retry_after > time.monotonic():
            seconds = math.ceil(self._retry_after - time.monotonic())
            self.lockError.emit(f"Intenta de nuevo en {seconds} s")
            return False
        try:
            saved = self._file.read_bytes()
            if len(saved) == 48 and hmac.compare_digest(saved[16:], self._derive(pin, saved[:16])):
                self._attempts = 0
                return True
        except OSError:
            self.lockError.emit("No se pudo leer el PIN.")
            return False
        self._attempts += 1
        if self._attempts >= 5:
            self._retry_after = time.monotonic() + 30
            self._attempts = 0
        self.lockError.emit("PIN incorrecto")
        return False

    @pyqtSlot(str)
    def verify(self, pin):
        if self._pin_pending:
            return
        self._pin_pending = True

        def verify_pin():
            try:
                if self.protected() and self._check(pin):
                    self.unlocked.emit()
            finally:
                self._pin_pending = False
        enqueue(verify_pin, priority=2)

    @pyqtSlot(str, str)
    def setPin(self, old, new):
        if self._pin_pending:
            return
        self._pin_pending = True

        def save_pin():
            try:
                self._set_pin(old, new)
            finally:
                self._pin_pending = False
        enqueue(save_pin, priority=2)

    def _set_pin(self, old, new):
        if self.protected() and not self._check(old):
            return False
        if new and not re.fullmatch("[0-9]{4}", new):
            self.lockError.emit("Usa cuatro dígitos.")
            return False
        try:
            if new:
                self._file.parent.mkdir(exist_ok=True, parents=True)
                salt = secrets.token_bytes(16)
                saved = salt + self._derive(new, salt)
                file = QSaveFile(str(self._file))
                if not file.open(QIODevice.OpenModeFlag.WriteOnly):
                    raise OSError
                if file.write(saved) != len(saved) or not file.commit():
                    raise OSError
                self._file.chmod(0o600)
            else:
                self._file.unlink(missing_ok=True)
        except OSError:
            self.lockError.emit("No se pudo guardar el PIN.")
            return False
        self.pinChanged.emit(bool(new))
        return True

    @pyqtSlot()
    def fingerprint(self):
        if self._verifying:
            return
        self._verifying = True

        def work():
            matched = False
            try:
                if shutil.which("fprintd-verify"):
                    result = subprocess.run(["fprintd-verify"], timeout=15, capture_output=True,
                                            env={**os.environ, "LC_ALL": "C.UTF-8"})
                    matched = result.returncode == 0 and b"verify-match" in result.stdout
            except Exception:
                pass
            finally:
                self._verifying = False
            self.fingerprintDone.emit(matched)
        enqueue(work, pool="network")

    @pyqtSlot(str)
    def requestPalette(self, url):
        enqueue(lambda: self.paletteReady.emit(url, self.palette(url)))

    def palette(self, url):
        path = QUrl(url).toLocalFile() or str(ROOT / "wallpaper.jpg")
        reader = QImageReader(path)
        reader.setScaledSize(QSize(36, 36))
        image = reader.read()
        tones = {}
        w, h = image.width(), image.height()
        lumas = [[0.0] * w for _ in range(h)]
        for y in range(h):
            for x in range(w):
                color = image.pixelColor(x, y)
                lumas[y][x] = 0.2126 * color.redF() + 0.7152 * color.greenF() + 0.0722 * color.blueF()
                if color.hslSaturationF() < 0.12:
                    continue
                hue = round(color.hslHueF() * 18) % 18
                tones[hue] = tones.get(hue, 0) + color.hslSaturationF()
        hues = sorted(tones, key=tones.get, reverse=True)
        main = hues[0] / 18 if hues else 0.52
        accents = [main, (main + 0.10) % 1, (main + 0.51) % 1]
        # After the 3 accents: LUMA_COLS x LUMA_ROWS grid (row-major) of mean wallpaper brightness 0..1,
        # used by Theme.inkFor() to pick white or dark ink for whatever sits over each part of the screen.
        grid = []
        for gy in range(LUMA_ROWS):
            y0, y1 = gy * h // LUMA_ROWS, max(gy * h // LUMA_ROWS + 1, (gy + 1) * h // LUMA_ROWS)
            for gx in range(LUMA_COLS):
                x0, x1 = gx * w // LUMA_COLS, max(gx * w // LUMA_COLS + 1, (gx + 1) * w // LUMA_COLS)
                cell = [lumas[y][x] for y in range(y0, min(y1, h)) for x in range(x0, min(x1, w))]
                grid.append(sum(cell) / len(cell) if cell else 0.0)
        return [QColor.fromRgbF(*colorsys.hls_to_rgb(hue, 0.76, 0.82)).name() for hue in accents] + grid

    @pyqtSlot()
    def fetchRates(self):
        if self._fetching:
            return
        self._fetching = True

        def work():
            try:
                with urllib.request.urlopen("https://api.coinbase.com/v2/exchange-rates?currency=USD", timeout=10) as response:
                    data = json.load(response)["data"]["rates"]
                selected = ["USD", "PYG", "ARS", "BRL", "EUR", "GBP", "CLP", "UYU", "PEN", "BOB",
                            "MXN", "COP", "CAD", "AUD", "CNY", "JPY", "CHF", "KRW", "INR"]
                rates = {key: float(data[key]) for key in selected if key in data and float(data[key]) > 0}
                if "USD" not in rates or len(rates) < 2:
                    raise ValueError
                self.rates.emit({"values": rates, "updated": int(time.time() * 1000)})
            except (OSError, KeyError, TypeError, ValueError, http.client.HTTPException):
                self.ratesFailed.emit()
            finally:
                self._fetching = False
        enqueue(work, pool="network")
