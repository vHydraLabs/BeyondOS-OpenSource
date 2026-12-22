"""Repeatable frame pacing benchmark for the real BeyondOS scene graph."""
import json
import time
import traceback

from PyQt6.QtCore import QEventLoop, QTimer, Qt, QUrl
from PyQt6.QtQml import QQmlComponent, qmlContext


def hold(milliseconds):
    loop = QEventLoop()
    QTimer.singleShot(milliseconds, loop.quit)
    loop.exec()


def animate(engine, target, attribute, start, end):
    component = QQmlComponent(engine)
    component.setData(b"""
        import QtQuick
        SequentialAnimation {
            required property var host
            required property string attribute
            required property real first
            required property real last
            running: true
            loops: Animation.Infinite
            NumberAnimation { target: host; property: attribute; from: first; to: last; duration: 1250 }
            NumberAnimation { target: host; property: attribute; from: last; to: first; duration: 1250 }
        }
    """, QUrl())
    if component.isError():
        raise RuntimeError(component.errorString())
    animation = component.createWithInitialProperties({
        "host": target, "attribute": attribute, "first": start, "last": end,
    }, qmlContext(target))
    animation.setParent(target)
    return animation


def scrolling_child(root):
    for child in root.childItems():
        if not child.isVisible() or not child.isEnabled():
            continue
        if child.metaObject().indexOfProperty("contentY") >= 0 and child.property("contentHeight") > child.height():
            return child
        result = scrolling_child(child)
        if result:
            return result
    return None


def benchmark(app, window, engine):
    frames = []
    refresh = max(1., window.screen().refreshRate())

    def frame_swap():
        frames.append(time.perf_counter_ns())

    def measure(name, milliseconds):
        frames.clear()
        start = time.perf_counter()
        cpu = time.process_time()
        hold(milliseconds)
        elapsed = time.perf_counter() - start
        used = time.process_time() - cpu
        stamps = list(frames)
        intervals = sorted((b - a) / 1e6 for a, b in zip(stamps, stamps[1:]))

        def percentile(fraction):
            if not intervals:
                return None
            return round(intervals[min(int(len(intervals) * fraction), len(intervals) - 1)], 2)
        print(json.dumps({
            "scene": name, "frames": len(stamps), "fps": round(len(stamps) / elapsed, 2),
            "cpu_percent": round(used * 100 / elapsed, 1), "median_ms": percentile(.5),
            "p95_ms": percentile(.95), "max_ms": percentile(1),
            "slow_intervals": sum(value > 1500 / refresh for value in intervals),
        }), flush=True)

    engine.globalObject().setProperty("testWindow", engine.newQObject(window))

    def evaluate(code):
        value = engine.evaluate(code)
        if value.isError():
            raise RuntimeError(value.toString())
        return value

    try:
        window.frameSwapped.connect(frame_swap, Qt.ConnectionType.DirectConnection)
        print(json.dumps({"backend": str(window.rendererInterface().graphicsApi()), "refresh_hz": refresh,
                          "graphics": json.loads(engine.rootContext().contextProperty("library").read("graphics")),
                          "logical_size": [window.width(), window.height()], "dpr": window.devicePixelRatio()}))
        evaluate('testWindow.wx = {code:"113", temp:28, text:"Despejado"}')
        hold(2400)
        measure("lock_idle", 2000)
        evaluate('testWindow.openApp("clock"); testWindow.home()')
        hold(1900)
        measure("home_idle", 2000)
        desktop = evaluate("testWindow.desktop").toQObject()
        if desktop and desktop.property("pageCount") > 1:
            swipe = animate(engine, desktop, "position", 0., 1.)
            measure("desktop_pages", 5000)
            swipe.stop()
            evaluate("testWindow.desktop.go(0)")
            hold(650)
        evaluate("testWindow.ccDrag = true; testWindow.cc = 0.12")
        hold(500)
        animation = animate(engine, window, "cc", .12, 1)
        measure("controls", 5000)
        animation.stop()
        evaluate("testWindow.cc = 0; testWindow.ccDrag = false")
        hold(600)
        start = time.perf_counter()
        evaluate('testWindow.openApp("settings")')
        while time.perf_counter() - start < 12:
            hold(10)
            page = evaluate("testWindow.currentPage.itemAt(testWindow.current).view").toQObject()
            if page:
                break
        else:
            raise RuntimeError("Settings failed to load")
        print(json.dumps({"settings_load_ms": round((time.perf_counter() - start) * 1000)}))
        hold(950)
        scroller = scrolling_child(page)
        if not scroller:
            raise RuntimeError("No scrollable settings page")
        extent = scroller.property("contentHeight") - scroller.height()
        animation = animate(engine, scroller, "contentY", 0, min(465., extent))
        measure("settings_scroll", 5000)
        animation.stop()
        evaluate("testWindow.dragging = true")
        animation = animate(engine, window, "drag", .1, .9)
        measure("home_swipe", 5000)
        animation.stop()
        evaluate("testWindow.drag=0; testWindow.dragging=false")
        hold(550)
        measure("settings_idle", 2000)
        window.frameSwapped.disconnect(frame_swap)
    except Exception:
        traceback.print_exc()
        app.exit(1)
        return
    app.quit()
