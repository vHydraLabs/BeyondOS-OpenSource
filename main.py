#!/usr/bin/env python3
"""BeyondOS: aplicaciones, red, batería, clima y energía."""
import configparser
import fnmatch
from functools import lru_cache
import glob
import http.client
import json
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request
from pathlib import Path
from PyQt6 import sip
from PyQt6.QtCore import QFileSystemWatcher, QTimer, Qt, QObject, QUrl, QSize, QSysInfo, qVersion, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QColor, QGuiApplication, QIcon, QImage, QImageReader, QPainter
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickImageProvider, QQuickWindow
from camera import CameraStream
from connections import DeviceLinks
from device import Device
from google_photos import GooglePhotos
from library import Library
from work import Work
from whatsapp_service import WhatsAppService
from tiktok_service import TikTokService
from accounts import Accounts
from updates import Updates
from social_service import SocialService
from spotify_service import SpotifyService
from threads import drain, enqueue

SOCKET = "beyondos-0"
# Entradas de sistema que solo ensucian el menú. No se desinstalan.
CLUTTER = ("org.codeberg.dnkl.foot-server", "org.codeberg.dnkl.footclient", "org.xfce.mousepad-settings",
    "pcmanfm-desktop-pref", "python3*", "org.gnome.epiphany", "org.kde.kdeconnect*", "avahi-discover",
    "bssh", "bvnc", "qv4l2", "qvidcap", "htop", "vim", "lstopo", "nm-connection-editor", "software-properties*")
APP_NAMES = {"org.codeberg.dnkl.foot": "Terminal", "lxterminal": "Terminal"}
NATIVE_EQUIVALENTS = {
    "org.gnome.calculator", "org.gnome.texteditor", "org.gnome.nautilus",
    "org.gnome.clocks", "org.gnome.weather", "org.gnome.music", "org.gnome.photos",
    "org.gnome.loupe", "org.gnome.eog", "org.gnome.snapshot", "org.gnome.cheese",
    "org.gnome.calendar", "org.gnome.settings", "gnome-control-center",
    "gnome-calculator", "gnome-text-editor", "nautilus", "org.gnome.gedit",
}

ASSETS = Path(__file__).resolve().with_name("assets")
APPS = [(r"\b(browser|epiphany|web)\b", "browser"), (r"\bcalc", "calc"), (r"\b(files?|folders?|nautilus)\b", "files"),
        (r"\b(settings?|preferences)\b", "settings"), (r"\b(music|audio player)\b", "music"), (r"\b(text|editor)\b", "editor"),
        (r"\bcamera\b", "camera"), (r"\b(photos?|image viewer)\b", "photos"), (r"\bmail\b", "mail"),
        (r"\b(clock|alarm)\b", "clock"), (r"\b(terminal|console)\b", "terminal")]

@lru_cache(maxsize=256)
def glyph(name, size, color="white"):
    """SVG de Phosphor rasterizado al tamaño pedido y teñido."""
    reader = QImageReader(str(ASSETS / "icons" / (name + ".svg")))
    reader.setScaledSize(QSize(size, size))
    pix = reader.read().convertToFormat(QImage.Format.Format_ARGB32_Premultiplied)
    if pix.isNull():
        return None
    p = QPainter(pix)
    p.setCompositionMode(QPainter.CompositionMode.CompositionMode_SourceIn)
    p.fillRect(pix.rect(), QColor(color))
    p.end()
    return pix

class Icons(QQuickImageProvider):
    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)

    def requestImage(self, name, requested):
        if name.startswith("shadow:"):
            _, w, h, rad = name.split(":")
            w, h, rad = int(w), int(h), int(rad)
            shadow = QImage(w + 32, h + 32, QImage.Format.Format_ARGB32_Premultiplied)
            shadow.fill(0)
            p = QPainter(shadow)
            p.setRenderHint(QPainter.RenderHint.Antialiasing)
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(QColor(0, 0, 20, 6))
            for i in range(14):
                p.drawRoundedRect(16 - i, 22 - i, w + 2 * i, h + 2 * i, rad + i, rad + i)
            p.end()
            return shadow, shadow.size()
        if name.startswith("glyph:"):
            symbol, _, color = name[6:].partition(":")
            img = glyph(symbol, max(24, requested.width()), "#" + color if color else "white")
            if img is None:
                img = glyph("file", 48)
            return img, img.size()
        app = next((a for a in APPS if re.search(a[0], name.lower())), None)
        if app:  # arte original del tema Colloid, sin retoques
            img = QImage(str(ASSETS / "apps" / (app[1] + ".png")))
        else:
            icon = QIcon(name) if name.startswith("/") else QIcon.fromTheme(name)
            if icon.isNull():
                icon = QIcon.fromTheme("application-x-executable")
            img = icon.pixmap(QSize(216, 216)).toImage()
        return img, img.size()

