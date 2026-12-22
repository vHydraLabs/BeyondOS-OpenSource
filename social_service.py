"""Native read-only clients for open social networks (Bluesky, Mastodon).

No browser, no embedded web view, no credentials: only the public JSON endpoints
each network documents. Every result is normalised to the same post shape so one
QML page renders all of them.
"""
import html
import json
import re
import urllib.parse
import urllib.request
from datetime import datetime, timezone

from PyQt6.QtCore import QObject, pyqtSignal, pyqtSlot
from threads import enqueue

LIMIT = 2 * 1024 * 1024
AGENT = "BeyondOS/1.0 (native client)"
HOT = "at://did:plc:z72i7hdynmk6r22z27h6tvur/app.bsky.feed.generator/whats-hot"
HOST = re.compile(r"^(?=.{4,253}$)([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$")
HANDLE = re.compile(r"^[a-z0-9.-]{3,253}$")
TAG = re.compile(r"^[\w]{1,64}$")


def fetch(url):
    if not url.startswith("https://"):
        raise ValueError("https only")
    request = urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=12) as response:
        body = response.read(LIMIT + 1)
    if len(body) > LIMIT:
        raise ValueError("response too large")
    return json.loads(body)


def plain(markup):
    text = re.sub(r"<br\s*/?>|</p>\s*<p>", "\n", markup or "")
    return html.unescape(re.sub(r"<[^>]+>", "", text)).strip()


def seconds(value):
    try:
        return int(datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(timezone.utc).timestamp())
    except (ValueError, AttributeError):
        return 0


def post(**fields):
    base = {"id": "", "name": "", "handle": "", "avatar": "", "title": "", "text": "", "time": 0,
            "image": "", "link": "", "likes": 0, "replies": 0, "reposts": 0}
    base.update(fields)
    return base


def bluesky(source, cursor):
    if source.startswith("@"):
        actor = source[1:].lower()
        if not HANDLE.match(actor):
            raise ValueError("handle")
        query = {"actor": actor, "limit": 30, "filter": "posts_no_replies"}
        endpoint = "app.bsky.feed.getAuthorFeed"
    else:
        query = {"feed": HOT, "limit": 30}
        endpoint = "app.bsky.feed.getFeed"
    if cursor:
        query["cursor"] = cursor
    data = fetch("https://public.api.bsky.app/xrpc/" + endpoint + "?" + urllib.parse.urlencode(query))
    rows = []
    for item in data.get("feed", []):
        entry = item.get("post", {})
        author = entry.get("author", {})
        record = entry.get("record", {})
        embed = entry.get("embed", {}) or {}
        images = embed.get("images") or (embed.get("media", {}) or {}).get("images") or []
        image = images[0].get("fullsize", "") if images else (embed.get("thumbnail", "") if embed.get("$type", "").endswith("video#view") else "")
        uri = entry.get("uri", "")
        rows.append(post(id=uri, name=author.get("displayName") or author.get("handle", ""),
                         handle="@" + author.get("handle", ""), avatar=author.get("avatar", ""),
                         text=record.get("text", ""), time=seconds(record.get("createdAt", "")), image=image,
                         link="https://bsky.app/profile/%s/post/%s" % (author.get("handle", ""), uri.rsplit("/", 1)[-1]),
                         likes=entry.get("likeCount", 0), replies=entry.get("replyCount", 0),
                         reposts=entry.get("repostCount", 0)))
    return rows, data.get("cursor", "")


def mastodon(source, cursor):
    host, _, tag = source.partition("#")
    host = (host.strip() or "mastodon.social").lower()
    if not HOST.match(host):
        raise ValueError("instance")
    if tag:
        if not TAG.match(tag):
            raise ValueError("tag")
        path = "/api/v1/timelines/tag/" + urllib.parse.quote(tag)
        query = {"limit": 30}
    else:
        path = "/api/v1/timelines/public"
        query = {"limit": 30, "local": "true"}
    if cursor:
        query["max_id"] = cursor
    data = fetch("https://" + host + path + "?" + urllib.parse.urlencode(query))
    rows = []
    for item in data:
        shown = item.get("reblog") or item
        account = shown.get("account", {})
        media = [m for m in shown.get("media_attachments", []) if m.get("type") in ("image", "gifv", "video")]
        rows.append(post(id=item.get("id", ""), name=account.get("display_name") or account.get("username", ""),
                         handle="@" + account.get("acct", ""), avatar=account.get("avatar", ""),
                         text=plain(shown.get("content", "")), time=seconds(shown.get("created_at", "")),
                         image=media[0].get("preview_url", "") if media else "", link=shown.get("url", ""),
                         likes=shown.get("favourites_count", 0), replies=shown.get("replies_count", 0),
                         reposts=shown.get("reblogs_count", 0)))
    return rows, data[-1].get("id", "") if data else ""


NETWORKS = {"bluesky": bluesky, "mastodon": mastodon}


class SocialService(QObject):
    # token, rows, next cursor, error text
    posts = pyqtSignal(int, "QVariantList", str, str)

    def __init__(self):
        super().__init__()
        self.sequence = 0
        self.latest = {}

    @pyqtSlot(str, str, str, result=int)
    def load(self, network, source, cursor):
        self.sequence += 1
        token = self.sequence
        self.latest[network] = token
        loader = NETWORKS.get(network)

        def work():
            if self.latest.get(network) != token:
                return
            try:
                if not loader:
                    raise ValueError("network")
                rows, after = loader(source.strip(), cursor)
                message = "" if rows else "Sin publicaciones."
            except ValueError:
                rows, after, message = [], "", "Fuente no válida."
            except (OSError, KeyError, TypeError, AttributeError):
                rows, after, message = [], "", "No se pudo conectar. Algunos servidores bloquean consultas sin cuenta."
            if self.latest.get(network) == token:
                self.posts.emit(token, rows, after, message)
        enqueue(work, pool="network")
        return token
