"""SQLite chat index. Only the WhatsApp worker thread opens this database."""
from datetime import datetime
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import unicodedata
import time

from PyQt6.QtCore import QUrl

LABELS = {"photo": "Foto", "video": "Vídeo", "voice": "Nota de voz", "audio": "Audio",
          "document": "Documento", "sticker": "Sticker", "viewOnce": "Contenido de una sola vista"}


def fold(text):
    return "".join(c for c in unicodedata.normalize("NFKD", text).casefold() if not unicodedata.combining(c))


def phone_jid(number):
    digits = re.sub(r"[\s()+.-]", "", number)
    if not re.fullmatch("[1-9][0-9]{6,14}", digits):
        raise ValueError("Incluye el prefijo internacional del teléfono.")
    return digits + "@s.whatsapp.net"


def normalize(jid):
    user, sep, domain = jid.partition("@")
    return user.split(":")[0] + sep + domain if sep else ""


def jid_text(obj):
    return f"{obj.User}@{obj.Server}" if obj.User and obj.Server else ""


def jid_object(address):
    from neonize.utils.jid import build_jid
    user, domain = address.split("@", 1)
    return build_jid(user, domain)


def label_for(jid):
    user, _, domain = jid.partition("@")
    if domain == "g.us":
        return "Grupo " + user[-5:]
    if domain == "lid":
        return "Contacto " + user[-4:]
    return "+" + user


def url(path):
    if not path:
        return ""
    return QUrl.fromLocalFile(str(path)).toString()


def cache_key(*parts):
    return hashlib.sha256("\0".join(parts).encode()).hexdigest()


def timestamp(value):
    value = int(value or time.time())
    if value > 10**11:
        value //= 1000
    return min(value, 253402214400)


def clock(value):
    moment = datetime.fromtimestamp(value)
    return moment.strftime("%H:%M" if moment.date() == datetime.now().date() else "%d/%m/%y")


def display_content(message, once=False, nested=False):
    """Extract plain text and metadata while honoring view-once messages."""
    if once or any(message.HasField(attr) for attr in ("viewOnceMessage", "viewOnceMessageV2", "viewOnceMessageV2Extension")):
        return {"kind": "viewOnce", "body": "Ábrelo una sola vez en tu teléfono."}
    if not nested:
        for wrapper in ("ephemeralMessage", "documentWithCaptionMessage", "editedMessage"):
            if message.HasField(wrapper):
                inner = getattr(message, wrapper).message
                if wrapper == "editedMessage" and inner.HasField("protocolMessage") \
                        and inner.protocolMessage.HasField("editedMessage"):
                    inner = inner.protocolMessage.editedMessage
                return display_content(inner, nested=True)
    if message.conversation:
        return {"kind": "text", "body": message.conversation}
    for field, kind in (("extendedTextMessage", "text"), ("imageMessage", "photo"),
                        ("videoMessage", "video"), ("audioMessage", "audio"),
                        ("stickerMessage", "sticker"), ("documentMessage", "document")):
        if not message.HasField(field):
            continue
        part = getattr(message, field)
        if getattr(part, "viewOnce", False):
            return {"kind": "viewOnce", "body": "Ábrelo una sola vez en tu teléfono."}
        if kind == "audio" and part.PTT:
            kind = "voice"
        result = {"kind": kind, "body": getattr(part, "text", "") or getattr(part, "caption", "") or
                  getattr(part, "fileName", ""), "seconds": getattr(part, "seconds", 0)}
        if kind == "voice" and part.waveform:
            result["wave"] = list(part.waveform[:96])
        context = getattr(part, "contextInfo", None)
        if context:
            result["expiry"] = context.expiration
            if context.stanzaID and not nested:
                quoted = display_content(context.quotedMessage, nested=True) or {}
                result["reply"] = quoted.get("body") or LABELS.get(quoted.get("kind"), "Mensaje")
        return result
    if message.HasField("reactionMessage"):
        part = message.reactionMessage
        return {"kind": "reaction", "body": part.text, "target": part.key.ID, "reactionTime": part.senderTimestampMS}
    if message.HasField("contactMessage"):
        return {"kind": "text", "body": "Contacto · " + message.contactMessage.displayName}
    if message.HasField("locationMessage"):
        return {"kind": "text", "body": "Ubicación · " + message.locationMessage.name}
    return None


