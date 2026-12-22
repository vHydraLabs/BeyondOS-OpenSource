"""Offline Qt Multimedia check, executed in the Linux image by check_playback.sh."""
from array import array
import os
from pathlib import Path
import subprocess
import sys
import threading
import time
import traceback

from PyQt6.QtCore import QTimer

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import main
import profile_qml
import tiktok_service


def comments(endpoint, params):
    if endpoint == "comment/list":
        return {"comments": [{"user": {"nickname": "Ana"}, "text": "¡Qué vista!"}]}
    return []


def check(app, window, engine):
    wait = profile_qml.hold
    engine.globalObject().setProperty("win", engine.newQObject(window))

    def js(code):
        result = engine.evaluate(code)
        if result.isError():
            raise RuntimeError(result.toString())
        return result.toVariant()

    def until(condition, timeout=15):
        start = time.monotonic()
        while not js(condition):
            wait(70)
            if time.monotonic() - start > timeout:
                raise AssertionError(condition)

    capture = subprocess.Popen(["parec", "--device=check.monitor", "--raw", "--rate=16000",
                                "--channels=1", "--format=s16le", "--latency-msec=40"], stdout=subprocess.PIPE)
    data = bytearray()

    def monitor():
        while block := capture.stdout.read(1024):
            data.extend(block)

    thread = threading.Thread(target=monitor, daemon=True)
    thread.start()

    def sound(name, audible, duration=800):
        wait(650)
        offset = len(data)
        wait(duration)
        samples = array("h", bytes(data[offset:]))
        peak = max(map(abs, samples), default=-1)
        print(name, len(samples), peak, flush=True)
        assert samples and (peak > 40 if audible else peak == 0), name

    try:
        tiktok_service.request = comments
        service = engine.rootContext().contextProperty("tikTok")
        assert service.isolated
        for i in range(4):
            key = str(7900000000000000000 + i)
            service.warm[key] = dict(key=key, author="paisajes", name="Paisajes", region="PY",
                                     description="Prueba de reproducción", hearts=850, comments=1,
                                     shares=30, saves=15, song="Audio de prueba", artist="BeyondOS")
            service.cache[key] = str(Path(os.environ["XDG_RUNTIME_DIR"]) / f"video{i}.mp4")
        js("win.openApp('tiktok')")
        until("win.current >= 0 && !!win.currentPage.itemAt(win.current).view")
        js("var tt = win.currentPage.itemAt(win.current).view")
        until("tt.player.hasAudio && tt.player.position > 0 && tt.keepAwake")
        assert not js("tt.player.audioOutput.muted")
        sound("start", True)
        js("tt.showComments()")
        until("tt.comments.length === 1")
        # The fixture lasts 2.2 seconds. Check the sound after two full cycles.
        wait(4600)
        sound("loop with comments", True)
        js("tt.goBack(); tt.muted = true")
        sound("mute", False)
        assert js("tt.keepAwake")
        js("tt.muted = false; tt.paused = true")
        sound("manual pause", False)
        js("tt.paused = false")
        sound("resume", True)
        js("tt.step(1)")
        until("tt.position === 1 && tt.player.position > 0")
        sound("next clip", True)
        js("win.openCC(true)")
        sound("volume controls", True)
        js("win.openCC(false); win.home()")
        sound("background", False)
        js("win.openApp('tiktok')")
        sound("return", True)
        js("win.lockNow()")
        sound("lock", False)
    except Exception:
        traceback.print_exc()
        app.exit(1)
    else:
        app.quit()
    finally:
        capture.terminate()
        capture.wait(timeout=5)
        thread.join(timeout=2)


if __name__ == "__main__":
    profile_qml.benchmark = check
    sys.exit(main.main())
