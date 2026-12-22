"""Bluetooth, dual PipeWire output and the native KDE Connect bridge."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import threading

from PyQt6.QtCore import QObject, pyqtSignal, pyqtSlot

from threads import enqueue


def invoke(*args, timeout=9, optional=False):
    run = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout,
                         env={**os.environ, "LC_ALL": "C", "LANG": "C", "NO_COLOR": "1"})
    if run.returncode and not optional:
        raise OSError
    return re.sub(r"\x1b\[[0-9;]*[mK]", "", run.stdout).strip()


def devices(text):
    found = {}
    for line in text.splitlines():
        match = re.search(r"Device ([0-9A-Fa-f:]{17}) (.+)$", line)
        if match:
            found[match.group(1).upper()] = match.group(2).strip()
    return found


def companions(text):
    for line in text.splitlines():
        match = re.match(r"^\s*-\s+(.+):\s+([a-zA-Z0-9_-]+)\s+\(([^)]*)\)", line)
        if match:
            name, device, state = match.groups()
            yield {"name": name, "device": device, "paired": "paired" in state and "unpaired" not in state,
                   "available": "reachable" in state and "unreachable" not in state}


class DeviceLinks(QObject):
    radio = pyqtSignal("QVariantMap")
    computers = pyqtSignal("QVariantMap")
    message = pyqtSignal(str)

    def __init__(self, parent):
        super().__init__(parent)
        self._radio = threading.Lock()
        self._links = threading.Lock()
        self._combined = ""
        self._original = ""
        self._sinks = []
        self._known = {}

    @pyqtSlot(str, str)
    def bluetooth(self, action, address):
        enqueue(self._bluetooth, action, address, pool="network")

    def _bluetooth(self, action, address):
        with self._radio:
            try:
                if action == "scan":
                    invoke("bluetoothctl", "--timeout", "6", "scan", "on", timeout=10, optional=True)
                elif action in ("connect", "disconnect", "pair"):
                    if not re.fullmatch(r"(?:[\dA-F]{2}:){5}[\dA-F]{2}", address):
                        raise ValueError
                    if action == "pair":
                        invoke("bluetoothctl", "--timeout", "18", "pair", address, timeout=21)
                        action = "connect"
                    invoke("bluetoothctl", action, address, timeout=13)
                elif action == "dual":
                    self._set_dual(not self._combined)
                all_devices = devices(invoke("bluetoothctl", "devices"))
                linked = devices(invoke("bluetoothctl", "devices", "Paired", optional=True))
                active = devices(invoke("bluetoothctl", "devices", "Connected", optional=True))
                rows = [{"name": name, "address": addr, "connected": addr in active, "paired": addr in linked}
                        for addr, name in all_devices.items()]
                rows.sort(key=lambda item: (not item["connected"], not item["paired"], item["name"]))
                self._sinks = []
                if shutil.which("pactl"):
                    for line in invoke("pactl", "list", "short", "sinks", optional=True).splitlines():
                        parts = line.split()
                        if len(parts) > 1 and parts[1].startswith(("bluez_output.", "bluez_sink.")):
                            self._sinks.append(parts[1])
                self.radio.emit({"devices": rows, "outputs": len(self._sinks), "dual": bool(self._combined)})
            except (subprocess.SubprocessError, OSError, ValueError):
                self.radio.emit({"devices": [], "outputs": len(self._sinks), "dual": bool(self._combined),
                                 "error": "No se pudo completar la conexión. Revisa el adaptador y el dispositivo."})

    def _set_dual(self, enabled):
        if enabled:
            if len(self._sinks) < 2:
                raise ValueError
            self._original = invoke("pactl", "get-default-sink")
            key = "sinks" if "PipeWire" in invoke("pactl", "info") else "slaves"
            self._combined = invoke("pactl", "load-module", "module-combine-sink", "sink_name=beyond_dual",
                                    key + "=" + ",".join(self._sinks[:2]))
            destination = "beyond_dual"
        else:
            destination = self._original
        try:
            invoke("pactl", "set-default-sink", destination)
            for line in invoke("pactl", "list", "short", "sink-inputs", optional=True).splitlines():
                fields = line.split()
                # Only move application streams. Never feed a virtual sink back into itself.
                if len(fields) >= 3 and fields[2].isdigit():
                    invoke("pactl", "move-sink-input", fields[0], destination, optional=True)
        except (OSError, subprocess.TimeoutExpired):
            if enabled:
                invoke("pactl", "set-default-sink", self._original, optional=True)
                invoke("pactl", "unload-module", self._combined, optional=True)
                self._combined = ""
            raise
        finally:
            if not enabled and self._combined:
                invoke("pactl", "unload-module", self._combined, optional=True)
                self._combined = ""

    @pyqtSlot()
    def shutdown(self):
        def restore():
            with self._radio:
                if self._combined:
                    self._set_dual(False)
        enqueue(restore, pool="network")

    @pyqtSlot(str, str, str)
    def peer(self, action, device, path):
        enqueue(self._peer, action, device, path, pool="network")

    def _peer(self, action, device, path):
        with self._links:
            binary = shutil.which("kdeconnect-cli")
            if not binary:
                self.computers.emit({"items": [], "present": False,
                                     "status": "Instala KDE Connect en ambos equipos y conéctalos a la misma red."})
                return
            try:
                if action == "refresh":
                    invoke(binary, "--refresh", optional=True)
                elif device in self._known:
                    if action == "share" and self._known[device]["paired"]:
                        file = Path(path).resolve(strict=True)
                        if not file.is_relative_to(Path.home().resolve()) or not file.is_file():
                            raise ValueError
                        invoke(binary, "--device", device, "--share", str(file), timeout=30)
                        self.message.emit("Archivo entregado a KDE Connect.")
                    elif action in ("ping", "pair", "unpair"):
                        invoke(binary, "--device", device, "--" + action)
                        if action == "pair":
                            self.message.emit("Acepta el enlace en el otro equipo.")
                result = list(companions(invoke(binary, "--list-devices")))
                self._known = {item["device"]: item for item in result}
                self.computers.emit({"items": result, "present": True,
                                     "status": "" if result else "No se encontraron equipos en la red."})
            except (OSError, ValueError, subprocess.SubprocessError):
                self.computers.emit({"items": [], "present": True,
                                     "status": "Comprueba el servicio KDE Connect y la conexión de red."})