def _record(message, chat, mid, author, sender, mine, created, status, once=False, ttl=0):
    if not chat.endswith(("@s.whatsapp.net", "@lid", "@g.us")) or not mid:
        return None
    data = display_content(message, once)
    if not data:
        return None
    value = timestamp(created)
    lifetime = data.get("expiry") or ttl
    expires = value + lifetime if lifetime else 0
    if expires and expires < time.time():
        return None
    return {**data, "chat": chat, "mid": mid, "author": author or chat, "sender": sender,
            "mine": bool(mine), "stamp": value, "status": status, "expires": expires,
            "raw": message.SerializeToString() if data["kind"] != "viewOnce" and not expires else b""}


def from_event(event):
    info = event.Info
    source = info.MessageSource
    chat = jid_text(source.Chat)
    sender = jid_text(source.Sender)
    once = event.IsViewOnce or event.IsViewOnceV2 or event.IsViewOnceV2Extension
    row = _record(event.Message, chat, info.ID, sender, info.Pushname, source.IsFromMe,
                  info.Timestamp, 1 if source.IsFromMe else 0, once=once)
    # Without a lifetime, an unwrapped ephemeral message has no safe retention time.
    if row and event.IsEphemeral and not row["expires"]:
        row.update(body="Mensaje temporal · ábrelo en el teléfono", kind="viewOnce", raw=b"", reply="")
    return row


def from_history(chat, web, own="", ttl=0):
    key = web.key
    author = normalize(key.participant or web.participant) or (own if key.fromMe else chat)
    status = (3 if web.status >= 4 else 2 if web.status == 3 else 1) if key.fromMe else 0
    return _record(web.message, chat, key.ID, author, web.pushName, key.fromMe, web.messageTimestamp, status, ttl=ttl)


