"""Importación por selección explícita con Google Photos Picker y OAuth de escritorio."""
import base64
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import tempfile
import threading
import time
import urllib.parse
import urllib.request
import zipfile
from http.server import BaseHTTPRequestHandler, HTTPServer

from PyQt6.QtCore import QObject, QStandardPaths, pyqtSignal, pyqtSlot

from threads import enqueue
from library import location, PICTURES, VIDEOS

PICKER = "https://photospicker.googleapis.com/v1/"
CALLBACK = "http://127.0.0.1:6081"
SCOPE = "https://www.googleapis.com/auth/photospicker.mediaitems.readonly"


def client_config():
    file = Path(os.getenv("BEYOND_GOOGLE_CLIENT", "~/.config/BeyondOS/google-client.json")).expanduser()
    try:
        config = json.loads(file.read_text())["installed"]
        return {"client_id": config["client_id"], "client_secret": config["client_secret"]}
    except (OSError, KeyError, TypeError, ValueError):
        return None


def api(token, path, method="GET"):
    data = b"{}" if method == "POST" else None
    request = urllib.request.Request(PICKER + path, data, method=method, headers={
        "Authorization": "Bearer " + token, "Content-Type": "application/json",
    })
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.loads(response.read() or b"{}")


def destination(filename, key, video):
    folder = location(QStandardPaths.StandardLocation.MoviesLocation if video
                      else QStandardPaths.StandardLocation.PicturesLocation) / "Google Fotos"
    folder.mkdir(parents=True, exist_ok=True)
    filename = Path(filename or "Google Fotos")
    key = hashlib.sha256(key.encode()).hexdigest()[:12]
    extension = filename.suffix.lower()
    if extension not in (VIDEOS if video else PICTURES):
        extension = ".mp4" if video else ".jpg"
    name = filename.stem.strip(". ").encode()[:192].decode(errors="ignore") or "Google Fotos"
    return folder / f"{name} ({key}){extension}"


def save_stream(source, target, cancelled):
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False, prefix=".import-") as pending:
        try:
            while chunk := source.read(256 * 1024):
                if cancelled.is_set():
                    raise InterruptedError
                pending.write(chunk)
            if cancelled.is_set() or not pending.tell():
                raise InterruptedError
            pending.flush()
            os.link(pending.name, target)
        finally:
            Path(pending.name).unlink(missing_ok=True)
    return True


def download(item, token, cancelled):
    media = item["mediaFile"]
    video = item["type"] == "VIDEO"
    url = media["baseUrl"]
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or not (parsed.hostname or "").endswith(".googleusercontent.com"):
        raise ValueError("Origen de imagen no admitido")
    target = destination(media.get("filename"), item["id"], video)
    if target.exists():
        return False
    request = urllib.request.Request(url + ("=dv" if video else "=d"))
    request.add_unredirected_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(request, timeout=40) as response:
        return save_stream(response, target, cancelled)


