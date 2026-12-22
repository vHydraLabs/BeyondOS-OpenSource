"""Recorre las interacciones de BeyondOS y guarda secuencias de cuadros.

Corre dentro del contenedor de captura (ver tools/capture.sh): arranca main.py en modo
aislado (datos temporales, sin red) con el reloj ralentizado por libfaketime, así los
tiempos de los cuadros son "virtuales" y no dependen de la velocidad del equipo.
"""
import json
import os
import shutil
import sys
import time
import traceback
from pathlib import Path

ROOT = Path(os.environ.get("MOTION_SRC", Path(__file__).resolve().parents[1]))
OUT = Path(os.environ.get("MOTION_OUT", "/out"))
ONLY = [n for n in os.environ.get("MOTION_ONLY", "").split(",") if n]
STEP = int(os.environ.get("MOTION_STEP", "50"))
sys.path.insert(0, str(ROOT))

from PyQt6.QtCore import QEvent, QEventLoop, QPointF, QRect, Qt, QTimer
from PyQt6.QtGui import QColor, QFont, QImage, QMouseEvent, QPainter

import profile_qml


def hold(ms):
    loop = QEventLoop()
    QTimer.singleShot(max(1, int(ms)), loop.quit)
    loop.exec()


def sheet(name, frames):
    """Hoja de contactos: todos los cuadros de un escenario en una sola imagen."""
    if not frames:
        return
    thumb_w = 210
    thumb_h = round(thumb_w * frames[0][1].height() / frames[0][1].width())
    cols = 8
    rows = (len(frames) + cols - 1) // cols
    canvas = QImage(cols * (thumb_w + 6), rows * (thumb_h + 22), QImage.Format.Format_RGB32)
    canvas.fill(QColor("#303038"))
    painter = QPainter(canvas)
    painter.setPen(QColor("white"))
    painter.setFont(QFont("DejaVu Sans", 10))
    for i, (stamp, image) in enumerate(frames):
        x, y = (i % cols) * (thumb_w + 6), (i // cols) * (thumb_h + 22)
        painter.drawText(x + 4, y + 15, f"{stamp} ms")
        painter.drawImage(QRect(x, y + 22, thumb_w, thumb_h), image.scaled(
            thumb_w, thumb_h, Qt.AspectRatioMode.IgnoreAspectRatio, Qt.TransformationMode.SmoothTransformation))
    painter.end()
    canvas.save(str(OUT / f"{name}.jpg"), "JPG", 82)


class Stage:
    def __init__(self, app, window, engine):
        self.app, self.window, self.engine = app, window, engine
        engine.globalObject().setProperty("w", engine.newQObject(window))
        self.frames = []
        self.clock = 0
        self.recording = False

    def js(self, code):
        value = self.engine.evaluate(code)
        if value.isError():
            print("JS:", code, "->", value.toString(), file=sys.stderr, flush=True)
        return value.toVariant()

    def grab(self):
        self.frames.append((self.clock, self.window.grabWindow()))

    def run(self, ms, step=STEP):
        """Avanza ms virtuales capturando un cuadro cada step."""
        end = time.monotonic() + ms / 1000
        start = time.monotonic() - self.clock / 1000
        while time.monotonic() < end:
            tick = time.monotonic()
            hold(step - (time.monotonic() - tick) * 1000)
            self.clock = round((time.monotonic() - start) * 1000)
            if self.recording:
                self.grab()

    def mouse(self, kind, x, y):
        types = {"down": QEvent.Type.MouseButtonPress, "move": QEvent.Type.MouseMove,
                 "up": QEvent.Type.MouseButtonRelease}
        button = Qt.MouseButton.NoButton if kind == "move" else Qt.MouseButton.LeftButton
        buttons = Qt.MouseButton.NoButton if kind == "up" else Qt.MouseButton.LeftButton
        point = QPointF(x, y)
        self.app.sendEvent(self.window, QMouseEvent(types[kind], point, point, point, button, buttons,
                                                    Qt.KeyboardModifier.NoModifier))

    def tap(self, x, y):
        self.mouse("down", x, y)
        hold(30)
        self.mouse("up", x, y)

    def drag(self, a, b, ms, release=True, steps=10):
        self.mouse("down", *a)
        for i in range(1, steps + 1):
            self.run(ms / steps, step=ms / steps)
            self.mouse("move", a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps)
        if release:
            self.mouse("up", *b)

    def record(self, name, action, ms=900, step=STEP):
        if ONLY and name not in ONLY:
            # Igual se ejecuta: los escenarios siguientes dependen del estado.
            action()
            self.run(ms)
            return
        print("·", name, flush=True)
        self.frames, self.clock, self.recording = [], 0, True
        self.grab()
        action()
        self.run(ms, step)
        self.recording = False
        folder = OUT / name
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir(parents=True, exist_ok=True)
        for i, (stamp, image) in enumerate(self.frames):
            image.save(str(folder / f"{i:02d}_{stamp:05d}ms.jpg"), "JPG", 80)
        sheet(name, self.frames)


def seed(stage):
    day = time.strftime("%Y-%m-%d")
    weather = {"city": "Asunción", "query": "Asunción", "temp": 29, "code": "116", "text": "Parcialmente nublado",
               "feels": 32, "wind": "14", "winddir": "90", "humidity": "62", "uv": "7", "night": False,
               "updated": int(time.time() * 1000),
               "days": [{"date": day, "min": 21, "max": 31, "code": "116"}] * 3}
    agenda = [{"id": i, "text": t, "done": False, "date": day}
              for i, t in enumerate(["Comprar pan (prueba)", "Llamar al taller", "Regar las plantas"])]
    now = int(time.time() * 1000)
    notes = [{"id": str(i), "title": t, "body": "Texto de ejemplo para la captura de movimiento.",
              "photo": "", "strokes": [], "pinned": i == 0, "modified": now - i * 60000}
             for i, t in enumerate(["Ideas", "Lista de viaje", "Receta", "Reunión"])]
    library = stage.engine.rootContext().contextProperty("library")
    library.write("notes", json.dumps(notes))
    library.write("agenda", json.dumps(agenda))
    stage.js("w.wx = %s" % json.dumps(weather))
    stage.js("w.agenda = %s" % json.dumps(agenda))


def scenarios(s):
    w, h = s.window.width(), s.window.height()
    message = json.dumps({"chat": "prueba@s.whatsapp.net", "chatName": "Ana (prueba)",
                          "preview": "¿Salimos a las ocho?"})

    def home():
        s.js("w.home()")
        s.run(1200)

    def icon(key):
        rect = s.js("(function(){const r = w.desktop.iconRect('%s'); return r ? [r.x + r.width/2, r.y + r.height/2] : null})()" % key)
        return rect or [w / 2, h * 0.6]

    s.record("01_arranque", lambda: None, 8800, 400)
    seed(s)
    s.run(1200)
    s.record("02_desbloqueo", lambda: s.drag((w / 2, h * 0.78), (w / 2, h * 0.2), 350), 1600)
    s.run(800)
    if s.js("w.locked"):
        s.js("w.openApp('clock'); w.home()")
        s.run(1500)

    clock = icon("clock")
    s.record("03_abrir_app", lambda: s.tap(*clock), 800)
    s.run(900)
    s.record("04_cerrar_app", lambda: s.js("w.home()"), 800)
    s.run(500)

    settings = icon("settings")
    s.tap(*settings)
    s.run(2500)
    s.record("05_cerrar_gesto", lambda: s.drag((w / 2, h - 12), (w / 2, h - 260), 300), 900)
    s.run(600)

    s.tap(*settings)
    s.run(1800)
    s.record("06_ajustes_hoja", lambda: s.js(
        "(function(){const p = w.currentPage.itemAt(w.current).view; p.section('display', 'Pantalla y brillo')})()"), 700)
    s.run(400)
    home()

    s.record("07_paginas", lambda: s.drag((w * 0.85, h * 0.6), (w * 0.2, h * 0.6), 300), 900)
    s.run(400)
    s.js("w.desktop.go(0)")
    s.run(900)

    s.record("08_centro_control", lambda: s.drag((w - 70, 14), (w - 70, 330), 350), 800)
    s.run(500)
    s.record("09_cerrar_centro", lambda: s.js("w.openCC(false)"), 600)
    s.run(500)

    s.record("10_aviso", lambda: s.js("w.lastChat = %s; w.messageVisible = true" % message), 800)
    s.js("w.messageVisible = false")
    s.run(700)
    s.record("11_nota_del_sistema", lambda: s.js("w.notify('Diseño del inicio bloqueado')"), 700)
    s.js("w.note = ''")
    s.run(600)

    s.record("12_multitarea", lambda: s.js("w.showPanel('tasks')"), 800)
    s.record("13_cerrar_multitarea", lambda: s.js("w.dismissPanel()"), 500)
    s.run(400)
    s.record("14_cajon", lambda: s.js("w.showPanel('drawer')"), 900)
    s.record("15_cerrar_cajon", lambda: s.js("w.dismissPanel()"), 500)
    s.run(400)

    s.record("16_editar_inicio", lambda: s.js("w.desktop.editing = true"), 900)
    home()
    s.record("17_carpeta", lambda: (s.js("w.desktop.folderOrigin = Qt.point(%d, %d)" % (w / 2, h / 2)),
                                     s.js("w.desktop.folder = {name:'Prueba', key:'', children:["
                                          "{key:'notes',name:'Notas',top:'#ffd76a',bottom:'#ff9f2e',glyph:'note-pencil'},"
                                          "{key:'clock',name:'Reloj',top:'#3a3a44',bottom:'#141418',glyph:'alarm'}]}")), 700)
    home()

    for key, label in (("weather", "18_clima"), ("notes", "19_notas"), ("calc", "20_calculadora")):
        s.record(label, lambda key=key: s.js("w.openApp('%s')" % key), 1100)
        s.run(1500)
        home()

    s.js("w.openApp('notes')")
    s.run(1800)
    s.record("21_editor_nota", lambda: s.js(
        "(function(){const p = w.currentPage.itemAt(w.current).view; p.edit({})})()"), 800)
    home()

    s.record("22_bloquear", lambda: s.js("w.lockNow()"), 900)

    # Escenarios de lo nuevo (la interfaz anterior no los tenía).
    s.js("w.wake(); w.openApp('calc')")
    s.run(2000)
    s.js("w.home(); w.openApp('clock')")
    s.run(2000)
    s.record("23_cambiar_app", lambda: s.drag((w * 0.3, h - 12), (w * 0.9, h - 16), 320), 800)
    s.run(900)
    s.record("24_gesto_atras", lambda: s.drag((5, h * 0.5), (w * 0.75, h * 0.5), 450), 800)
    home()
    s.js("w.openApp('settings')")
    s.run(2000)
    s.record("25_animaciones", lambda: s.js(
        "(function(){const p = w.currentPage.itemAt(w.current).view; p.section('motion', '')})()"), 1500)
    home()
    s.record("26_revelado", lambda: s.js("w.revealChange(function() {})"), 1100)
    s.run(600)
    s.record("27_apagado_simulado", lambda: s.js("w.depart('off', null)"), 2800)


def capture(app, window, engine):
    try:
        OUT.mkdir(parents=True, exist_ok=True)
        stage = Stage(app, window, engine)
        hold(100)
        scenarios(stage)
    except Exception:
        traceback.print_exc()
        app.exit(1)
        return
    app.quit()


profile_qml.benchmark = capture

if __name__ == "__main__":
    import main
    pictures = Path.home() / "Pictures" / "BeyondOS"
    pictures.mkdir(parents=True, exist_ok=True)
    for image in sorted((ROOT / "assets" / "wallpapers").glob("*.jpg"))[:6]:
        shutil.copy(image, pictures)
    sys.argv = [str(ROOT / "main.py"), "--profile"]
    # main.main() agenda benchmark() a los 550 ms: acá es la captura, ya sin la pantalla de arranque saltada.
    sys.exit(main.main())
