"""Actualizaciones beta: busca el último paquete compilado para esta arquitectura y pide instalarlo."""
import json
import platform
import subprocess
import sys
import urllib.request
from pathlib import Path

from PyQt6.QtCore import QObject, pyqtSignal, pyqtSlot

from threads import enqueue

API = "https://api.github.com/repos/vHydraLabs/BeyondOS-OpenSource/releases?per_page=30"
ARCH = {"aarch64": "arm64", "arm64": "arm64", "x86_64": "x64", "amd64": "x64"}.get(platform.machine().lower(), "")
HELPER = Path("/usr/local/sbin/beyondos-update")


def installed_build():
    try:
        return int(json.loads(Path(__file__).with_name("build.json").read_text())["build"])
    except (OSError, ValueError, KeyError, TypeError):
        return 0


def latest_build(releases, arch):
    """Mayor número beta-N que trae paquete (y suma) para esta arquitectura."""
    wanted = {f"beyondos-update-{arch}.tar.gz", f"beyondos-update-{arch}.tar.gz.sha256"}
    builds = [0]
    for release in releases:
        tag = release.get("tag_name", "")
        if release.get("draft") or not (tag.startswith("beta-") and tag[5:].isdigit()):
            continue
        if wanted <= {asset.get("name") for asset in release.get("assets", [])}:
            builds.append(int(tag[5:]))
    return max(builds)


class Updates(QObject):
    # estado, build disponible; estados: checking, available, current, error, installing, failed
    changed = pyqtSignal(str, int)

    def __init__(self):
        super().__init__()
        self._latest = 0
        self._busy = False

    @pyqtSlot(result=int)
    def current(self):
        return installed_build()

    @pyqtSlot(result=str)
    def arch(self):
        return ARCH

    @pyqtSlot(result=bool)
    def canInstall(self):
        return sys.platform.startswith("linux") and HELPER.exists()

    @pyqtSlot()
    def check(self):
        if self._busy:
            return
        self._busy = True
        self.changed.emit("checking", 0)

        def work():
            try:
                request = urllib.request.Request(API, headers={"User-Agent": "BeyondOS",
                                                               "Accept": "application/vnd.github+json"})
                with urllib.request.urlopen(request, timeout=15) as response:
                    self._latest = latest_build(json.load(response), ARCH)
                state = "available" if self._latest > installed_build() else "current"
            except (OSError, ValueError, AttributeError, TypeError):
                self._latest, state = 0, "error"
            self._busy = False
            self.changed.emit(state, self._latest)
        enqueue(work, pool="network")

    @pyqtSlot()
    def install(self):
        build = self._latest
        if self._busy or build <= installed_build() or not self.canInstall():
            return
        self._busy = True
        self.changed.emit("installing", build)

        def work():
            # El servicio root descarga y verifica por su cuenta; al terminar reinicia BeyondOS.
            try:
                ok = subprocess.run(["systemctl", "start", f"beyondos-update@{build}.service"],
                                    capture_output=True, timeout=900).returncode == 0
            except (OSError, subprocess.TimeoutExpired):
                ok = False
            self._busy = False
            if not ok:
                self.changed.emit("failed", build)
        enqueue(work, pool="network")