class GooglePhotos(QObject):
    status = pyqtSignal(str)
    finished = pyqtSignal(str)
    openBrowser = pyqtSignal(str)

    def __init__(self):
        super().__init__()
        self._cancelled = threading.Event()
        self._worker = None

    @pyqtSlot(result=bool)
    def configured(self):
        return bool(client_config())

    @pyqtSlot()
    def stop(self):
        self._cancelled.set()

    @pyqtSlot(result=bool)
    def hasArchive(self):
        return Path("/run/google-takeout.zip").is_file()

    @pyqtSlot(str)
    def importZip(self, name):
        if self._worker and self._worker.is_alive():
            return
        path = Path(name or "/run/google-takeout.zip").resolve()
        if path.suffix.lower() != ".zip" or not (path.is_relative_to(Path.home().resolve()) or path == Path("/run/google-takeout.zip")):
            self.finished.emit("Elige un ZIP de Google Fotos en tu carpeta personal.")
            return
        self._cancelled.clear()
        self._worker = enqueue(self._takeout, path, pool="network")

    def _takeout(self, archive):
        count = 0
        try:
            # Never extract paths from a ZIP. Only stream recognized media into the user's library.
            with zipfile.ZipFile(archive) as pack:
                for member in pack.infolist():
                    if self._cancelled.is_set():
                        raise InterruptedError
                    name = Path(member.filename)
                    ext = name.suffix.lower()
                    if member.is_dir() or ext not in PICTURES | VIDEOS or not member.file_size:
                        continue
                    target = destination(name.name, f"{member.CRC}:{member.file_size}", ext in VIDEOS)
                    if target.exists():
                        continue
                    if member.file_size + 64 * 1024 ** 2 > shutil.disk_usage(target.parent).free:
                        raise OSError
                    self.status.emit(f"Leyendo ZIP · {count} archivos nuevos")
                    with pack.open(member) as source:
                        count += int(save_stream(source, target, self._cancelled))
            self.finished.emit(f"Importación completa · {count} archivos nuevos")
        except InterruptedError:
            self.finished.emit(f"Importación cancelada · {count} archivos nuevos")
        except Exception:
            self.finished.emit(f"Revisa el ZIP y el espacio disponible · {count} archivos nuevos")

    @pyqtSlot()
    def start(self):
        if self._worker and self._worker.is_alive():
            return
        client = client_config()
        if not client:
            self.finished.emit("Añade el cliente OAuth de escritorio de Google en la configuración de BeyondOS.")
            return
        self._cancelled.clear()
        self._worker = enqueue(self._import, client, pool="network")

    def _authorize(self, client):
        verifier = secrets.token_urlsafe(48)
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
        state = secrets.token_urlsafe()
        redirect = CALLBACK + "/callback"
        consent = "https://accounts.google.com/o/oauth2/v2/auth?" + urllib.parse.urlencode({
            "client_id": client["client_id"], "response_type": "code", "scope": SCOPE,
            "redirect_uri": redirect, "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
        })
        result = {}

        class Callback(BaseHTTPRequestHandler):
            timeout = 3

            def log_message(self, *args):
                pass  # keep OAuth codes out of access logs

            def do_GET(self):
                url = urllib.parse.urlsplit(self.path)
                if self.headers.get("Host") != "127.0.0.1:6081":
                    self.send_error(400)
                    return
                if url.path == "/":
                    self.send_response(302)
                    self.send_header("Cache-Control", "no-store")
                    self.send_header("Location", consent)
                    self.end_headers()
                    return
                query = urllib.parse.parse_qs(url.query)
                if url.path != "/callback" or not secrets.compare_digest(query.get("state", [""])[0], state):
                    self.send_error(400)
                    return
                result["code"] = query.get("code", [""])[0]
                self.send_response(200)
                self.send_header("Content-Type", "text/plain; charset=UTF-8")
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write("Ya puedes volver a BeyondOS.".encode())

        address = "0.0.0.0" if os.getenv("BEYOND_WEB") else "127.0.0.1"
        with HTTPServer((address, 6081), Callback) as server:
            server.timeout = 0.5
            deadline = time.monotonic() + 180
            self.status.emit("Autoriza el acceso en " + CALLBACK)
            self.openBrowser.emit(CALLBACK)
            while not result and not self._cancelled.is_set() and time.monotonic() < deadline:
                server.handle_request()
            if not result.get("code"):
                raise InterruptedError
            params = {**client, "code": result["code"], "code_verifier": verifier,
                      "grant_type": "authorization_code", "redirect_uri": redirect}
            with urllib.request.urlopen("https://oauth2.googleapis.com/token",
                                        urllib.parse.urlencode(params).encode(), timeout=20) as response:
                token = json.load(response)["access_token"]
            session = api(token, "sessions", "POST")
            # The browser follows a local redirect. No token is passed in the URL.
            if not session["pickerUri"].startswith("https://"):
                raise ValueError
            consent = session["pickerUri"]
            self.status.emit("Elige fotos o vídeos en " + CALLBACK)
            self.openBrowser.emit(CALLBACK)
            try:
                self._wait_for_picker(server, session, token)
            except Exception:
                self._cleanup(token, session["id"])
                raise
        return token, session["id"]

    def _wait_for_picker(self, server, session, token):
        timeout = session.get("pollingConfig", {}).get("timeoutIn", "300s")
        deadline = time.monotonic() + float(timeout.rstrip("s"))
        while not session.get("mediaItemsSet"):
            poll = session.get("pollingConfig", {})
            seconds = max(1, float(poll.get("pollInterval", "5s").rstrip("s")))
            until = time.monotonic() + seconds
            while time.monotonic() < until:
                if self._cancelled.is_set() or time.monotonic() > deadline:
                    raise InterruptedError
                server.handle_request()
            session = api(token, "sessions/" + session["id"])

    def _cleanup(self, token, session_id):
        try:
            api(token, "sessions/" + session_id, "DELETE")
        except (OSError, ValueError):
            pass

    def _import(self, client):
        count = 0
        try:
            token, session_id = self._authorize(client)
            try:
                query = {"sessionId": session_id, "pageSize": 50}
                while True:
                    items = api(token, "mediaItems?" + urllib.parse.urlencode(query))
                    for item in items.get("mediaItems", []):
                        if self._cancelled.is_set():
                            raise InterruptedError
                        self.status.emit(f"Importando · {count} archivos nuevos")
                        count += int(download(item, token, self._cancelled))
                    if not items.get("nextPageToken"):
                        break
                    query["pageToken"] = items["nextPageToken"]
            finally:
                self._cleanup(token, session_id)
            message = f"Importación completa · {count} archivos nuevos"
        except InterruptedError:
            message = f"Importación cancelada · {count} archivos nuevos"
        except Exception:
            message = f"No se pudo completar la importación · {count} archivos nuevos"
        self.finished.emit(message)
