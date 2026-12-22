"""Private sticker catalog. Media keys stay in the worker and never reach QML."""
import base64
import hashlib
import io
from pathlib import Path

from whatsapp_store import url

MAX_STICKER = 2 * 1024 * 1024


def digest(value):
    if isinstance(value, bytes) and len(value) == 32:
        return value
    if isinstance(value, str):
        try:
            data = bytes.fromhex(value) if len(value) == 64 else base64.urlsafe_b64decode(value + "===")
            if len(data) == 32:
                return data
        except ValueError:
            pass
    return b""


def sticker_message(meta, sha=b""):
    from neonize.proto.waE2E.WAWebProtobufsE2E_pb2 import Message
    if meta.isLottie or meta.fileLength > MAX_STICKER or meta.mimetype not in ("", "image/webp"):
        return None
    key = digest(getattr(meta, "fileSHA256", None)) or digest(sha) or digest(getattr(meta, "imageHash", ""))
    if not key:
        return None
    msg = Message()
    sticker = msg.stickerMessage
    sticker.fileSHA256 = key
    sticker.mimetype = "image/webp"
    for field in ("URL", "directPath", "mediaKey", "fileEncSHA256", "width", "height", "fileLength"):
        setattr(sticker, field, getattr(meta, field))
    return key.hex(), msg.SerializeToString()


def verified(payload, key):
    from PIL import Image
    if not payload or len(payload) > MAX_STICKER or hashlib.sha256(payload).hexdigest() != key:
        raise ValueError("Sticker incompleto. Vuelve a sincronizarlo desde el teléfono.")
    with Image.open(io.BytesIO(payload)) as image:
        if image.format != "WEBP" or max(image.size) > 1024 or getattr(image, "n_frames", 1) > 600:
            raise ValueError("Formato de sticker incompatible.")
        image.verify()
    return payload


def fetch(client, key, raw):
    from neonize.proto.waE2E.WAWebProtobufsE2E_pb2 import Message
    return verified(client.download_any(Message.FromString(raw)), key)


class StickerShelf:
    def __init__(self, store):
        self.store = store
        self.db = store.db
        self.catalog = {}
        self.db.execute("""CREATE TABLE IF NOT EXISTS phone_stickers(
            digest TEXT PRIMARY KEY, raw BLOB, favorite INTEGER, recent INTEGER, stamp INTEGER)""")

    def ingest(self, meta, favorite, sha=b"", update=False):
        entry = sticker_message(meta, sha)
        if not entry:
            return
        key, raw = entry
        if update and not favorite:
            self.remove(key, favorite=True)
            return
        self.db.execute("""INSERT INTO phone_stickers VALUES(?,?,?,?,?)
            ON CONFLICT(digest) DO UPDATE SET raw=excluded.raw,
            favorite=max(favorite,excluded.favorite),recent=max(recent,excluded.recent),
            stamp=max(stamp,excluded.stamp)""",
            (key, raw, int(favorite), int(not favorite), getattr(meta, "lastStickerSentTS", 0) or 0))

    def history(self, sync):
        for meta in sync.favoriteStickers:
            self.ingest(meta, True)
        for meta in sync.recentStickers:
            self.ingest(meta, False)

    def change(self, event):
        if len(event.Index) < 2:
            return False
        action, sha = event.Index[:2]
        with self.db:
            if action == "favoriteSticker" and event.Action.HasField("stickerAction"):
                sticker = event.Action.stickerAction
                self.ingest(sticker, sticker.isFavorite, digest(sha), True)
            elif action == "removeRecentSticker" and digest(sha):
                self.remove(digest(sha).hex(), favorite=False)
            else:
                return False
        return True

    def remove(self, key, favorite):
        field = "favorite" if favorite else "recent"
        self.db.execute(f"UPDATE phone_stickers SET {field}=0 WHERE digest=?", (key,))
        if self.db.execute("DELETE FROM phone_stickers WHERE digest=? AND favorite=0 AND recent=0", (key,)).rowcount:
            self.path(key).unlink(missing_ok=True)

    def path(self, key):
        return self.store.media / ("phone-" + key + ".webp")

    def list(self):
        from neonize.proto.waE2E.WAWebProtobufsE2E_pb2 import Message
        from google.protobuf.message import DecodeError
        records = {}
        for row in self.db.execute("SELECT * FROM phone_stickers ORDER BY favorite DESC,stamp DESC,rowid"):
            key = row["digest"]
            records[key] = dict(raw=row["raw"], favorite=bool(row["favorite"]), recent=bool(row["recent"]),
                                chat=False, local=self.path(key))
        # Covers sessions linked before the catalog existed, without a second pairing.
        rows = self.db.execute("""SELECT raw,local,mine FROM messages WHERE kind='sticker' AND expires=0
                                  ORDER BY stamp DESC,seq DESC""")
        for row in rows:
            try:
                msg = Message.FromString(row["raw"] or b"")
                for wrapper in ("documentWithCaptionMessage","editedMessage"):
                    if msg.HasField(wrapper):
                        msg = getattr(msg, wrapper).message
                entry = sticker_message(msg.stickerMessage)
                local = Path(row["local"]) if row["local"] else None
                if entry:
                    key, raw = entry
                elif local and local.is_file() and local.stat().st_size <= MAX_STICKER:
                    key, raw = hashlib.sha256(local.read_bytes()).hexdigest(), b""
                else:
                    continue
                data = records.setdefault(key, dict(raw=raw, favorite=False, recent=False, chat=True,
                                                    local=self.path(key)))
                data["chat"] = True
                data["recent"] |= bool(row["mine"])
                if local and local.is_file():
                    data["local"] = local
            except (DecodeError, OSError):
                continue
        for old in self.store.media.glob("phone-*.webp"):
            if old.stem[6:] not in records:
                old.unlink(missing_ok=True)
        self.catalog = records
        return [dict(key=key, favorite=item["favorite"], recent=item["recent"], chat=item["chat"],
                     source=url(item["local"]) if item["local"].is_file() else "")
                for key, item in records.items()]

    def copy(self, key, target):
        from whatsapp_media import private_write
        item = self.catalog.get(key)
        if not item or not item["local"].is_file():
            raise ValueError("Descarga el sticker antes de enviarlo.")
        private_write(target, verified(item["local"].read_bytes(), key))
        return str(target)
