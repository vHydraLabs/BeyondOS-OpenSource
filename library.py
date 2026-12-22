"""Archivos locales y preferencias de las aplicaciones de BeyondOS."""
import json
import os
import shutil
from datetime import datetime
from pathlib import Path

from PyQt6.QtCore import QFile, QObject, QSaveFile, QIODevice, QStandardPaths, QUrl, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QImage

from threads import enqueue

ROOT = Path(__file__).resolve().parent
PICTURES = {".jpeg", ".jpg", ".png", ".webp", ".bmp", ".gif"}
AUDIO = {".mp3", ".m4a", ".aac", ".wav", ".flac", ".ogg", ".opus", ".oga"}
VIDEOS = {".mp4", ".mov", ".webm", ".mkv", ".avi", ".m4v"}
TEXT = {".txt", ".md", ".log", ".json", ".csv", ".ini", ".qml", ".py", ".sh", ".xml", ".html"}


def location(kind):
    return Path(QStandardPaths.writableLocation(kind)).expanduser()


def pictures_dir():
    return location(QStandardPaths.StandardLocation.PicturesLocation) / "BeyondOS"


def entry(path):
    stat = path.stat()
    extension = path.suffix.lower()
    if path.is_dir():
        kind = "folder"
    elif extension in PICTURES:
        kind = "image"
    elif extension in AUDIO:
        kind = "audio"
    elif extension in VIDEOS:
        kind = "video"
    elif extension in TEXT:
        kind = "text"
    else:
        kind = "file"
    return {
        "name": path.name, "title": path.stem, "kind": kind, "path": str(path),
        "url": QUrl.fromLocalFile(str(path)).toString(), "size": stat.st_size,
        "date": datetime.fromtimestamp(stat.st_mtime).strftime("%d/%m/%Y"),
        "modified": stat.st_mtime,
        "imported": path.parent.name == "Google Fotos",
    }


ACCESS = {"camera", "scan", "voice", "record", "files", "photos"}


