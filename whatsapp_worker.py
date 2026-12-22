"""Own the private chat index, session state and read receipts on a QThread."""
import fcntl
import logging
from pathlib import Path
import re
import threading
import time
import uuid

from PyQt6.QtCore import QCoreApplication, QObject, QThread, QTimer, Qt, pyqtSignal, pyqtSlot

import whatsapp_media as media
import whatsapp_stickers as stickers
import whatsapp_transport as transport
from whatsapp_store import ChatStore, LABELS, cache_key, from_event, jid_object, jid_text, phone_jid, timestamp, url
from threads import enqueue


class WhatsAppWorker(QObject):
    output = pyqtSignal(str, object)
    network = pyqtSignal(int, str, object)

    def __init__(self, root, factory=transport.Connection):
        super().__init__()
        self.root = Path(root).expanduser().absolute()
        self.factory = factory
        self.network.connect(self.receive, Qt.ConnectionType.QueuedConnection)
        self.generation = 0
        self.connection = self.store = self.lock = None
        self.linked = self.online = self.active = False
        self.chat = self.me = self.phone = ""
        self.pair_requested = False
        self.limit = 60
        self.typing = {}
        self.avatars = {}
        self.downloads = set()
        self.shelf_open = False
        self.recorder = None
        self.draft = None
        self.retry_delay = 2

    def timer(self, ms, callback, single=True):
        timer = QTimer(self)
        timer.setSingleShot(single)
        timer.setInterval(ms)
        timer.timeout.connect(callback)
        return timer

    @pyqtSlot()
    def start(self):
        self.expiry = self.timer(30000, self.purge, False)
        self.reconnect = self.timer(2000, self.retry)
        self.timeout = self.timer(24000, self.expired)
        self.stale = self.timer(1000, self.expire_typing, False)
        self.sync = self.timer(55, self.refresh)
        try:
            self.root.mkdir(parents=True, exist_ok=True, mode=0o700)
            self.lock = (self.root / "session.lock").open("a")
            fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.store = ChatStore(self.root)
            self.linked = transport.has_session(self.root)
            self.expiry.start()
            if self.linked:
                self.refresh()
                self.connect()
            else:
                self.store.clear()
                self.state("idle")
        except BlockingIOError:
            self.state("error", "WhatsApp ya está abierto en otra sesión de BeyondOS.")
        except Exception:
            self.state("error", "No se pudo abrir la carpeta privada de WhatsApp.")

    def state(self, phase, text="", qr="", code=""):
        self.output.emit("state", {"phase": phase, "info": text, "qr": qr, "code": code,
                                   "linked": self.linked, "online": self.online})

    def fail(self, text):
        self.output.emit("error", text)

    def disconnect(self):
        self.generation += 1
        self.online = self.pair_requested = False
        self.phone = ""
        self.timeout.stop()
        self.reconnect.stop()
        if self.connection:
            self.connection.stop()
            self.connection = None
        self.avatars.clear()
        self.downloads.clear()
        self.typing.clear()
        self.stale.stop()
        self.stop_record(True)

    def connect(self, number=""):
        self.disconnect()
        generation = self.generation
        if number:
            self.phone = phone_jid(number).split("@")[0]
        self.state("connecting", "Conectando…")
        try:
            self.connection = self.factory(
                self.root, lambda kind, data: self.network.emit(generation, kind, data))
            self.timeout.start(28000)
        except (ImportError, OSError):
            self.state("error", "Falta neonize o una dependencia multimedia. Revisa la instalación.")
        except Exception:
            self.state("error", "No se pudo iniciar WhatsApp.")

    def retry(self):
        if self.linked and not self.online:
            self.connect()

    def expired(self):
        self.disconnect()
        if self.linked:
            self.state("offline", "Sin conexión. Reintentando…")
            self.reconnect.start(self.retry_delay * 1000)
            self.retry_delay = min(120, self.retry_delay * 2)
        else:
            self.state("error", "La vinculación ha caducado. Solicita un código nuevo.")

    def logout(self):
        self.disconnect()
        self.linked = False
        self.chat = self.me = ""
        self.store.clear()
        self.output.emit("clear", None)
        self.state("idle", "Se cerró la sesión de este dispositivo.")

    @pyqtSlot(str, object)
    def command(self, name, data):
        try:
            if name == "shutdown":
                self.disconnect()
                self.expiry.stop()
                self.sync.stop()
                if self.store:
                    self.store.close()
                    self.store = None
                if self.lock:
                    self.lock.close()
                self.moveToThread(QCoreApplication.instance().thread())
                QThread.currentThread().quit()
                return
            if name == "reply":
                chat, body = data
                try:
                    rows = self.store.contacts(chat) if chat and self.store and self.online else []
                    if rows and rows[0]["unread"] and 0 < len(body) <= 4096:
                        self.send({"chat":chat, "text":body, "quote":"", "kind":"text"}, quick=True)
                        return
                except Exception:
                    if self.store:
                        self.store.db.rollback()
                self.output.emit("reply", (chat, False))
                return
            if not self.store:
                self.fail("Sesión local no disponible.")
            elif name == "connect":
                if not self.online:
                    self.connect("" if self.linked else data)
            elif name == "cancel" and not self.linked:
                self.disconnect()
                self.state("idle")
            elif name == "logout" and self.online:
                self.connection.call("logout", lambda client: client.logout())
            elif name == "logout":
                self.fail("Conéctate a internet para desvincular este equipo.")
            elif name == "dismiss":
                with self.store.db:
                    self.store.db.executemany(
                        "INSERT OR IGNORE INTO dismissed SELECT chat FROM chats WHERE chat=? AND unread=?",
                        [(item["chat"], item["unread"]) for item in data])
                self.refresh()
            elif name == "alias" and self.chat and data[0] == self.chat:
                self.store.set_alias(self.chat, data[1])
                self.refresh()
            elif name == "option" and self.linked:
                chat, option, value = data
                self.store.set_option(chat, option, value)
                self.refresh_contacts()
                if option == "draft":
                    self.output.emit("saved", (chat, value))
            elif name == "find" and self.chat and self.chat == data[0]:
                chat, token, term, starred = data
                self.output.emit("found", (chat, token, self.store.find(chat, term, starred)))
            elif name == "star" and self.chat and self.chat == data[0]:
                self.store.star(*data)
                self.timeline()
            elif name == "react" and self.chat and self.chat == data[0]:
                chat, mid, emoji = data
                row = self.store.get(chat, mid)
                if not self.active or not self.online:
                    self.fail("Necesitás conexión para reaccionar.")
                elif (row and row["kind"] != "viewOnce" and not row["expires"] and
                      (not row["mine"] or row["status"] > 0) and emoji in ("", "👍", "❤️", "😂", "😮", "😢", "🙏")):
                    author = self.me if row["mine"] else row["author"]
                    if not author or author.endswith("@g.us"):
                        self.fail("No se pudo identificar al autor del mensaje.")
                    else:
                        self.connection.call("reaction", transport.react, chat, author, mid, emoji, pool="waSend",
                                             context=(chat, mid, emoji, int(time.time()*1000)))
                else:
                    self.fail("No se puede reaccionar a este mensaje.")
            elif name == "view":
                self.view(*data)
            elif name == "new":
                chat = phone_jid(data)
                self.store.ensure(chat)
                self.store.db.commit()
                self.refresh()
                self.output.emit("open", chat)
            elif name == "older" and self.chat:
                self.limit += 60
                self.timeline()
            elif name == "avatar":
                self.request_avatar(data)
            elif name == "typing" and self.online and self.active and self.chat:
                self.connection.call("", transport.typing, self.chat, data, False)
            elif name == "send":
                self.send(data)
            elif name == "shelf":
                self.shelf_open = data
                if data:
                    self.refresh_stickers()
            elif name == "sticker":
                item = self.store.stickers.catalog.get(data)
                if self.online and self.shelf_open and item and item["raw"] and data not in self.downloads:
                    self.downloads.add(data)
                    self.connection.call("sticker", stickers.fetch, data, item["raw"],
                                         pool="waTransfer", context=data)
            elif name == "video" and data and data == self.chat:
                if data.endswith("@lid") and self.online:
                    self.connection.call("phone", transport.phone_address, data, context=data)
                else:
                    self.video_target(data, data)
            elif name == "download":
                self.download(data)
            elif name == "record":
                self.record()
            elif name == "stop":
                self.stop_record(data)
        except ValueError as error:
            self.fail(str(error))
        except Exception as error:
            logging.warning("WhatsApp command %s failed (%s)", name, type(error).__name__)
            self.fail("No se pudo completar la operación.")
            if name == "shutdown":
                QThread.currentThread().quit()

    @pyqtSlot(int, str, object)
    def receive(self, generation, kind, event):
        if not self.store or generation != self.generation:
            return
        try:
            self.handle(kind, event)
        except Exception as error:
            logging.warning("WhatsApp event %s failed (%s)", kind, type(error).__name__)
            self.store.db.rollback()
            self.fail("No se pudo procesar un cambio de WhatsApp.")

    def refresh_stickers(self):
        if self.shelf_open:
            self.output.emit("stickers", self.store.stickers.list())

    def video_target(self, chat, address):
        if self.chat != chat:
            return
        match = re.fullmatch(r"([1-9][0-9]{6,14})@s\.whatsapp\.net", address)
        phone = match[1] if match else ""
        self.output.emit("video", (chat, phone, media.qr_image("https://wa.me/" + phone) if phone else ""))

    def handle(self, kind, event):
        if kind == "qr":
            if self.linked:
                # A new QR on a formerly linked connection means the session was revoked.
                self.logout()
            elif self.phone:
                if not self.pair_requested:
                    self.pair_requested = True
                    self.connection.call("code", lambda client, number: client.PairPhone(number, True), self.phone)
            else:
                self.timeout.start(65000)
                self.state("qr", qr=media.qr_image(event))
        elif kind == "done:code" and not self.linked:
            token = re.sub(r"[\s-]", "", event[1])
            if not re.fullmatch("[A-Za-z0-9]{8}", token):
                self.handle("failure:code", None)
                return
            self.timeout.start(160000)
            self.state("code", code=token[:4] + " – " + token[4:])
        elif kind == "failure:code":
            self.disconnect()
            self.state("error", "No se pudo generar el código. Comprueba tu número e inténtalo de nuevo.")
        elif kind == "pair":
            if event.Status == 2:
                self.linked = True
                self.phone = ""
                self.state("sync", "Sincronizando el dispositivo…")
                self.timeout.start(35000)
            else:
                self.disconnect()
                self.state("error", "WhatsApp rechazó la vinculación.")
        elif kind == "online":
            self.linked = self.online = True
            self.phone = ""
            self.timeout.stop()
            self.reconnect.stop()
            self.retry_delay = 2
            self.state("online")
            self.connection.call("me", lambda client: jid_text(client.get_me().JID))
            self.connection.call("", transport.available)
            self.connection.call("names", transport.contacts)
            missing = self.store.unresolved()
            if missing:
                self.connection.call("addresses", transport.address_book, missing)
            if self.active and self.chat:
                self.seen()
        elif kind in ("logout", "done:logout") or (kind == "failure" and event.Reason == 2):
            self.logout()
        elif kind == "failure:logout":
            self.fail("No se pudo desvincular. Comprueba tu conexión o hazlo desde el teléfono.")
        elif kind in ("limited", "outdated", "replaced") or (kind == "failure" and event.Reason == 3):
            self.disconnect()
            self.state("error", {"outdated": "Actualiza neonize para volver a conectar.",
                                 "replaced": "Otra conexión ha sustituido a esta sesión."}.get(
                                     kind, "WhatsApp ha restringido temporalmente la conexión."))
        elif kind in ("ended", "failure"):
            self.expired()
        elif kind == "offline" and self.linked:
            self.online = False
            self.state("offline", "Reconectando…")
            # Give whatsmeow's own auto-reconnect time before replacing the socket.
            self.timeout.start(26000)
        elif kind == "done:me":
            self.me = event[1]
        elif kind == "contactsChanged":
            self.connection.call("names", transport.contacts)
        elif kind == "done:names":
            # A linked device may supply an empty or partial directory while
            # history is still arriving. Keep previously resolved names.
            with self.store.db:
                self.store.db.executemany("INSERT OR REPLACE INTO directory VALUES (?,?)", event[1].items())
            self.schedule()
        elif kind == "done:addresses":
            with self.store.db:
                for lid, phone in event[1].items():
                    self.store.associate(lid, phone)
            self.schedule()
        elif kind == "name":
            with self.store.db:
                self.store.associate(jid_text(event.JID), jid_text(event.JIDAlt))
                self.store.add_name(jid_text(event.JID), event.NewPushName)
                self.store.add_name(jid_text(event.JIDAlt), event.NewPushName)
            self.schedule()
        elif kind == "history":
            self.store.history(event.Data, self.me)
            self.refresh_stickers()
            self.schedule()
        elif kind == "stickerState":
            if self.store.stickers.change(event):
                self.refresh_stickers()
        elif kind == "done:sticker":
            key, payload = event
            self.downloads.discard(key)
            item = self.store.stickers.catalog.get(key)
            if item:
                path = self.store.stickers.path(key)
                media.private_write(path, payload)
                item["local"] = path
                self.output.emit("preview", (key, url(path)))
        elif kind == "failure:sticker":
            self.downloads.discard(event)
            self.output.emit("preview", (event, ""))
        elif kind == "message":
            self.incoming(event)
        elif kind == "receipt":
            chat = jid_text(event.MessageSource.Chat)
            if event.Type in (1, 4, 6):
                self.store.receipt(chat, event.MessageIDs, 2 if event.Type == 1 else 3)
                if self.chat == chat:
                    self.schedule()
            elif event.Type in (5, 7):
                self.store.mark_seen(chat)
                self.schedule()
        elif kind == "seen" and event.Action.read:
            self.store.mark_seen(jid_text(event.JID))
            self.schedule()
        elif kind == "delete":
            self.store.remove(jid_text(event.ChatJID), event.MessageID)
            self.refresh_stickers()
            self.schedule()
        elif kind == "deleteChat":
            self.store.remove_chat(jid_text(event.JID), timestamp(event.Timestamp))
            self.refresh_stickers()
            self.schedule()
        elif kind == "typing":
            chat = jid_text(event.MessageSource.Chat)
            if event.State == 1:
                self.typing[chat] = (time.monotonic() + 6, "grabando audio…" if event.Media == 2 else "escribiendo…")
                if not self.stale.isActive():
                    self.stale.start()
            else:
                self.typing.pop(chat, None)
            self.schedule()
        elif kind in ("done:avatar", "failure:avatar", "picture"):
            self.update_avatar(kind, event)
        elif kind == "done:phone":
            self.video_target(*event)
        elif kind == "failure:phone":
            self.video_target(event, "")
        elif kind in ("call", "callEnd"):
            meta = getattr(event, "basicCallMeta", None) or event.CallMeta
            if meta.callID:
                self.output.emit("call", (meta.callID, kind == "call"))
        elif kind == "done:reaction":
            (chat, mid, emoji, stamp), _ = event
            with self.store.db:
                self.store.react(chat, mid, "self", emoji, stamp)
            if self.chat == chat:
                self.timeline()
        elif kind == "failure:reaction":
            self.fail("No se pudo enviar la reacción.")
        elif kind in ("done:send", "done:reply"):
            (chat, pending), response = event
            self.store.confirm(chat, pending, response)
            if kind == "done:reply":
                self.output.emit("reply", (chat, True))
            self.schedule()
        elif kind in ("failure:send", "failure:reply"):
            self.store.failed(*event)
            if kind == "failure:reply":
                self.output.emit("reply", (event[0], False))
            else:
                self.fail("No se pudo enviar el mensaje.")
            self.schedule()
        elif kind == "done:download":
            (chat, mid), (extension, payload) = event
            self.downloads.discard((chat, mid))
            if self.store.get(chat, mid):
                path = self.store.media / (cache_key(chat, mid) + extension)
                media.private_write(path, payload)
                self.store.save_download(chat, mid, path)
                self.timeline()
        elif kind == "failure:download":
            self.downloads.discard(event)
            self.fail("No se pudo descargar el archivo. Puede haber caducado o superar los 64 MB.")
        elif kind == "level" and self.recorder:
            self.output.emit("record", {"phase": "recording", "seconds": int(event[0]), "wave": event[1]})
        elif kind == "voice":
            self.finish_record(event)

    def incoming(self, event):
        info = event.Info
        target = jid_text(info.MessageSource.Chat)
        proto = event.Message.protocolMessage
        if event.Message.HasField("protocolMessage") and proto.type == 0 and proto.key.ID:
            self.store.remove(target, proto.key.ID)
            self.schedule()
            return
        edit = proto if event.Message.HasField("protocolMessage") and proto.type == 14 and proto.key.ID else None
        if not edit and event.Message.HasField("editedMessage"):
            inner = event.Message.editedMessage.message.protocolMessage
            edit = inner if inner.key.ID and inner.HasField("editedMessage") else None
        if edit and edit.HasField("editedMessage"):
            with self.store.db:
                changed = self.store.edit(target, edit.key.ID, edit.editedMessage)
            if changed:
                self.schedule()
                if self.chat == target:
                    self.timeline()
            return
        row = from_event(event)
        if not row:
            return
        chat = row["chat"]
        viewing = self.active and self.chat == chat
        with self.store.db:
            if not chat.endswith("@g.us"):
                src = info.MessageSource
                self.store.associate(chat, jid_text(src.RecipientAlt if row["mine"] else src.SenderAlt))
            if row["kind"] == "reaction":
                self.store.put(row)
                self.schedule()
                return
            if not self.store.put(row, unread=not viewing):
                return
        self.typing.pop(chat, None)
        if row["kind"] == "sticker":
            self.refresh_stickers()
        if not row["mine"]:
            if viewing:
                self.seen()
            else:
                contact = self.store.contacts(chat)[0]
                contact.pop("draft", None)
                contact.pop("style", None)
                self.output.emit("notification", contact)
        self.schedule()

    def expire_typing(self):
        now = time.monotonic()
        old = len(self.typing)
        self.typing = {k: v for k, v in self.typing.items() if v[0] > now}
        if not self.typing:
            self.stale.stop()
        if old != len(self.typing):
            self.schedule()

    def purge(self):
        if self.store and self.store.purge():
            self.schedule()

    def view(self, active, chat):
        changed = self.chat != chat
        if changed or not active:
            self.stop_record(True)
            if self.online and self.chat and self.active:
                self.connection.call("", transport.typing, self.chat, False, False)
        if chat and not self.store.contacts(chat):
            chat = ""
        self.active, self.chat = active, chat
        if changed:
            self.limit = 60
        if active and chat:
            if self.online:
                self.connection.call("", lambda client, jid: client.subscribe_presence(jid_object(jid)), chat)
                self.seen()
            self.request_avatar(chat)
        self.refresh()

    def seen(self):
        grouped = self.store.mark_seen(self.chat)
        if grouped:
            self.connection.call("", transport.mark_read, self.chat, grouped)

    def schedule(self):
        if not self.sync.isActive():
            self.sync.start()

    def refresh(self):
        self.sync.stop()
        self.refresh_contacts()
        self.timeline()

    def refresh_contacts(self):
        people = self.store.contacts()
        for person in people:
            if person["chat"] in self.typing:
                person["typing"] = self.typing[person["chat"]][1]
        self.output.emit("chats", people)

    def timeline(self):
        if self.chat:
            rows = self.store.timeline(self.chat, self.limit + 1)
            self.output.emit("messages", (self.chat, rows[-self.limit:], len(rows) > self.limit))

    def request_avatar(self, chat):
        if not self.online or not self.active or self.avatars.get(chat, 0) > time.time():
            return
        path = self.store.media / (cache_key("avatar", chat) + ".png")
        if path.is_file() and time.time() - path.stat().st_mtime < 86400:
            self.avatars[chat] = path.stat().st_mtime + 86400
            return
        if self.store.contacts(chat):
            self.avatars[chat] = time.time() + 3600
            self.connection.call("avatar", media.avatar, chat, pool="waTransfer", context=chat)

    def update_avatar(self, kind, event):
        if kind == "failure:avatar":
            return
        if kind == "picture":
            chat = jid_text(event.JID)
            self.avatars.pop(chat, None)
            path = self.store.media / (cache_key("avatar", chat) + ".png")
            path.unlink(missing_ok=True)
            self.store.set_avatar(chat, "")
            if not event.Remove:
                self.request_avatar(chat)
        else:
            chat, payload = event
            if not payload:
                return
            path = self.store.media / (cache_key("avatar", chat) + ".png")
            media.private_write(path, payload)
            self.store.set_avatar(chat, path)
        self.schedule()

    def send(self, data, quick=False):
        if not self.online or (not quick and (not self.active or not self.chat or data["chat"] != self.chat)):
            self.fail("Abre el chat y comprueba tu conexión para enviar.")
            return
        chat = data["chat"]
        quoted = self.store.quoted(chat, data["quote"])
        original = self.store.get(chat, data["quote"]) if quoted else None
        kind = data["kind"]
        body = data.get("text", "").strip()
        if len(body) > 4096 or (kind == "text" and not body):
            self.fail("El mensaje debe tener entre 1 y 4096 caracteres.")
            return
        pending = "local-" + uuid.uuid4().hex
        row = {"chat": chat, "mid": pending, "author": self.me or chat, "mine": True,
               "stamp": int(time.time()), "status": 0, "kind": kind, "body": body}
        if original:
            row["reply"] = (original["body"] or LABELS.get(original["kind"], "Mensaje"))[:250]
        if kind == "voice":
            if not self.draft:
                self.fail("No hay ninguna nota de voz grabada para enviar.")
                return
            row.update(self.draft)
            self.draft = None
            self.output.emit("record", {})
        elif kind == "photo" and data.get("image") is not None:
            image = data["image"]
            path = self.store.media / (pending + ".jpg")
            if image.isNull() or not image.save(str(path), "JPEG", 93):
                self.fail("No se pudo guardar la edición.")
                return
            row["local"] = str(path)
        elif kind == "sticker" and data.get("key"):
            row["local"] = self.store.stickers.copy(data["key"], self.store.media / (pending + ".webp"))
        elif kind == "sticker":
            row["local"] = media.sticker_file(data.get("path", ""), self.store.media / (pending + ".webp"),
                                               data.get("image"))
        elif kind in ("photo", "video"):
            row["local"] = str(media.media_file(data["path"], kind))
        elif kind != "text":
            return
        with self.store.db:
            self.store.put(row)
        self.connection.call("reply" if quick else "send", media.send, row, quoted, pool="waSend", context=(chat, pending))
        if not quick:
            self.output.emit("accepted", chat)
        self.refresh()

    def download(self, mid):
        key = (self.chat, mid)
        if not self.active or not self.online or key in self.downloads:
            return
        item = self.store.get(*key)
        if item and item["raw"] and item["kind"] in ("photo", "video", "audio", "voice", "sticker"):
            self.downloads.add(key)
            self.connection.call("download", media.download, item["raw"], item["kind"],
                                 pool="waTransfer", context=key)

    def record(self):
        if self.recorder or self.draft or not self.active or not self.chat or not self.online:
            return
        stop, cancel = threading.Event(), threading.Event()
        self.recorder = (stop, cancel)
        self.output.emit("record", {"phase": "recording", "seconds": 0, "wave": []})
        self.connection.call("", transport.typing, self.chat, True, True)
        generation = self.generation

        def work():
            def level(seconds, wave):
                self.network.emit(generation, "level", (seconds, wave))
            try:
                value = media.record(stop, cancel, level)
            except Exception:
                value = False
            self.network.emit(generation, "voice", (stop, value))
        enqueue(work, pool="capture")

    def stop_record(self, discard):
        if self.recorder:
            stop, cancel = self.recorder
            if discard:
                cancel.set()
                self.recorder = None
            stop.set()
            if self.online:
                self.connection.call("", transport.typing, self.chat, False, True)
        if discard:
            if self.draft:
                path = Path(self.draft["local"])
                path.unlink(missing_ok=True)
                path.with_suffix(".wav").unlink(missing_ok=True)
                self.draft = None
            self.output.emit("record", {})

    def finish_record(self, event):
        if not self.recorder or self.recorder[0] != event[0]:
            return
        self.recorder = None
        if not event[1]:
            self.fail("Comprueba el micrófono y graba al menos medio segundo.")
            self.output.emit("record", {})
            return
        data, playback, seconds, wave = event[1]
        path = self.store.media / (uuid.uuid4().hex + ".ogg")
        media.private_write(path, data)
        self.draft = {"local": str(path), "seconds": seconds, "wave": wave}
        if playback:
            path = path.with_suffix(".wav")
            media.private_write(path, playback)
        self.output.emit("record", {"phase": "ready", "seconds": seconds, "wave": wave, "url": url(path)})
