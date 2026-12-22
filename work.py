"""Cola de trabajo de BeyondOS. Mantiene la E/S y la inferencia fuera del hilo de Qt."""
from dataclasses import dataclass, field
from datetime import datetime
from contextlib import closing
import itertools
import json
import logging
import sqlite3
import threading

from PyQt6.QtCore import QObject, QStandardPaths, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QImage

from threads import enqueue
from library import entry, location


# Only categories are recorded. Never save queries, names, paths or model output here.
ACCESS = {
    "translate": ("Traductor", "Texto"),
    "record": ("Notebook", "Micrófono"),
    "transcribe": ("Notebook", "Grabación local"),
    "summary": ("Notebook", "Texto"),
    "write": ("Redactor", "Texto"),
    "remember": ("Mind Space", "Pantalla"),
    "rememberVideo": ("Mind Space", "Vídeo y audio"),
    "plan": ("Mind Pilot", "Solicitud y lista de archivos"),
    "pilot": ("Mind Pilot", "Archivos seleccionados"),
    "vision": ("OC", "Cámara"),
    "detect": ("OC", "Imagen"),
    "ocr": ("OC", "Imagen y texto"),
    "edit": ("Photo Agent", "Fotos e instrucciones"),
    "cutout": ("Blend", "Fotografía"),
    "sticker": ("Blend", "Vídeo"),
    "erase": ("Borrador", "Fotografía y selección"),
}
MEDIA = {"edit", "cutout", "erase", "sticker", "collage", "movie", "montage"}
SCANNER = {"vision", "detect", "ocr", "food", "releaseVision"}
AUDIO = {"record", "transcribe", "rememberVideo"}
LANGUAGE = {"summary", "write", "translate", "remember"}
DOCUMENTS = {"plan", "pilot", "pdf"}
ACTIONS = MEDIA | SCANNER | AUDIO | LANGUAGE | DOCUMENTS | {"report"}


class Cancelled(Exception):
    pass


@dataclass
class Task:
    key: int
    operation: str
    arguments: dict
    report: object
    update: object
    cancelled: threading.Event = field(default_factory=threading.Event)
    finish: threading.Event = field(default_factory=threading.Event)

    def check(self):
        if self.cancelled.is_set():
            raise Cancelled

    def progress(self, status):
        self.check()
        self.report(self.key, status)

    def partial(self, text):
        self.check()
        self.update(self.key, text)


class Activity:
    def __init__(self, root):
        self.root = root
        self.path = root / "activity.sqlite"

    def record(self, name):
        feature, data = ACCESS[name]
        self.root.mkdir(parents=True, exist_ok=True)
        with closing(sqlite3.connect(self.path)) as db, db:
            db.execute("CREATE TABLE IF NOT EXISTS access (stamp TEXT, feature TEXT, data TEXT)")
            db.execute("INSERT INTO access VALUES (?, ?, ?)",
                       (datetime.now().astimezone().isoformat(timespec="seconds"), feature, data))

    def entries(self, count=-1):
        if not self.path.exists():
            return []
        with closing(sqlite3.connect(self.path)) as db:
            db.row_factory = sqlite3.Row
            return [dict(row) for row in db.execute(
                "SELECT stamp, feature, data FROM access ORDER BY rowid DESC LIMIT ?", (count,))]

    def export(self):
        root = location(QStandardPaths.StandardLocation.DocumentsLocation) / "BeyondOS"
        root.mkdir(parents=True, exist_ok=True)
        path = root / datetime.now().strftime("Actividad_IA_%Y%m%d_%H%M%S_%f.json")
        with path.open("x", encoding="utf-8") as handle:
            json.dump(self.entries(), handle, indent=2, ensure_ascii=False)
        return {"item": entry(path), "folder": str(root), "message": "Informe guardado en Documentos"}