class Tiles(QQuickImageProvider):
    """Tiles de OpenStreetMap con User-Agent propio y caché en disco (política de uso de OSM)."""
    cache = Path(tempfile.gettempdir()) / "beyondos-tiles"

    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)

    def requestImage(self, name, requested):
        z, x, y = (int(v) for v in name.split("/")[:3])
        path = self.cache / str(z) / str(x) / f"{y}.png"
        img = QImage(str(path)) if path.exists() else QImage()
        if img.isNull():
            try:
                req = urllib.request.Request(f"https://tile.openstreetmap.org/{z}/{x}/{y}.png",
                                             headers={"User-Agent": "BeyondOS-Maps/1.0 (personal launcher)"})
                with urllib.request.urlopen(req, timeout=10) as r:
                    data = r.read()
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
                img = QImage.fromData(data)
            except Exception:
                img = QImage(256, 256, QImage.Format.Format_ARGB32)
                img.fill(QColor("#dfe3e8"))
        return img, img.size()

def run_quiet(command):
    try:
        r = subprocess.run(command, capture_output=True, text=True, timeout=30)
        return r.returncode == 0, r.stdout
    except (OSError, subprocess.TimeoutExpired):
        return False, ""

def nmcli(*args, secret=None):
    try:
        r = subprocess.run(["nmcli", *(["--ask"] if secret is not None else []), *args], input=secret,
                           capture_output=True, text=True,
                           timeout=45, env={**os.environ, "LC_ALL": "C.UTF-8"})
        return r.returncode == 0, r.stdout if r.returncode == 0 else r.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return False, str(e)

