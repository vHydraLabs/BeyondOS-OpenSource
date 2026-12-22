"""Read-only public video and comment API. No browser, account, cookies or passwords."""
import json
from pathlib import Path
import re
import subprocess
import tempfile
import threading
import time
from collections import OrderedDict
from urllib.parse import urlencode, urlsplit

from PyQt6.QtCore import QObject, QUrl, pyqtSignal, pyqtSlot, Qt
from threads import enqueue


def request(endpoint, params):
    address = "https://www.tikwm.com/api/" + endpoint + "?" + urlencode(params)
    result = subprocess.run(["curl", "-q", "--silent", "--fail", "--proto", "=https",
                             "--connect-timeout", "6", "--max-time", "15", "--max-filesize", "4194304",
                             "--header", "Accept: application/json", address],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=17, check=True)
    if len(result.stdout) > 4194304:
        raise ValueError("Response too large")
    document = json.loads(result.stdout)
    if document.get("code") != 0:
        raise ValueError("API unavailable")
    return document["data"]


def cdn(value):
    """Only media on the supplier's HTTPS CDN may enter Qt or curl."""
    if not isinstance(value, str) or len(value) > 8192 or "\\" in value or any(c.isspace() for c in value):
        return ""
    try:
        parts = urlsplit(value)
        valid = (parts.scheme == "https" and parts.username is None and parts.port in (None, 443)
                 and (parts.hostname or "").endswith((".tiktokcdn.com", ".tiktokcdn-us.com", ".tiktokv.com",
                                                      ".tiktokcdn-eu.com", ".tiktokv.eu"))
                 and parts.path)
    except ValueError:
        return ""
    return value if valid else ""


def video(item):
    key = str(item.get("video_id") or item.get("id") or "")
    duration = int(item.get("duration") or 0)
    size = int(item.get("wm_size") or 0)
    address = cdn(item.get("wmplay"))
    if (not address or item.get("is_ad") or not re.fullmatch(r"[0-9]{15,24}", key)
            or duration < 1 or size > 33554432):
        return None
    user = item["author"]
    music = item.get("music_info") or {}
    return dict(key=key, videoUrl=address, author=str(user["unique_id"])[:80],
                name=str(user.get("nickname") or user["unique_id"])[:80],
                avatar=cdn(user.get("avatar")), cover=cdn(item.get("cover")), duration=duration, size=size,
                song=str(music.get("title") or "Sonido original")[:160],
                artist=str(music.get("author") or user["unique_id"])[:80],
                description=str(item.get("title") or "")[:500], hearts=int(item.get("digg_count") or 0),
                comments=int(item.get("comment_count") or 0), saves=int(item.get("collect_count") or 0),
                shares=int(item.get("share_count") or 0), region=str(item.get("region") or "")[:4])


def parse_page(rows, code):
    clips = {}
    for row in rows:
        try:
            clip = video(row)
        except (KeyError, AttributeError, TypeError, ValueError, OverflowError):
            continue
        if clip:
            clips[clip["key"]] = dict(clip, region=code)
    # Start with a short direct download when available. Keep the rest in feed order.
    items = list(clips.values())
    if items:
        first = min(range(len(items)), key=lambda i: (
            "tiktokcdn" not in urlsplit(items[i]["videoUrl"]).hostname,
            items[i]["duration"] < 3, items[i]["size"] or 33554432))
        items.insert(0, items.pop(first))
        if len(items) > 2:
            second = min(range(1, len(items)), key=lambda i: items[i]["size"] or 33554432)
            items.insert(1, items.pop(second))
    return items


def comment_page(data, cursor):
    result = []
    for entry in data["comments"]:
        try:
            user = entry["user"]
            if not entry.get("text"):
                continue
            result.append(dict(id=str(entry.get("id") or f"{cursor}-{len(result)}"),
                               author=str(user.get("nickname") or user.get("unique_id") or "")[:80],
                               text=str(entry["text"])[:2000], likes=int(entry.get("digg_count") or 0),
                               avatar=cdn(user.get("avatar")), stamp=int(entry.get("create_time") or 0)))
        except (AttributeError, KeyError, TypeError, ValueError, OverflowError):
            continue
    offset = int(data.get("cursor") or 0) if data.get("hasMore") else 0
    return dict(rows=result, cursor=offset if cursor < offset <= 10000 else 0) if result else {}


