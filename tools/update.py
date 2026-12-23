#!/usr/bin/python3
"""Instala la beta N. Corre como root vía beyondos-update@N.service; solo recibe el número."""
import hashlib
import json
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request
from pathlib import Path

BASE = "https://github.com/vHydraLabs/BeyondOS-OpenSource/releases/download"
APP = Path("/opt/beyondos")


def download(url, target):
    request = urllib.request.Request(url, headers={"User-Agent": "BeyondOS"})
    with urllib.request.urlopen(request, timeout=60) as response, open(target, "wb") as out:
        shutil.copyfileobj(response, out)


def service(prop):
    return subprocess.run(["systemctl", "show", "-p", prop, "--value", "beyondos"],
                          capture_output=True, text=True).stdout.strip()


def main():
    build = int(sys.argv[1])
    arch = {"aarch64": "arm64", "x86_64": "x64"}[platform.machine()]
    try:
        current = int(json.loads((APP / "build.json").read_text())["build"])
    except (OSError, ValueError, KeyError):
        current = 0
    if build <= current:
        sys.exit("No es más nueva que la instalada")
    name = f"beyondos-update-{arch}.tar.gz"
    new, old = APP.with_name("beyondos.new"), APP.with_name("beyondos.prev")
    with tempfile.TemporaryDirectory() as tmp:
        package, source = Path(tmp, name), Path(tmp, "source")
        download(f"{BASE}/beta-{build}/{name}", package)
        download(f"{BASE}/beta-{build}/{name}.sha256", Path(tmp, "sum"))
        if hashlib.sha256(package.read_bytes()).hexdigest() != Path(tmp, "sum").read_text().split()[0]:
            sys.exit("La descarga está dañada")
        with tarfile.open(package) as archive:
            archive.extractall(source, filter="data")
        shutil.rmtree(new, ignore_errors=True)
        new.mkdir()
        for folder in ("assets", "BeyondUI", "apps", "desktop"):
            shutil.copytree(source / folder, new / folder)
        for item in [*source.glob("*.py"), *source.glob("*.qml"), source / "wallpaper.jpg"]:
            shutil.copy(item, new)
        subprocess.run(["sh", str(source / "bake.sh"), str(new)], check=True)
        (new / "build.json").write_text(json.dumps({"build": build}))
        subprocess.run(["chmod", "-R", "a+rX", str(new)], check=True)
        shutil.copytree(source / "tools", new / "tools")
    shutil.rmtree(old, ignore_errors=True)
    APP.rename(old)
    new.rename(APP)
    subprocess.run(["sh", str(APP / "tools/system.sh")], check=True)
    subprocess.run(["systemctl", "restart", "beyondos"])
    restarts = service("NRestarts")
    time.sleep(30)
    if service("ActiveState") != "active" or service("NRestarts") != restarts:
        # La beta no arranca: vuelve a la anterior.
        shutil.rmtree(APP)
        old.rename(APP)
        subprocess.run(["systemctl", "restart", "beyondos"])
        sys.exit("La beta no arrancó; se restauró la versión anterior")


if __name__ == "__main__":
    main()