class Backend(QObject):
    @pyqtSlot(str)
    def copyText(self, text):
        QGuiApplication.clipboard().setText(text)

    _launched = pyqtSignal(object)
    appsReady = pyqtSignal("QVariantList")
    usageReady = pyqtSignal("QVariantMap")
    batteryReady = pyqtSignal(str)
    networks = pyqtSignal("QVariantList")
    weather = pyqtSignal("QVariantMap")
    weatherFailed = pyqtSignal(str)
    statusChanged = pyqtSignal("QVariantMap")
    message = pyqtSignal(str)

    def __init__(self):
        super().__init__()
        self.links = DeviceLinks(self)
        self.links.message.connect(self.message)
        QGuiApplication.instance().aboutToQuit.connect(self.links.shutdown)
        self._weather_request = 0
        self._status_request = 0
        self._radio_lock = threading.Lock()
        self._children = []
        self._cpu_samples = {}
        self._cpu_lock = threading.Lock()
        self._last_cpu_warning = 0
        self._launched.connect(self._children.append)
        self._reap = QTimer(self)
        self._reap.setInterval(5000)
        self._reap.timeout.connect(self._collect)
        self._reap.start()
        QGuiApplication.instance().aboutToQuit.connect(self._cancel_requests)

    def _collect(self):
        self._children[:] = [p for p in self._children if p.poll() is None]
        if self._children and sys.platform.startswith("linux"):
            enqueue(self._watch_processes, [p.pid for p in self._children])
        elif self._cpu_samples:
            with self._cpu_lock:
                self._cpu_samples = {}

    def _watch_processes(self, pids):
        # Read only the external applications started by this session.
        now = time.monotonic()
        hz = os.sysconf("SC_CLK_TCK")
        fresh = {}
        samples = self._cpu_samples
        for pid in pids:
            try:
                fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
                used = (int(fields[11]) + int(fields[12])) / hz
                identity = (pid, fields[19])
            except (OSError, ValueError, IndexError):
                continue
            previous, at, consecutive = samples.get(identity, (used, now, 0))
            busy = now > at and (used - previous) / (now - at) > 0.85
            fresh[identity] = (used, now, consecutive + 1 if busy else 0)
            if busy and consecutive >= 2 and now - self._last_cpu_warning > 120:
                self._last_cpu_warning = now
                self.message.emit("Una aplicación externa mantiene un consumo alto de CPU.")
        with self._cpu_lock:
            self._cpu_samples = fresh

    def _cancel_requests(self):
        self._weather_request += 1
        self._status_request += 1

    @pyqtSlot()
    def refreshApps(self):
        enqueue(lambda: self.appsReady.emit(self.apps()))

    def apps(self):
        found = {}
        if not sys.platform.startswith("linux"):
            return []
        dirs = ["/usr/share/applications", "/var/lib/snapd/desktop/applications",
                str(Path.home() / ".local/share/applications"),
                "/var/lib/flatpak/exports/share/applications",
                str(Path.home() / ".local/share/flatpak/exports/share/applications")]
        # Lo que instalan los programas de Windows queda en subcarpetas.
        wine = glob.glob(str(Path.home() / ".local/share/applications/wine") + "/**/*.desktop", recursive=True)
        for d in dirs:
            for path in glob.glob(d + "/*.desktop") + (wine if d == str(Path.home() / ".local/share/applications") else []):
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                try:
                    cp.read(path, encoding="utf-8")
                    e = cp["Desktop Entry"]
                except (configparser.Error, KeyError, UnicodeError):
                    continue
                hidden = any(e.get(k, "false") == "true" for k in ("NoDisplay", "Hidden", "Terminal"))
                if hidden or e.get("Type") != "Application" or not e.get("Exec"):
                    continue
                key = Path(path).stem
                if any(fnmatch.fnmatchcase(key.lower(), pattern) for pattern in CLUTTER):
                    continue
                found[os.path.basename(path)] = {
                    "id": key, "native": key.lower() in NATIVE_EQUIVALENTS,
                    "name": APP_NAMES.get(key, e.get("Name[es]", e.get("Name", "App"))),
                    "game": "Game" in e.get("Categories", "").split(";"),
                    "icon": e.get("Icon", ""), "exec": e["Exec"],
                    "pin": e.get("X-BeyondOS-Pin") == "true", "start": e.get("X-BeyondOS-Start") != "false"}
        return sorted(found.values(), key=lambda a: a["name"].lower())

    storeScan = pyqtSignal("QVariantList")
    storeDone = pyqtSignal(str, bool, str)

    @pyqtSlot()
    def scanStore(self):
        """Report which official desktop clients (Flatpak) are installed."""
        def work():
            if not shutil.which("flatpak"):
                self.storeScan.emit([])
                return
            ok, out = run_quiet(["flatpak", "list", "--app", "--columns=application"])
            self.storeScan.emit(out.split() if ok else [])
        enqueue(work, pool="network")

    @pyqtSlot(str, bool)
    def storeInstall(self, app_id, remove):
        """Install or remove an official desktop client from Flathub (Linux only)."""
        if not re.fullmatch(r"[A-Za-z0-9_.-]{3,120}", app_id):
            return
        def work():
            if not shutil.which("flatpak"):
                self.storeDone.emit(app_id, False, "Instala flatpak para usar clientes de escritorio (solo Linux).")
                return
            command = ["flatpak", "uninstall", "-y", "--user", app_id] if remove else \
                ["flatpak", "install", "-y", "--user", "--noninteractive", "flathub", app_id]
            try:
                r = subprocess.run(command, capture_output=True, text=True, timeout=1500)
                ok, error = r.returncode == 0, r.stderr.strip().splitlines()[-1:] or [""]
            except (OSError, subprocess.TimeoutExpired) as e:
                ok, error = False, [str(e)]
            self.storeDone.emit(app_id, ok, "" if ok else error[0][:160])
            if ok:
                self.appsReady.emit(self.apps())
        enqueue(work, pool="network")

    @pyqtSlot(str)
    def browser(self, address):
        if address not in ("https://photos.google.com/", "http://127.0.0.1:6081"):
            return
        if shutil.which("epiphany"):
            self.launch("epiphany " + shlex.quote(address))
        elif address.startswith("https"):
            self.message.emit("Abre photos.google.com en el navegador para gestionar la copia en la nube.")

    @pyqtSlot(str)
    def launch(self, command):
        env = {**os.environ, "WAYLAND_DISPLAY": SOCKET, "QT_QPA_PLATFORM": "wayland",
               "GDK_BACKEND": "wayland", "MOZ_ENABLE_WAYLAND": "1"}
        env.pop("DISPLAY", None)
        def spawn():
            try:
                args = []
                for a in shlex.split(command):
                    a = re.sub(r"%(.)", lambda m: "%" if m.group(1) == "%" else "", a)
                    if a:
                        args.append(a)
                # Sin esto Firefox no recibe teclas en el compositor (tools/firefox-keyboard.c).
                shim = "/usr/local/lib/beyondos-firefox.so"
                if Path(args[0]).name == "firefox" and os.path.exists(shim):
                    env["LD_PRELOAD"] = shim
                process = subprocess.Popen(args, env=env, start_new_session=True, cwd=str(Path.home()))
                self._launched.emit(process)
            except (OSError, ValueError, IndexError):
                self.message.emit("No se pudo abrir la aplicación.")
        enqueue(spawn)

    def _scan(self):
        ok, out = nmcli("-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "dev", "wifi", "list", "--rescan", "yes")
        if not ok:
            self.networks.emit([])
            self.message.emit("Wi-Fi no disponible en este equipo.")
            return
        nets = {}
        for line in out.splitlines():
            parts = line.split(":", 3)
            if len(parts) < 4 or not parts[3] or not parts[1].isdigit():
                continue
            used, signal, security, ssid = parts
            ssid = ssid.replace("\\:", ":").replace("\\\\", "\\")
            net = {"ssid": ssid, "signal": int(signal or 0), "secure": security not in ("", "--"), "active": used == "*"}
            old = nets.get(ssid)
            if not old or (net["active"], net["signal"]) > (old["active"], old["signal"]):
                nets[ssid] = net
        self.networks.emit(sorted(nets.values(), key=lambda n: (not n["active"], -n["signal"])))

    @pyqtSlot()
    def scan(self):
        def scan_once():
            with self._radio_lock:
                self._scan()
        enqueue(scan_once, pool="network")

    @pyqtSlot(str, str)
    def connectWifi(self, ssid, password):
        def work():
            with self._radio_lock:
                # The password goes through stdin so it never shows up in `ps`.
                ok, _ = nmcli("dev", "wifi", "connect", ssid, secret=password + "\n" if password else None)
                self.message.emit(f"Conectado a {ssid}" if ok else f"No se pudo conectar a {ssid}.")
                self._scan()
        enqueue(work, pool="network")

    @pyqtSlot()
    def refreshBattery(self):
        enqueue(lambda: self.batteryReady.emit(self.battery()))

    def battery(self):
        for f in glob.glob("/sys/class/power_supply/*/capacity"):
            try:
                return Path(f).read_text().strip() + " %"
            except OSError:
                pass
        return ""

    @pyqtSlot(str, str)
    def fetchWeather(self, city, lang="es"):
        if "--profile" in sys.argv:
            self.weatherFailed.emit("")
            return
        self._weather_request += 1
        request = self._weather_request

        def work():
            try:
                location = urllib.parse.quote(city.strip(), safe="")
                with urllib.request.urlopen(f"https://wttr.in/{location}?format=j1&lang={lang}", timeout=12) as response:
                    data = json.load(response)
                now = data["current_condition"][0]
                area = data["nearest_area"][0]
                desc = (now.get("lang_" + lang) or now["weatherDesc"])[0]["value"].strip()
                days = [{"date": day["date"], "min": int(day["mintempC"]), "max": int(day["maxtempC"]),
                         "code": day["hourly"][len(day["hourly"]) // 2]["weatherCode"]}
                        for day in data["weather"]]
                night = False
                try:
                    clock = time.strptime(now["localObsDateTime"].split(" ", 1)[1].strip(), "%I:%M %p")
                    astro = data["weather"][0]["astronomy"][0]
                    rise = time.strptime(astro["sunrise"], "%I:%M %p")
                    sets = time.strptime(astro["sunset"], "%I:%M %p")
                    minute = lambda t: t.tm_hour * 60 + t.tm_min
                    night = not minute(rise) <= minute(clock) < minute(sets)
                except (KeyError, ValueError, IndexError):
                    night = not 6 <= time.localtime().tm_hour < 20
                result = {
                    "night": night, "city": area["areaName"][0]["value"], "query": city, "temp": int(now["temp_C"]),
                    "code": now["weatherCode"], "text": desc, "feels": int(now["FeelsLikeC"]),
                    "wind": now["windspeedKmph"], "winddir": now.get("winddirDegree", "270"), "humidity": now["humidity"], "uv": now["uvIndex"],
                    "days": days, "updated": int(time.time() * 1000),
                }
                if request == self._weather_request:
                    self.weather.emit(result)
            except (OSError, ValueError, KeyError, TypeError, IndexError, AttributeError, http.client.HTTPException, Exception):
                if request == self._weather_request:
                    self.weatherFailed.emit("No se pudo actualizar el clima. Revisa la ubicación y la conexión.")
        enqueue(work, pool="network")

    @pyqtSlot()
    def refreshUsage(self):
        enqueue(lambda: self.usageReady.emit(self.usage()))

    @staticmethod
    def _probe(*cmd, timeout=4):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                                  env={**os.environ, "LC_ALL": "C"}).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            return ""

    @staticmethod
    def _slurp(path):
        try:
            return Path(path).read_text(errors="replace").strip().strip("\0")
        except OSError:
            return ""

    def hardware(self):
        """Real device information. Linux first (/proc, /sys, os-release, lspci); macOS fallback for development."""
        info = {"cores": os.cpu_count() or 0, "kernel": platform.release(), "arch": platform.machine(),
                "host": platform.node(), "gpu": "", "vendor": "", "product": "", "distro": "", "uptime": 0, "bios": "",
                "threads": os.cpu_count() or 0, "cpuMhz": 0, "batteryHealth": "", "batteryCycles": 0, "ramTotal": 0}
        if sys.platform.startswith("linux"):
            cpu = ""
            for line in self._slurp("/proc/cpuinfo").splitlines():
                key = line.split(":", 1)[0].strip().lower()
                if not cpu and key in ("model name", "hardware", "cpu model", "processor") and ":" in line and not line.split(":", 1)[1].strip().isdigit():
                    cpu = line.split(":", 1)[1].strip()
                if key == "cpu mhz" and not info["cpuMhz"]:
                    try:
                        info["cpuMhz"] = int(float(line.split(":", 1)[1]))
                    except ValueError:
                        pass
            if not cpu:
                cpu = next((l.split(":", 1)[1].strip() for l in self._probe("lscpu").splitlines() if l.startswith("Model name")), "")
            cores = {l.split(":", 1)[0].strip(): l.split(":", 1)[1].strip() for l in self._probe("lscpu").splitlines() if ":" in l}
            try:
                info["cores"] = int(cores.get("Core(s) per socket", "0")) * int(cores.get("Socket(s)", "1")) or info["cores"]
            except ValueError:
                pass
            info["cpu"] = cpu
            release = {}
            for line in self._slurp("/etc/os-release").splitlines():
                if "=" in line:
                    k, v = line.split("=", 1)
                    release[k] = v.strip('"')
            info["distro"] = release.get("PRETTY_NAME") or release.get("NAME", "")
            for key in ("product_name", "product_version"):
                info["product" if key == "product_name" else "version"] = self._slurp(f"/sys/class/dmi/id/{key}")
            info["vendor"] = self._slurp("/sys/class/dmi/id/sys_vendor")
            info["bios"] = self._slurp("/sys/class/dmi/id/bios_version")
            tree = self._slurp("/proc/device-tree/model")
            if tree:
                info["product"] = tree
            gpu = ""
            for line in self._probe("lspci").splitlines():
                if re.search(r"VGA|3D controller|Display controller", line):
                    gpu = line.split(": ", 1)[-1]
                    gpu = re.sub(r"\s*\(rev [0-9a-f]+\)", "", gpu)
                    break
            info["gpu"] = gpu
            try:
                info["uptime"] = int(float(self._slurp("/proc/uptime").split()[0]))
            except (ValueError, IndexError):
                pass
            for supply in glob.glob("/sys/class/power_supply/BAT*") or glob.glob("/sys/class/power_supply/*"):
                full, design = self._slurp(supply + "/energy_full") or self._slurp(supply + "/charge_full"), \
                    self._slurp(supply + "/energy_full_design") or self._slurp(supply + "/charge_full_design")
                if full.isdigit() and design.isdigit() and int(design):
                    info["batteryHealth"] = f"{min(100, round(int(full) * 100 / int(design)))} %"
                cycles = self._slurp(supply + "/cycle_count")
                if cycles.isdigit():
                    info["batteryCycles"] = int(cycles)
                break
            mem = self._slurp("/proc/meminfo")
            for line in mem.splitlines():
                if line.startswith("MemTotal"):
                    info["ramTotal"] = int(line.split()[1]) / 1048576
        elif sys.platform == "darwin":
            info["cpu"] = self._probe("sysctl", "-n", "machdep.cpu.brand_string") or platform.processor()
            info["distro"] = "macOS " + platform.mac_ver()[0]
            info["product"] = self._probe("sysctl", "-n", "hw.model")
            info["vendor"] = "Apple"
            try:
                info["ramTotal"] = int(self._probe("sysctl", "-n", "hw.memsize")) / 2**30
                info["cores"] = int(self._probe("sysctl", "-n", "hw.physicalcpu")) or info["cores"]
            except ValueError:
                pass
            gpu = next((l.split(":", 1)[1].strip() for l in self._probe("system_profiler", "SPDisplaysDataType", timeout=8).splitlines()
                        if l.strip().startswith("Chipset Model")), "")
            info["gpu"] = gpu
            try:
                boot = self._probe("sysctl", "-n", "kern.boottime")
                info["uptime"] = int(time.time() - int(re.search(r"sec = (\d+)", boot).group(1)))
            except (AttributeError, ValueError):
                pass
        else:
            info["cpu"] = platform.processor() or platform.machine()
            info["distro"] = QSysInfo.prettyProductName()
        return info

    def usage(self):
        disk = shutil.disk_usage(Path.home())
        cached = getattr(self, "_hw", None)
        if not cached or time.time() - cached[0] > 60:
            cached = self._hw = (time.time(), self.hardware())
        info = dict(cached[1])
        if info.get("uptime"):
            info["uptime"] += int(time.time() - cached[0])
        try:
            mem = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
            ram = 1 - int(mem["MemAvailable"].split()[0]) / int(mem["MemTotal"].split()[0])
        except (OSError, KeyError, ValueError, ZeroDivisionError):
            ram = 0
        total = info.get("ramTotal", 0)
        model = (" ".join(x for x in (info["vendor"], info["product"], info.get("version", "")) if x and x != "Default string").strip()
                 or info["host"] or platform.machine())
        return {**info, "disk": disk.used / disk.total, "capacity": disk.total / 2**30, "space": disk.free / 2**30,
                "ram": ram, "total": total, "model": model, "os": info["distro"] or QSysInfo.prettyProductName(), "qt": qVersion()}

    @pyqtSlot()
    def refreshStatus(self):
        if not sys.platform.startswith("linux"):
            return
        self._status_request += 1
        request = self._status_request

        def out(*cmd):
            try:
                return subprocess.run(cmd, capture_output=True, text=True, timeout=3,
                                      env={**os.environ, "LC_ALL": "C.UTF-8"}).stdout.strip()
            except (OSError, subprocess.TimeoutExpired):
                return ""

        def work():
            radio = out("nmcli", "radio", "wifi")
            bluetooth = out("bluetoothctl", "show")
            volume = re.search(r"Volume:\s*([\d.]+)", out("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"))
            power = out("powerprofilesctl", "get")
            status = {"wifi": radio == "enabled", "hasWifi": bool(radio),
                      "bluetooth": "Powered: yes" in bluetooth, "hasBluetooth": "Powered:" in bluetooth,
                      "saver": power == "power-saver", "hasPower": bool(power), "hasVolume": bool(volume),
                      "hasLight": False,
                      "charging": any(self._slurp(p) == "Charging" for p in glob.glob("/sys/class/power_supply/*/status"))}
            if volume:
                status["volume"] = min(1, float(volume.group(1)))
            for directory in Path("/sys/class/backlight").glob("*"):
                try:
                    top = int((directory / "max_brightness").read_text())
                    status["light"] = int((directory / "brightness").read_text()) / top
                    status["hasLight"] = True
                    break
                except (OSError, ValueError, ZeroDivisionError):
                    continue
            if request == self._status_request:
                self.statusChanged.emit(status)
        enqueue(work, pool="network")

    def _run(self, *cmd, refresh=False):
        def work():
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
                if r.returncode:
                    self.message.emit("No se pudo aplicar el cambio en este equipo.")
            except (OSError, subprocess.TimeoutExpired):
                self.message.emit("No disponible en este equipo")
            if refresh:
                self.refreshStatus()
        enqueue(work, pool="network")

    @pyqtSlot(str, bool)
    def toggle(self, name, on):
        state = "on" if on else "off"
        if name == "wifi":
            self._run("nmcli", "radio", "wifi", state, refresh=True)
        elif name == "bluetooth":
            self._run("bluetoothctl", "power", state, refresh=True)
        elif name == "saver":
            self._run("powerprofilesctl", "set", "power-saver" if on else "balanced", refresh=True)

    @pyqtSlot(float)
    def volume(self, v):
        v = min(1, max(0, v))
        self._run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{v:.2f}", refresh=True)

    @pyqtSlot(float)
    def brightness(self, v):
        v = min(1.0, max(0.0, v))
        if sys.platform.startswith("linux"):
            enqueue(self._set_light, v)

    def _set_light(self, v):
        for d in glob.glob("/sys/class/backlight/*"):
            try:
                top = int(Path(d, "max_brightness").read_text())
            except (OSError, ValueError):
                continue
            self._run("busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                      "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight",
                      os.path.basename(d), str(max(1, int(top * v))))

    @pyqtSlot()
    def suspend(self):
        if sys.platform.startswith("linux"):
            self._run("systemctl", "suspend")

    @pyqtSlot()
    def powerOff(self):
        if sys.platform.startswith("linux"):
            self._run("systemctl", "poweroff")

def main():
    preview = sys.platform == "darwin"
    if not preview and not sys.platform.startswith("linux"):
        raise SystemExit("BeyondOS requiere Linux o la vista QML para Mac.")
    profiling = "--profile" in sys.argv
    os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
    os.environ.setdefault("OMP_NUM_THREADS", "2")
    os.environ.setdefault("OMP_WAIT_POLICY", "PASSIVE")
    os.environ.setdefault("QSG_RHI_BACKEND", "metal" if preview else "opengl")
    # Refracted text has no fixed alignment with the physical RGB subpixels.
    os.environ.setdefault("QSG_DISTANCEFIELD_ANTIALIASING", "gray")
    QGuiApplication.setApplicationName("BeyondOS")
    QGuiApplication.setApplicationVersion("0.1-dev")
    try:  # Optional: embedded web view for store apps that have no usable API.
        from PyQt6.QtWebEngineQuick import QtWebEngineQuick
        QGuiApplication.setAttribute(Qt.ApplicationAttribute.AA_ShareOpenGLContexts)
        QtWebEngineQuick.initialize()
    except ImportError:
        pass
    app = QGuiApplication(sys.argv)
    QIcon.setThemeSearchPaths(QIcon.themeSearchPaths() + ["/usr/share/icons"])
    QIcon.setFallbackSearchPaths(["/usr/share/pixmaps"])
    QIcon.setThemeName("Papirus")
    engine = QQmlApplicationEngine()
    backend = Backend()
    # Un acceso nuevo (por ejemplo de un programa de Windows) aparece sin reiniciar.
    if sys.platform.startswith("linux"):
        entries = Path.home() / ".local/share/applications"
        entries.mkdir(parents=True, exist_ok=True)
        watcher = QFileSystemWatcher([str(entries)], app)
        watcher.directoryChanged.connect(lambda _: backend.refreshApps())
    library = Library()
    if profiling:
        isolated = tempfile.TemporaryDirectory(prefix="beyondos-profile-")
        library.data_dir = Path(isolated.name)
        library.isolated = True
    device = Device(library)
    camera = CameraStream()
    camera.isolated = profiling
    camera.access = library.allowed
    library.accessChanged.connect(camera.accessChanged)
    jobs = Work(library, camera)
    app.aboutToQuit.connect(jobs.shutdown)
    whatsapp = WhatsAppService(library.data_dir / "whatsapp" if library.isolated else None)
    whatsapp.access = library.allowed
    library.accessChanged.connect(whatsapp.accessChanged)
    app.aboutToQuit.connect(whatsapp.shutdown)
    google = GooglePhotos()
    google.openBrowser.connect(backend.browser)
    app.aboutToQuit.connect(google.stop)
    library.message.connect(backend.message)
    camera.failed.connect(backend.message)
    camera.captured.connect(library.photoAdded)
    app.aboutToQuit.connect(camera.stop)
    icons = Icons()
    engine.addImageProvider("icon", icons)
    engine.addImageProvider("tiles", Tiles())
    # --desktop (o BEYOND_MODE=desktop) abre ya con tamaño de PC.
    form = "desktop" if "--desktop" in sys.argv else os.environ.get("BEYOND_MODE", "")
    engine.rootContext().setContextProperty("formFactor", form)
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("links", backend.links)
    engine.rootContext().setContextProperty("library", library)
    engine.rootContext().setContextProperty("cameraStream", camera)
    engine.rootContext().setContextProperty("googlePhotos", google)
    engine.rootContext().setContextProperty("device", device)
    engine.rootContext().setContextProperty("jobs", jobs)
    engine.rootContext().setContextProperty("whatsApp", whatsapp)
    social = SocialService()
    engine.rootContext().setContextProperty("social", social)
    spotify = SpotifyService(library.data_dir / "spotify" if library.isolated else None)
    spotify.message.connect(backend.message)
    engine.rootContext().setContextProperty("spotify", spotify)
    tiktok = TikTokService(isolated=profiling)
    app.aboutToQuit.connect(tiktok.close)
    engine.rootContext().setContextProperty("tikTok", tiktok)
    accounts = Accounts()
    engine.rootContext().setContextProperty("accounts", accounts)
    updates = Updates()
    engine.rootContext().setContextProperty("updates", updates)
    root = Path(__file__).resolve().with_name("BeyondWindow.qml" if preview else "shell.qml")
    def load():
        if profiling:
            graphics = os.environ.get("BEYOND_PROFILE_GRAPHICS", "balanced")
            if graphics not in ("economy", "balanced", "performance"):
                print("BEYOND_PROFILE_GRAPHICS debe ser economy, balanced o performance.", file=sys.stderr)
                app.exit(2)
                return
            library.write("graphics", json.dumps(graphics))
        engine.load(QUrl.fromLocalFile(str(root)))
        if not engine.rootObjects():
            app.exit(1)
            return
        if not preview:
            # La ventana sigue a la pantalla: al agrandarla pasa de teléfono a PC.
            screen = app.primaryScreen()
            window = next(item for item in app.allWindows() if isinstance(item, QQuickWindow))
            screen.geometryChanged.connect(window.setGeometry)
            window.setGeometry(screen.geometry())
        if profiling:
            from profile_qml import benchmark
            window = next(item for item in app.allWindows() if isinstance(item, QQuickWindow))
            QTimer.singleShot(550, lambda: benchmark(app, window, engine))

    library.ready.connect(load)
    QTimer.singleShot(0, library.prepare)
    code = app.exec()
    drain()
    # Tear down QML bindings while all Python context objects are still alive.
    sip.delete(engine)
    return code


if __name__ == "__main__":
    sys.exit(main())