def read_inbox(path):
    """Read only the selected, uncompressed JSON export. Nothing is uploaded."""
    path = Path(path).resolve(strict=True)
    if (not path.is_relative_to(Path.home().resolve()) or not path.is_file()
            or path.suffix.lower() != ".json" or path.stat().st_size > 48 * 1024 * 1024):
        raise ValueError
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    direct = data.get("Direct Message") or data.get("Direct Messages") or {}
    chats = (direct.get("Direct Messages") or direct).get("ChatHistory", {})
    result = []
    for name, messages in chats.items():
        if not isinstance(messages, list):
            continue
        rows = [dict(sender=str(m.get("From","")), text=str(m["Content"]), date=str(m.get("Date","")))
                for m in messages if isinstance(m,dict) and m.get("Content")]
        if rows:
            result.append(dict(name=str(name), messages=sorted(rows, key=lambda entry: entry["date"])))
    return result


class TikTokService(QObject):
    videos = pyqtSignal(int, "QVariantList", str)
    replies = pyqtSignal(int, "QVariantMap", str)
    inbox = pyqtSignal(int, "QVariantList", str)

    ready = pyqtSignal(str, str)
    _finished = pyqtSignal(str, object, str)

    def __init__(self, isolated=False):
        super().__init__()
        self.isolated = isolated
        self.sequence = 0
        self.pending = {}
        self.pages = {}
        self.responses = OrderedDict()
        self.cache = OrderedDict()
        self.loading = {}
        self.folder = None
        self.allowed = {}
        self.warm = {}
        self._finished.connect(self.complete, Qt.ConnectionType.QueuedConnection)
        self.videos.connect(self.remember)

    def remember(self, token, rows, _error):
        if token == self.pending.get("videos"):
            self.allowed.update((item["key"], item) for item in rows)
            while len(self.allowed) > 160:
                key = next(iter(self.allowed))
                del self.allowed[key]

    @pyqtSlot(str, str, result=str)
    @pyqtSlot(str, str, str, result=str)
    def prepare(self, current, following, ahead=""):
        # The GUI only selects IDs supplied by the feed. GStreamer opens local
        # media, so changing source never waits for DNS, HTTP or a remote seek.
        wanted = (current, following, ahead if current in self.cache else "")
        for key in list(self.loading):
            if key not in wanted:
                self.loading.pop(key).set()
        for key in wanted:
            if key in self.cache:
                self.cache.move_to_end(key)
            elif key in self.allowed and key not in self.loading:
                if self.folder is None:
                    self.folder = tempfile.TemporaryDirectory(prefix="beyond-clips-")
                stop = self.loading[key] = threading.Event()
                enqueue(self.fetch, key, self.allowed[key]["videoUrl"], stop, self.folder, pool="video")
        if current in self.cache:
            self.cache.move_to_end(current)
        return self.local(current)

    @pyqtSlot(str)
    def invalidate(self, key):
        old = self.cache.pop(key, "")
        self.warm.pop(key, None)
        if old:
            enqueue(Path(old).unlink, True)

    @pyqtSlot(str, result=int)
    def resolve(self, key):
        # Bookmarks contain stable public IDs, never expiring signed CDN URLs.
        def load():
            if not re.fullmatch(r"[0-9]{15,24}", key):
                return []
            clip = video(request("", {"url": key}))
            return [clip] if clip and clip["key"] == key else []
        return self.run("videos", load, "Este vídeo ya no está disponible.")

    def local(self, key):
        return QUrl.fromLocalFile(self.cache[key]).toString() if key in self.cache else ""

    def fetch(self, key, url, stop, folder):
        if stop.is_set():
            return
        path = ""
        ok = False
        try:
            with tempfile.NamedTemporaryFile(dir=folder.name, suffix=".mp4", delete=False) as file:
                path = file.name
                with subprocess.Popen(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                                       "--max-redirs", "3", "--connect-timeout", "4", "--max-time", "24",
                                       "--max-filesize", "33554432", url], stdout=file, stderr=subprocess.DEVNULL) as proc:
                    while proc.poll() is None:
                        if stop.wait(.045) or file.tell() > 33554432:
                            proc.kill()
                            break
                    file.seek(0)
                    ok = proc.returncode == 0 and file.read(12)[4:8] == b"ftyp" and file.seek(0, 2) <= 33554432
        except OSError:
            pass
        if path and (not ok or stop.is_set()):
            Path(path).unlink(missing_ok=True)
            path = ""
        self._finished.emit(key, stop, path)

    def complete(self, key, stop, path):
        if self.loading.get(key) is not stop:
            if path:
                enqueue(Path(path).unlink, True)
            return
        del self.loading[key]
        if path and key not in self.allowed:
            enqueue(Path(path).unlink, True)
            path = ""
        if path:
            self.cache[key] = path
            self.warm[key] = self.allowed[key]
            if len(self.cache) > 4:
                self.invalidate(next(iter(self.cache)))
        self.ready.emit(key, self.local(key))

    def run(self, channel, load, message):
        self.sequence += 1
        token = self.sequence
        self.pending[channel] = token

        def work():
            if self.pending.get(channel) != token:
                return
            try:
                entries = load()
            except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError, RecursionError, OverflowError):
                entries = {} if channel == 'replies' else []
            if self.pending.get(channel) == token:
                getattr(self,channel).emit(token, entries, "" if entries else message)
        enqueue(work, pool="disk" if channel == "inbox" else "network")
        return token

    @pyqtSlot(int, result=int)
    @pyqtSlot(int, bool, result=int)
    def feed(self, region, fresh=False):
        code = ("PY","MX","ES","AR")[region] if 0 <= region < 4 else "PY"
        # Snapshot on the GUI thread. Reopening a region can show a local
        # clip while QML requests a new page, even on a slow connection.
        warm = [self.warm[k] for k in reversed(self.cache) if self.warm[k]["region"] == code]

        def public():
            if not fresh and warm:
                return warm
            saved, clips = self.pages.get(code, (0, []))
            if not fresh and time.monotonic() - saved < 120 and clips:
                return clips
            clips = parse_page(request("feed/list", {"region": code, "count": 16 if fresh else 12}), code)
            if not clips:
                # Some responses contain only ads, photo posts or oversized clips.
                clips = parse_page(request("feed/list", {"region": code, "count": 20}), code)
            if clips:
                self.pages[code] = (time.monotonic(), clips)
            return clips
        return self.run("videos", public, "No llegaron vídeos de TikWM. Prueba otro país o reintenta.")

    @pyqtSlot(str, result=int)
    @pyqtSlot(str, int, result=int)
    def comments(self, key, cursor=0):
        def public():
            if not re.fullmatch(r"[0-9]{15,24}", key) or not 0 <= cursor <= 10000:
                return {}
            page = (key, cursor)
            saved, result = self.responses.get(page, (0, {}))
            if time.monotonic() - saved < 60 and result:
                return result
            data = request("comment/list", {"url": key, "count": 30, "cursor": cursor})
            result = comment_page(data, cursor)
            if result:
                self.responses[page] = (time.monotonic(), result)
                if len(self.responses) > 12:
                    self.responses.popitem(last=False)
            return result
        return self.run("replies", public, "No hay comentarios disponibles para este vídeo.")

    @pyqtSlot(str, result=int)
    def archive(self, path):
        return self.run("inbox", lambda: read_inbox(path) if not self.isolated else [],
                        "No se encontraron chats. Elige el JSON de TikTok de hasta 48 MB.")

    @pyqtSlot()
    def close(self):
        self.pending.clear()
        self.prepare("", "")
        self.allowed.clear()
