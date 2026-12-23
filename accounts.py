"""Cliente de las cuentas de Linux (tools/accounts.py). Sin el servicio, BeyondOS sigue como antes."""
import json
import os
import socket
import time
from pathlib import Path

from PyQt6.QtCore import QObject, pyqtProperty, pyqtSignal, pyqtSlot

from threads import enqueue

SOCKET = "/run/beyondos-accounts.sock"


def ask(request):
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(30)
        connection.connect(SOCKET)
        connection.sendall((json.dumps(request) + "\n").encode())
        return json.loads(connection.makefile("rb").readline())


class Accounts(QObject):
    changed = pyqtSignal()
    # operación, salió bien, mensaje
    finished = pyqtSignal(str, bool, str)

    def __init__(self):
        super().__init__()
        self._users, self._me = [], ""
        # Hasta saberlo, se asume protegida: nunca abrir de más.
        self._secured = True
        self._busy = False
        self.refresh()

    @pyqtProperty(bool, constant=True)
    def available(self):
        return os.path.exists(SOCKET)

    @pyqtProperty("QVariantList", notify=changed)
    def users(self):
        return self._users

    @pyqtProperty(str, notify=changed)
    def me(self):
        return self._me

    @pyqtProperty(bool, notify=changed)
    def secured(self):
        return self._secured

    def _load(self):
        data = ask({"op": "list"})
        if data.get("ok"):
            self._users, self._me = data["users"], data["me"]
            self._secured = any(u["name"] == self._me and u["password"] for u in self._users)
            self.changed.emit()

    @pyqtSlot()
    def refresh(self):
        if self.available:
            enqueue(self._load, pool="network")

    def _send(self, request):
        if self._busy or not self.available:
            return
        self._busy = True

        def work():
            op = request["op"]
            try:
                data = ask(request)
                ok, message = bool(data.get("ok")), data.get("error", "")
                if ok and data.get("switch"):
                    op = "switch"
                elif ok and op != "login":
                    self._load()
            except (OSError, ValueError):
                ok, message = False, "No se pudo completar."
            self._busy = False
            self.finished.emit(op, ok, message)
        enqueue(work, pool="network")

    @pyqtSlot(str, str)
    def login(self, name, password):
        self._send({"op": "login", "name": name, "password": password})

    @pyqtSlot(str, str, str)
    def create(self, name, password, own):
        self._send({"op": "create", "name": name, "password": password, "own": own})

    @pyqtSlot(str, str)
    def setPassword(self, own, password):
        self._send({"op": "password", "password": password, "own": own})

    @pyqtSlot(str, str)
    def remove(self, name, own):
        self._send({"op": "delete", "name": name, "own": own})

    @pyqtSlot(result=bool)
    def startUnlocked(self):
        """Tras cambiar de usuario, la sesión nueva entra sin pedir la contraseña otra vez."""
        if not hasattr(os, "getuid"):
            return False
        token = Path(f"/run/beyondos/unlock-{os.getuid()}")
        try:
            fresh = time.time() - token.stat().st_mtime < 60
            token.unlink()
            return fresh
        except OSError:
            return False
