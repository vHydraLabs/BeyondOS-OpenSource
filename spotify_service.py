"""Native Spotify client over the official Web API (Authorization Code + PKCE).

The user registers their own app at developer.spotify.com and pastes its Client ID;
no secret is needed. Redirect URI to register: http://127.0.0.1:8898/callback
Playback commands act on a Spotify Connect device and need Premium (Spotify rule).
Tokens live in a 0600 file under ~/.local/share/beyondos/spotify.
"""
import base64
import hashlib
import json
import os
import secrets
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QDesktopServices
from threads import enqueue

PORT = 8898
REDIRECT = "http://127.0.0.1:%d/callback" % PORT
SCOPES = ("user-read-playback-state user-modify-playback-state user-read-currently-playing "
          "playlist-read-private user-library-read")
API = "https://api.spotify.com/v1"
TOKEN = "https://accounts.spotify.com/api/token"
DONE = b"<html><body style='font-family:sans-serif;text-align:center;margin-top:20vh'>BeyondOS conectado a Spotify. Ya puedes cerrar esta pesta\xc3\xb1a.</body></html>"


def post_form(fields):
    body = urllib.parse.urlencode(fields).encode()
    request = urllib.request.Request(TOKEN, data=body, headers={"Content-Type": "application/x-www-form-urlencoded"})
    with urllib.request.urlopen(request, timeout=12) as response:
        return json.loads(response.read(65536))


class SpotifyService(QObject):
    changed = pyqtSignal()
    # token, decoded JSON (or null), error text
    result = pyqtSignal(int, "QVariant", str)
    message = pyqtSignal(str)

    def __init__(self, folder=None):
        super().__init__()
        self.folder = Path(folder) if folder else Path.home() / ".local/share/beyondos/spotify"
        self.sequence = 0
        self.access = ""
        self.expires = 0
        self.lock = threading.Lock()
        self.server = None
        self.state = {"client_id": "", "refresh": ""}
        try:
            stored = json.loads((self.folder / "session.json").read_text())
            self.state.update({k: str(stored.get(k, "")) for k in self.state})
        except (OSError, ValueError, AttributeError):
            pass

    def save(self):
        try:
            self.folder.mkdir(parents=True, exist_ok=True, mode=0o700)
            path = self.folder / "session.json"
            descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(descriptor, "w") as handle:
                json.dump(self.state, handle)
        except OSError:
            self.message.emit("No se pudo guardar la sesión de Spotify.")

    @pyqtProperty(str, notify=changed)
    def clientId(self):
        return self.state["client_id"]

    @pyqtProperty(bool, notify=changed)
    def connected(self):
        return bool(self.state["refresh"])

    @pyqtProperty(str, constant=True)
    def redirectUri(self):
        return REDIRECT

    @pyqtSlot(str)
    def setClientId(self, value):
        value = value.strip()
        if value == self.state["client_id"] or not all(c in "0123456789abcdef" for c in value.lower()) or len(value) > 64:
            return
        self.state.update({"client_id": value, "refresh": ""})
        self.access = ""
        self.save()
        self.changed.emit()

    @pyqtSlot()
    def forget(self):
        self.state.update({"client_id": "", "refresh": ""})
        self.access = ""
        self.save()
        self.changed.emit()

    @pyqtSlot()
    def logout(self):
        self.state["refresh"] = ""
        self.access = ""
        self.save()
        self.changed.emit()

    @pyqtSlot()
    def login(self):
        if not self.state["client_id"] or self.server:
            return
        verifier = secrets.token_urlsafe(64)
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
        state = secrets.token_urlsafe(16)
        service = self

        class Callback(BaseHTTPRequestHandler):
            def do_GET(self):
                query = urllib.parse.urlparse(self.path)
                if query.path != "/callback":
                    self.send_error(404)
                    return
                values = urllib.parse.parse_qs(query.query)
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.end_headers()
                self.wfile.write(DONE)
                if values.get("state") == [state] and values.get("code"):
                    service.code = values["code"][0]

            def log_message(self, *args):
                pass

        try:
            self.server = HTTPServer(("127.0.0.1", PORT), Callback)
        except OSError:
            self.message.emit("El puerto %d está ocupado. Cierra otro inicio de sesión de Spotify." % PORT)
            return
        self.code = ""
        server = self.server
        server.timeout = 1

        def wait():
            deadline = time.monotonic() + 180
            while time.monotonic() < deadline and not self.code:
                server.handle_request()
            server.server_close()
            self.server = None
            if not self.code:
                self.message.emit("Spotify no confirmó el inicio de sesión.")
                return
            try:
                data = post_form({"grant_type": "authorization_code", "code": self.code, "redirect_uri": REDIRECT,
                                  "client_id": self.state["client_id"], "code_verifier": verifier})
                self.adopt(data)
            except (OSError, ValueError):
                self.message.emit("Spotify rechazó el código. Revisa el Client ID y la URI de redirección.")
        enqueue(wait, pool="network")
        QDesktopServices.openUrl(QUrl("https://accounts.spotify.com/authorize?" + urllib.parse.urlencode({
            "client_id": self.state["client_id"], "response_type": "code", "redirect_uri": REDIRECT,
            "scope": SCOPES, "state": state, "code_challenge_method": "S256", "code_challenge": challenge})))

    def adopt(self, data):
        with self.lock:
            self.access = data["access_token"]
            self.expires = time.monotonic() + int(data.get("expires_in", 3600)) - 30
            if data.get("refresh_token"):
                self.state["refresh"] = data["refresh_token"]
        self.save()
        self.changed.emit()

    def bearer(self):
        with self.lock:
            if self.access and time.monotonic() < self.expires:
                return self.access
            refresh = self.state["refresh"]
        if not refresh:
            raise PermissionError
        try:
            self.adopt(post_form({"grant_type": "refresh_token", "refresh_token": refresh,
                                  "client_id": self.state["client_id"]}))
        except urllib.error.HTTPError as error:
            if error.code in (400, 401):
                self.logout()
                raise PermissionError
            raise
        return self.access

    @pyqtSlot(str, str, str, result=int)
    def api(self, method, path, body):
        """method GET|PUT|POST, path like /me/player, body JSON text or ''."""
        self.sequence += 1
        token = self.sequence
        if method not in ("GET", "PUT", "POST") or not path.startswith("/"):
            return token

        def work():
            value, error = None, ""
            try:
                data = body.encode() if body else None
                request = urllib.request.Request(API + path, data=data, method=method, headers={
                    "Authorization": "Bearer " + self.bearer(), "Content-Type": "application/json"})
                with urllib.request.urlopen(request, timeout=12) as response:
                    raw = response.read(2 * 1024 * 1024)
                value = json.loads(raw) if raw else {}
            except PermissionError:
                error = "Conecta tu cuenta de Spotify."
            except urllib.error.HTTPError as failure:
                error = {403: "Spotify exige Premium para controlar la reproducción.",
                         404: "No hay un dispositivo activo. Abre Spotify en un dispositivo.",
                         429: "Spotify pide esperar un momento."}.get(failure.code, "Spotify respondió %d." % failure.code)
            except (OSError, ValueError):
                error = "No se pudo conectar con Spotify."
            self.result.emit(token, value, error)
        enqueue(work, pool="network")
        return token