class Library(QObject):
    message = pyqtSignal(str)
    accessChanged = pyqtSignal(str, bool)
    copied = pyqtSignal(str)
    ready = pyqtSignal()
    textReady = pyqtSignal(str, str)
    folderReady = pyqtSignal(int, "QVariantMap")
    mediaReady = pyqtSignal(str, "QVariantList")
    photoAdded = pyqtSignal(str)

    def __init__(self):
        super().__init__()
        self.home = Path.home().resolve()
        self.data_dir = location(QStandardPaths.StandardLocation.AppDataLocation)
        self._requests = {}
        self._data = {}
        self.isolated = False
        self._blocked = set()

    @pyqtSlot(str, result=bool)
    def allowed(self, key):
        return key in ACCESS and key not in self._blocked

    @pyqtSlot(str, bool)
    def allow(self, key, value):
        if key not in ACCESS or self.allowed(key) == value:
            return
        if value:
            self._blocked.discard(key)
        else:
            self._blocked.add(key)
        self.write("blockedAccess", json.dumps(sorted(self._blocked)))
        self.accessChanged.emit(key, value)
        if not value and key == "photos":
            for kind in ("image", "video"):
                self._requests[kind] = self._requests.get(kind, 0) + 1
                self.mediaReady.emit(kind, [])

    def prepare(self):
        """Populate the read-through cache before constructing the root QML."""
        def initialize():
            try:
                for path in self.data_dir.glob("*.json"):
                    if not path.stem.isidentifier() or path.is_symlink():
                        continue
                    try:
                        self._data[path.stem] = path.read_text(encoding="utf-8")
                    except (OSError, UnicodeError):
                        continue
                try:
                    self._blocked = ACCESS.intersection(json.loads(self.read("blockedAccess") or "[]"))
                except (ValueError, TypeError):
                    self._blocked = ACCESS.copy()
            finally:
                self.ready.emit()
        enqueue(initialize, priority=1)

    @pyqtSlot(str, result=str)
    def read(self, key):
        return self._data.get(key, "")

    @pyqtSlot(str, str, result=bool)
    def write(self, key, value):
        if not key.isidentifier():
            return False
        if self._data.get(key) == value:
            return True
        self._data[key] = value
        enqueue(self._commit, key, value, pool="save")
        return True

    def _commit(self, key, value):
        # Each update is immediately readable. Skip obsolete writes during a drag.
        if self._data.get(key) != value:
            return
        try:
            json.loads(value)
            self.data_dir.mkdir(parents=True, exist_ok=True)
            output = QSaveFile(str(self.data_dir / (key + ".json")))
            data = value.encode("utf-8")
            if output.open(QIODevice.OpenModeFlag.WriteOnly) and output.write(data) == len(data):
                if output.commit():
                    return
        except (OSError, ValueError):
            pass
        self.message.emit("No se pudieron guardar los cambios en el disco.")

    def _resolve(self, name):
        path = Path(name or self.home).resolve(strict=True)
        if not path.is_relative_to(self.home):
            raise PermissionError
        return path

    @pyqtSlot(str, str)
    def saveCopy(self, source, folder):
        enqueue(self._copy, source, folder)

    def _copy(self, source, folder):
        try:
            if not self.allowed("files") or self.isolated:
                raise PermissionError
            src, dest = self._resolve(source), self._resolve(folder)
            if not src.is_file() or not dest.is_dir():
                raise PermissionError
            target = dest / src.name
            # Never replace an existing file, including a dangling symlink.
            with src.open("rb") as input_file, target.open("xb") as output:
                try:
                    shutil.copyfileobj(input_file, output, 1024 * 1024)
                    output.flush()
                except OSError:
                    target.unlink(missing_ok=True)
                    raise
            self.copied.emit(str(dest))
            self.message.emit("Copia guardada.")
        except FileExistsError:
            self.message.emit("Ya existe un archivo con ese nombre.")
        except (OSError, RuntimeError):
            self.message.emit("No se pudo guardar la copia.")

    @pyqtSlot(str, result=int)
    def browse(self, name):
        request = self._requests.get("folder", 0) + 1
        self._requests["folder"] = request

        def work():
            try:
                if not self.allowed("files"):
                    raise PermissionError
                folder = self._resolve(name)
                items = []
                for child in (() if self.isolated else folder.iterdir()):
                    if self._requests["folder"] != request:
                        return
                    if child.name.startswith("."):
                        continue
                    try:
                        if child.is_symlink():
                            self._resolve(child)
                        if child.is_file() or child.is_dir():
                            items.append(entry(child))
                    except (OSError, RuntimeError):
                        continue
                items.sort(key=lambda item: (item["kind"] != "folder", item["name"].casefold()))
                relative = folder.relative_to(self.home)
                result = {
                    "path": str(folder), "name": folder.name if relative.parts else "Inicio",
                    "parent": str(folder.parent) if relative.parts else "",
                    "trail": "Inicio" + "".join(" / " + part for part in relative.parts),
                    "items": items,
                }
            except (OSError, RuntimeError):
                result = {"error": "No se puede abrir esta carpeta."}
            self.folderReady.emit(request, result)

        enqueue(work)
        return request

    @pyqtSlot(str)
    def textPreview(self, name):
        enqueue(lambda: self.textReady.emit(name, self._text(name)))

    def _text(self, name):
        try:
            if not self.allowed("files"):
                raise PermissionError
            path = self._resolve(name)
            if path.is_file() and path.suffix.lower() in TEXT:
                with path.open("r", encoding="utf-8", errors="replace") as stream:
                    return stream.read(65536)
        except (OSError, RuntimeError):
            pass
        return "No se pudo leer el archivo."

    @pyqtSlot(str)
    def trashPhoto(self, name):
        enqueue(self._trash, name)

    def _trash(self, name):
        if not self.allowed("photos"):
            return
        path = Path(name)
        folder = location(QStandardPaths.StandardLocation.PicturesLocation).resolve()
        try:
            if (path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(folder)
                    and path.suffix.lower() in PICTURES and QFile(str(path)).moveToTrash()):
                self.message.emit("Foto enviada a la papelera.")
                self.scanMedia("image")
                return
        except OSError:
            pass
        self.message.emit("No se pudo mover esta foto a la papelera.")

    @pyqtSlot(QImage)
    def saveDrawing(self, image):
        def save():
            try:
                directory = pictures_dir()
                directory.mkdir(parents=True, exist_ok=True)
                path = directory / datetime.now().strftime("Dibujo_%Y%m%d_%H%M%S_%f.png")
                if image.save(str(path)):
                    self.photoAdded.emit(QUrl.fromLocalFile(str(path)).toString())
                    self.message.emit("Dibujo guardado en Galería.")
                    return
            except OSError:
                pass
            self.message.emit("No se pudo guardar el dibujo.")
        enqueue(save)

    @pyqtSlot(str)
    def scanMedia(self, kind):
        if kind not in ("audio", "image", "video"):
            return
        if kind != "audio" and not self.allowed("photos"):
            self.mediaReady.emit(kind, [])
            self.message.emit("Activá Fotos y vídeos en Ajustes → Permisos.")
            return
        photos = kind == "image"
        types = QStandardPaths.StandardLocation
        base, extensions = {"image": (types.PicturesLocation, PICTURES),
                            "audio": (types.MusicLocation, AUDIO),
                            "video": (types.MoviesLocation, VIDEOS)}[kind]
        base = location(base)
        request = self._requests.get(kind, 0) + 1
        self._requests[kind] = request

        def work():
            items = []
            for root, dirs, files in (() if self.isolated else os.walk(base)):
                dirs[:] = [name for name in dirs if not name.startswith(".")]
                for name in files:
                    if request != self._requests[kind]:
                        return
                    path = Path(root, name)
                    if name.startswith(".") or path.suffix.lower() not in extensions:
                        continue
                    try:
                        if not path.is_symlink() and path.is_file():
                            items.append(entry(path))
                    except OSError:
                        continue
            if photos:
                items.sort(key=lambda item: -item["modified"])
                bundled = [ROOT / "wallpaper.jpg", ROOT / "assets/wallpapers/lago.jpg"]
            elif kind == "video":
                items.sort(key=lambda item: -item["modified"])
                bundled = []
            else:
                items.sort(key=lambda item: item["title"].casefold())
                bundled = sorted((ROOT / "assets/music").glob("*.mp3"))
            for path in bundled:
                if path.is_file():
                    items.append(dict(entry(path), bundled=True))
            if request == self._requests[kind]:
                self.mediaReady.emit(kind, items)

        enqueue(work)