class ChatStore:
    def __init__(self, directory):
        self.root = Path(directory)
        self.root.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.root.chmod(0o700)
        self.media = self.root / "media"
        self.media.mkdir(exist_ok=True, mode=0o700)
        self.path = self.root / "conversations.sqlite3"
        self.db = sqlite3.connect(self.path)
        self.path.chmod(0o600)
        self.db.row_factory = sqlite3.Row
        self.db.create_function("fold", 1, fold, deterministic=True)
        from whatsapp_stickers import StickerShelf
        self.stickers = StickerShelf(self)
        self.db.executescript("""
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=NORMAL;
            PRAGMA secure_delete=ON;
            CREATE TABLE IF NOT EXISTS chats (
                chat TEXT PRIMARY KEY, name TEXT DEFAULT '', avatar TEXT DEFAULT '',
                unread INTEGER DEFAULT 0, preview TEXT DEFAULT '', updated INTEGER DEFAULT 0
            );
            CREATE TABLE IF NOT EXISTS messages (
                seq INTEGER PRIMARY KEY, chat TEXT NOT NULL, mid TEXT NOT NULL, author TEXT,
                sender TEXT, body TEXT, kind TEXT, mine INTEGER, stamp INTEGER, status INTEGER,
                reply TEXT, local TEXT, raw BLOB, wave TEXT, seconds INTEGER, expires INTEGER DEFAULT 0,
                UNIQUE(chat,mid)
            );
            CREATE INDEX IF NOT EXISTS timeline ON messages(chat,stamp DESC,seq DESC);
            CREATE INDEX IF NOT EXISTS expiry ON messages(expires) WHERE expires > 0;
            CREATE TABLE IF NOT EXISTS chat_options (
                chat TEXT PRIMARY KEY, pinned INTEGER DEFAULT 0, draft TEXT DEFAULT ''
            );
            CREATE TABLE IF NOT EXISTS chat_styles (chat TEXT PRIMARY KEY, data TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS stars (seq INTEGER PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS reactions (
                seq INTEGER, actor TEXT, emoji TEXT, stamp INTEGER, PRIMARY KEY(seq,actor)
            );
            CREATE TRIGGER IF NOT EXISTS forget_message AFTER DELETE ON messages BEGIN
                DELETE FROM reactions WHERE seq=old.seq;
                DELETE FROM stars WHERE seq=old.seq;
            END;
            CREATE TRIGGER IF NOT EXISTS forget_options AFTER DELETE ON chats BEGIN
                DELETE FROM chat_options WHERE chat=old.chat;
                DELETE FROM chat_styles WHERE chat=old.chat;
            END;
            CREATE TABLE IF NOT EXISTS dismissed (chat TEXT PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS contacts (chat TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE IF NOT EXISTS addresses (lid TEXT PRIMARY KEY, phone TEXT UNIQUE);
            CREATE TABLE IF NOT EXISTS aliases (chat TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE IF NOT EXISTS directory (chat TEXT PRIMARY KEY, name TEXT);
        """)
        columns = {row[1] for row in self.db.execute("PRAGMA table_info(messages)")}
        if "edited" not in columns:
            self.db.execute("ALTER TABLE messages ADD COLUMN edited INTEGER DEFAULT 0")
        if "original" not in columns:
            self.db.execute("ALTER TABLE messages ADD COLUMN original TEXT DEFAULT ''")
        self.db.execute("UPDATE messages SET status=-1 WHERE mine=1 AND status=0")
        self.purge()
        self.db.commit()

    def associate(self, first, second):
        lid, phone = (first, second) if first.endswith("@lid") else (second, first)
        if re.fullmatch(r"[0-9]+@lid", lid) and re.fullmatch(r"[0-9]+@s\.whatsapp\.net", phone):
            self.db.execute("INSERT OR REPLACE INTO addresses VALUES (?,?)", (lid, phone))

    def unresolved(self):
        return [row[0] for row in self.db.execute("""SELECT chat FROM chats
                WHERE chat LIKE '%@lid' AND chat NOT IN (SELECT lid FROM addresses)
                ORDER BY updated DESC""")]

    def set_alias(self, chat, value):
        name = " ".join(value.split())[:70]
        with self.db:
            if name:
                self.db.execute("INSERT OR REPLACE INTO aliases VALUES (?,?)", (chat, name))
            else:
                self.db.execute("DELETE FROM aliases WHERE chat=?", (chat,))

    def add_name(self, chat, name):
        if chat and name.strip():
            self.db.execute("INSERT OR REPLACE INTO contacts VALUES (?,?)", (chat, name))

    def ensure(self, chat, name=""):
        self.db.execute("INSERT OR IGNORE INTO chats (chat,name) VALUES (?,?)", (chat, name))
        if name:
            self.db.execute("UPDATE chats SET name=? WHERE chat=? AND name=''", (name, chat))

    def set_avatar(self, chat, path):
        self.db.execute("UPDATE chats SET avatar=? WHERE chat=?", (str(path), chat))
        self.db.commit()

    def put(self, item, unread=False):
        if item["kind"] == "reaction":
            self.react(item["chat"], item["target"], "self" if item["mine"] else item["author"],
                       item["body"], item["reactionTime"] or item["stamp"] * 1000)
            return False
        data = {"reply": "", "seconds": 0, "expires": 0, "local": "", "raw": b"", "sender": "",
                **item, "wave": json.dumps(item.get("wave", []))}
        chat = data["chat"]
        self.ensure(chat, "" if data["mine"] or chat.endswith("@g.us") else data["sender"])
        inserted = self.db.execute("""
            INSERT OR IGNORE INTO messages
            (chat,mid,author,sender,body,kind,mine,stamp,status,reply,local,raw,wave,seconds,expires)
            VALUES (:chat,:mid,:author,:sender,:body,:kind,:mine,:stamp,:status,:reply,:local,:raw,:wave,:seconds,:expires)
        """, data).rowcount
        if inserted:
            self.update_preview(chat)
            if unread and not data["mine"]:
                self.db.execute("DELETE FROM dismissed WHERE chat=?", (chat,))
                self.db.execute("UPDATE chats SET unread=unread+1 WHERE chat=?", (chat,))
        return bool(inserted)

    def edit(self, chat, mid, message):
        """Replace the text of a message, keeping the first version so it can be shown again."""
        data = display_content(message, nested=True)
        row = self.get(chat, mid)
        if not data or not row or data["kind"] == "viewOnce" or not data.get("body"):
            return False
        original = row.get("original") or row["body"] or ""
        self.db.execute("UPDATE messages SET body=?, edited=1, original=? WHERE chat=? AND mid=?",
                        (data["body"], original, chat, mid))
        self.update_preview(chat)
        return True

    def update_preview(self, chat):
        item = self.db.execute("SELECT kind,body,stamp FROM messages WHERE chat=? ORDER BY stamp DESC,seq DESC LIMIT 1",
                               (chat,)).fetchone()
        preview = (item["body"] or LABELS.get(item["kind"], "Mensaje")) if item else ""
        self.db.execute("UPDATE chats SET preview=?,updated=? WHERE chat=?",
                        (preview[:175], item["stamp"] if item else 0, chat))

    def contacts(self, prefix=""):
        query = """SELECT c.*, d.chat AS hidden, a.name AS nickname, x.phone, o.pinned, o.draft, cs.data AS style,
                   COALESCE(a.name, b.name, bp.name, NULLIF(p.name,''), NULLIF(pp.name,''), c.name) AS title
                   FROM chats c LEFT JOIN dismissed d ON d.chat=c.chat
                   LEFT JOIN chat_options o ON c.chat=o.chat
                   LEFT JOIN chat_styles cs ON c.chat=cs.chat
                   LEFT JOIN addresses x ON c.chat=x.lid
                   LEFT JOIN aliases a ON c.chat=a.chat
                   LEFT JOIN directory b ON b.chat=c.chat LEFT JOIN directory bp ON bp.chat=x.phone
                   LEFT JOIN contacts p ON p.chat=c.chat LEFT JOIN contacts pp ON pp.chat=x.phone"""
        rows = self.db.execute(query + (" WHERE c.chat=?" if prefix else " ORDER BY c.updated DESC"),
                               (prefix,) if prefix else ())
        return [{"chat": r["chat"], "chatName": r["title"] or label_for(r["phone"] or r["chat"]),
                 "nickname": r["nickname"] or "", "phone": r["phone"] or "",
                 "avatar": url(r["avatar"]), "unread": r["unread"], "preview": r["preview"],
                 "updated": r["updated"], "timeLabel": clock(r["updated"]) if r["updated"] else "",
                 "typing": "", "hidden": bool(r["hidden"]), "pinned": bool(r["pinned"]),
                 "style": json.loads(r["style"] or "{}"), "draft": r["draft"] or ""} for r in rows]

    @staticmethod
    def present(row):
        item = dict(row)
        item.pop("raw", None)
        item["day"] = datetime.fromtimestamp(item["stamp"]).strftime("%d/%m/%Y")
        item["clock"] = datetime.fromtimestamp(item["stamp"]).strftime("%H:%M")
        item["mine"] = bool(item["mine"])
        item["edited"] = bool(item.get("edited"))
        item["original"] = item.get("original") or ""
        local = item.pop("local", "")
        item["mediaUrl"] = url(local)
        item["wave"] = json.loads(item.get("wave") or "[]")
        item["sender"] = item["sender"] or label_for(item["author"])
        return item

    def set_option(self, chat, option, value):
        if option == "style":
            limits = {"palette": 5, "size": 3, "paper": 4, "corners": 3}
            settings = {k: value[k] for k, limit in limits.items()
                        if type(value.get(k)) is int and 0 <= value[k] < limit}
            with self.db:
                if not settings:
                    self.db.execute("DELETE FROM chat_styles WHERE chat=?", (chat,))
                else:
                    self.db.execute("""INSERT OR REPLACE INTO chat_styles
                        SELECT chat,? FROM chats WHERE chat=?""", (json.dumps(settings), chat))
            return
        if option not in ("pinned", "draft"):
            raise ValueError("Opción desconocida")
        value = int(bool(value)) if option == "pinned" else value[:4096]
        with self.db:
            self.db.execute(f"""INSERT INTO chat_options(chat,{option})
                SELECT chat,? FROM chats WHERE chat=?
                ON CONFLICT(chat) DO UPDATE SET {option}=excluded.{option}""", (value, chat))

    def star(self, chat, mid, enabled):
        with self.db:
            if enabled:
                self.db.execute("""INSERT OR IGNORE INTO stars
                    SELECT seq FROM messages WHERE chat=? AND mid=? AND kind!='viewOnce' AND expires=0""", (chat, mid))
            else:
                self.db.execute("DELETE FROM stars WHERE seq IN (SELECT seq FROM messages WHERE chat=? AND mid=?)",
                                (chat, mid))

    def react(self, chat, mid, actor, emoji, stamp):
        # A removal is a tombstone. Delayed sync events must not bring it back.
        self.db.execute("""INSERT INTO reactions(seq,actor,emoji,stamp)
            SELECT seq,?,?,? FROM messages WHERE chat=? AND mid=? AND kind!='viewOnce' AND expires=0
            ON CONFLICT(seq,actor) DO UPDATE SET emoji=excluded.emoji,stamp=excluded.stamp
            WHERE excluded.stamp >= reactions.stamp""", (actor, emoji[:32], stamp, chat, mid))

    def find(self, chat, query, starred):
        term = fold(query.strip()[:120])
        if not term and not starred:
            return []
        rows = self.db.execute("""SELECT m.mid,m.body,m.kind,m.stamp,m.mine,m.sender,s.seq AS starred,
            (SELECT emoji FROM reactions WHERE seq=m.seq AND actor='self') AS own
            FROM messages m LEFT JOIN stars s ON s.seq=m.seq
            WHERE m.chat=? AND m.kind!='viewOnce' AND m.expires=0
              AND (?=0 OR s.seq IS NOT NULL) AND (?='' OR instr(fold(m.body),?)>0)
            ORDER BY m.stamp DESC,m.seq DESC LIMIT 80""", (chat, int(starred), term, term))
        return [dict(mid=row["mid"], body=row["body"] or LABELS.get(row["kind"], "Mensaje"),
                     sender="Vos" if row["mine"] else row["sender"], clock=clock(row["stamp"]),
                     own=row["own"] or "", starred=bool(row["starred"])) for row in rows]

    def timeline(self, chat, limit=60):
        rows = self.db.execute("""SELECT m.seq,chat,mid,author,sender,body,kind,mine,stamp,status,reply,local,wave,seconds,
                                  expires, s.seq IS NOT NULL AS starred,
                                  (SELECT group_concat(emoji,' ') FROM reactions r
                                    WHERE r.seq=m.seq AND emoji!='') AS emojis,
                                  (SELECT emoji FROM reactions r WHERE r.seq=m.seq AND actor='self') AS own
                                  FROM messages m LEFT JOIN stars s ON s.seq=m.seq
                                  WHERE chat=? ORDER BY stamp DESC,m.seq DESC LIMIT ?""", (chat, limit))
        result = []
        for row in rows:
            item = self.present(row)
            emojis = (item.pop("emojis") or "").split()
            item["reactions"] = " ".join(dict.fromkeys(emojis))[:24] + (f"  {len(emojis)}" if len(emojis)>1 else "")
            item["own"] = item["own"] or ""
            item["starred"] = bool(item["starred"])
            item["temporary"] = bool(item.pop("expires"))
            result.append(item)
        return result[::-1]

    def get(self, chat, mid):
        row = self.db.execute("SELECT * FROM messages WHERE chat=? AND mid=?", (chat, mid)).fetchone()
        return dict(row) if row else None

    def quoted(self, chat, mid):
        if not mid:
            return None
        from neonize.proto import Neonize_pb2
        item = self.get(chat, mid)
        if not item or not item["raw"]:
            raise ValueError("Este mensaje no admite una respuesta citada.")
        event = Neonize_pb2.Message()
        event.Info.ID = item["mid"]
        event.Info.MessageSource.Sender.CopyFrom(jid_object(item["author"]))
        event.Info.MessageSource.Chat.CopyFrom(jid_object(chat))
        event.Info.MessageSource.IsFromMe = bool(item["mine"])
        event.Info.MessageSource.IsGroup = chat.endswith("@g.us")
        event.Message.ParseFromString(item["raw"])
        return event

    def confirm(self, chat, pending, response):
        stamp = timestamp(response.Timestamp)
        echo = self.get(chat, response.ID)
        if echo:
            self.db.execute("DELETE FROM messages WHERE chat=? AND mid=?", (chat, response.ID))
        self.db.execute("""UPDATE messages SET mid=?,stamp=?,status=?,raw=?,author=?
                           WHERE chat=? AND mid=?""", (response.ID, stamp, max(1, echo["status"] if echo else 1),
                           response.Message.SerializeToString(), jid_text(response.Sender) or chat, chat, pending))
        self.update_preview(chat)
        self.db.commit()

    def failed(self, chat, mid):
        self.db.execute("UPDATE messages SET status=-1 WHERE chat=? AND mid=? AND mine=1", (chat, mid))
        self.db.commit()

    def save_download(self, chat, mid, path):
        self.db.execute("UPDATE messages SET local=? WHERE chat=? AND mid=?", (str(path), chat, mid))
        self.db.commit()

    def receipt(self, chat, ids, status):
        self.db.executemany("UPDATE messages SET status=max(status,?) WHERE chat=? AND mid=? AND mine=1",
                            ((status, chat, mid) for mid in ids))
        self.db.commit()

    def mark_seen(self, chat):
        grouped = {}
        for row in self.db.execute("""SELECT author,mid FROM messages WHERE chat=? AND mine=0 AND status=0
                                      ORDER BY stamp DESC LIMIT 100""", (chat,)):
            grouped.setdefault(row["author"], []).append(row["mid"])
        self.db.execute("UPDATE messages SET status=3 WHERE chat=? AND mine=0", (chat,))
        self.db.execute("UPDATE chats SET unread=0 WHERE chat=?", (chat,))
        self.db.commit()
        return grouped

    def history(self, sync, own):
        with self.db:
            self.stickers.history(sync)
            for pair in sync.phoneNumberToLidMappings:
                self.associate(normalize(pair.lidJID), normalize(pair.pnJID))
            for who in sync.pushnames:
                self.add_name(normalize(who.ID), who.pushname)
            for conversation in sync.conversations:
                chat = normalize(conversation.ID)
                if not chat.endswith(("@s.whatsapp.net", "@lid", "@g.us")):
                    continue
                if not chat.endswith("@g.us"):
                    self.associate(chat, normalize(conversation.pnJID or conversation.lidJID))
                    self.associate(normalize(conversation.lidJID), normalize(conversation.pnJID))
                self.ensure(chat, conversation.name or conversation.displayName or conversation.username)
                pending_reactions = []
                for message in conversation.messages:
                    row = from_history(chat, message.message, own, conversation.ephemeralExpiration)
                    if row and row["kind"] == "reaction":
                        pending_reactions.append(row)
                    elif row:
                        self.put(row)
                for row in pending_reactions:
                    self.put(row)
                self.db.execute("UPDATE chats SET unread=max(unread,?) WHERE chat=?",
                                (conversation.unreadCount, chat))
                # Only send receipts for the unread portion, never for the entire imported history.
                self.db.execute("""UPDATE messages SET status=3 WHERE chat=? AND mine=0 AND seq NOT IN
                                (SELECT seq FROM messages WHERE chat=? AND mine=0 ORDER BY stamp DESC,seq DESC LIMIT ?)""",
                                (chat, chat, conversation.unreadCount))

    def _unlink_media(self, path):
        if path and Path(path).parent == self.media:
            Path(path).unlink(missing_ok=True)

    def remove(self, chat, mid):
        item = self.get(chat, mid)
        if item:
            self._unlink_media(item["local"])
            if item["kind"] == "voice" and item["local"] and item["mine"]:
                self._unlink_media(Path(item["local"]).with_suffix(".wav"))
            self.db.execute("DELETE FROM messages WHERE chat=? AND mid=?", (chat, mid))
            self.update_preview(chat)
            self.db.commit()

    def remove_chat(self, chat, before):
        with self.db:
            for row in self.db.execute("SELECT local FROM messages WHERE chat=? AND stamp<=?", (chat, before)):
                self._unlink_media(row["local"])
            self.db.execute("DELETE FROM messages WHERE chat=? AND stamp<=?", (chat, before))
            self.update_preview(chat)
            self.db.execute("DELETE FROM chats WHERE chat=? AND updated=0", (chat,))

    def purge(self):
        expired = list(self.db.execute("SELECT chat,mid FROM messages WHERE expires>0 AND expires<=?", (time.time(),)))
        for row in expired:
            self.remove(row["chat"], row["mid"])
        return bool(expired)

    def clear(self):
        self.stickers.catalog.clear()
        with self.db:
            for table in ("chats", "contacts", "messages", "phone_stickers", "dismissed", "addresses", "aliases", "directory", "stars", "reactions", "chat_options", "chat_styles"):
                self.db.execute("DELETE FROM " + table)
        self.db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        for child in self.media.iterdir():
            if child.is_file():
                child.unlink(missing_ok=True)

    def close(self):
        self.db.close()