class Work(QObject):
    progress = pyqtSignal(int, str)
    partial = pyqtSignal(int, str)
    completed = pyqtSignal(int, str, "QVariantMap")
    failed = pyqtSignal(int, str)
    activityChanged = pyqtSignal()
    recentReady = pyqtSignal("QVariantList")
    _delivered = pyqtSignal(int)

    def __init__(self, library, camera):
        super().__init__()
        self.activity = Activity(library.data_dir)
        self.camera = camera
        self.library = library
        library.accessChanged.connect(self._access_changed)
        self._ids = itertools.count(1)
        self._tasks = {}
        self._delivered.connect(self._release)
        self._stopping = threading.Event()

    def _access_changed(self, key, enabled):
        if key == "record" and not enabled:
            for task in self._tasks.values():
                if task.operation == "record":
                    task.cancelled.set()

    @pyqtSlot()
    def recent(self):
        def read():
            try:
                self.recentReady.emit(self.activity.entries(100))
            except (OSError, sqlite3.Error):
                self.recentReady.emit([])
        enqueue(read)

    @pyqtSlot(str, "QVariantMap", result=int)
    def submit(self, operation, arguments):
        if operation == "record" and not self.library.allowed("record"):
            self.library.message.emit("Activá el micrófono de Notebook en Ajustes → Permisos.")
            return 0
        if operation not in ACTIONS or self._stopping.is_set():
            return 0
        if any(arguments.get(k) for k in ("path", "paths", "images")):
            key = "photos" if operation in MEDIA | SCANNER else "files"
            if not self.library.allowed(key):
                self.library.message.emit("Activa el acceso a " + ("fotos" if key == "photos" else "archivos") + " en Ajustes → Permisos.")
                return 0
        if operation in {"vision", "ocr"} and not arguments.get("path"):
            frame = self.camera.sink.videoFrame() if self.camera.sink else None
            if not frame or not frame.isValid():
                return 0
            arguments["frame"] = frame
        return self._schedule(operation, arguments)

    @pyqtSlot(QImage, str, result=int)
    def rememberImage(self, image, title):
        if image.isNull():
            return 0
        return self._schedule("remember", {"screen": QImage(image), "title": title})

    def _schedule(self, operation, arguments):
        if len(self._tasks) >= 12:
            return 0
        key = next(self._ids)
        task = Task(key, operation, arguments, self.progress.emit, self.partial.emit)
        if operation == "record":
            if any(t.operation == "record" for t in self._tasks.values()):
                return 0
            self._tasks[key] = task
            enqueue(self._run, task, pool="capture")
        else:
            self._tasks[key] = task
            priority = 0 if operation in {"summary", "remember", "report", "plan"} else 2 if operation in MEDIA else 1
            enqueue(self._run, task, pool="compute", priority=-priority)
        return key

    @pyqtSlot(int)
    def _release(self, key):
        self._tasks.pop(key, None)

    @pyqtSlot(int)
    def cancel(self, key):
        if key in self._tasks:
            self._tasks[key].cancelled.set()

    @pyqtSlot(int)
    def finish(self, key):
        if key in self._tasks:
            self._tasks[key].finish.set()

    @pyqtSlot()
    def shutdown(self):
        self._stopping.set()
        for task in self._tasks.values():
            task.cancelled.set()

    def _run(self, task):
        try:
            task.check()
            name = task.operation
            if name in ACCESS and (name != "vision" or task.arguments.get("first")):
                self.activity.record(name)
                self.activityChanged.emit()
            result = self._dispatch(task)
            if not self._stopping.is_set():
                self.completed.emit(task.key, name, result)
        except Cancelled:
            self.failed.emit(task.key, "Operación cancelada")
        except ImportError:
            self.failed.emit(task.key, "Falta un componente local. Comprueba la instalación de BeyondOS.")
        except ValueError as exc:
            self.failed.emit(task.key, str(exc)[:250] or "Revisa los datos de entrada.")
        except (TimeoutError, ConnectionError):
            self.failed.emit(task.key, "Se agotó el tiempo de conexión. Prueba de nuevo.")
        except OSError as exc:
            message = ("No hay espacio suficiente." if exc.errno == 28 else
                       "No se pudo leer el archivo o descargar el modelo. Comprueba la conexión.")
            self.failed.emit(task.key, message)
        except Exception as exc:
            logging.warning("Fallo en %s (%s)", task.operation, type(exc).__name__)
            self.failed.emit(task.key, "No se pudo completar la tarea en este dispositivo.")
        finally:
            self._delivered.emit(task.key)

    def _dispatch(self, task):
        name = task.operation
        if name == "report":
            return self.activity.export()
        if name in AUDIO:
            from speech import transcribe
            return transcribe(task)
        if name in LANGUAGE:
            from language import process
            return process(task)
        if name in DOCUMENTS:
            from documents import process
            return process(task)
        if name in MEDIA:
            from studio import process
            return process(task)
        from scanner import process
        return process(task)
