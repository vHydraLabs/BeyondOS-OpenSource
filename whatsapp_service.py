"""Native QML facade. The GUI thread only updates models and dispatches commands."""
from pathlib import Path
from whatsapp_store import fold

from PyQt6.QtCore import (QAbstractListModel, QModelIndex, QObject, QSortFilterProxyModel,
                          QThread, Qt, pyqtProperty, pyqtSignal, pyqtSlot)
from PyQt6.QtCore import QTimer
from PyQt6.QtGui import QImage

from whatsapp_worker import WhatsAppWorker


class Rows(QAbstractListModel):
    """Keyed list. An incoming receipt mustn't recreate the visible delegates."""
    def __init__(self, key, roles, parent):
        super().__init__(parent)
        self.key = key
        self.rows = []
        self.roles = {i: name for i, name in enumerate(roles.split(), int(Qt.ItemDataRole.UserRole) + 1)}
        self.names = {i: name.encode() for i, name in self.roles.items()}

    def roleNames(self):
        return self.names

    def rowCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self.rows)

    def data(self, index, role):
        if not index.isValid() or index.row() >= len(self.rows) or role not in self.roles:
            return None
        return self.rows[index.row()].get(self.roles[role])

    def replace(self, rows):
        self.beginResetModel()
        self.rows = list(rows)
        self.endResetModel()

    def update(self, rows):
        if not self.rows or not rows or abs(len(self.rows) - len(rows)) > 100:
            if self.rows != rows:
                self.replace(rows)
            return
        root = QModelIndex()
        key = self.key
        wanted = {row[key] for row in rows}
        for index in range(len(self.rows) - 1, -1, -1):
            if self.rows[index][key] not in wanted:
                self.beginRemoveRows(root, index, index)
                self.rows.pop(index)
                self.endRemoveRows()
        keys = [row[key] for row in self.rows]
        have = set(keys)
        for index, incoming in enumerate(rows):
            target = incoming[key]
            if target not in have:
                self.beginInsertRows(root, index, index)
                self.rows.insert(index, incoming)
                keys.insert(index, target)
                self.endInsertRows()
                continue
            if keys[index] != target:
                old = keys.index(target, index + 1)
                self.beginMoveRows(root, old, old, root, index)
                self.rows.insert(index, self.rows.pop(old))
                keys.insert(index, keys.pop(old))
                self.endMoveRows()
            if incoming != self.rows[index]:
                changed = [role for role, name in self.roles.items()
                           if incoming.get(name) != self.rows[index].get(name)]
                self.rows[index] = incoming
                current = self.index(index)
                self.dataChanged.emit(current, current, changed)


class ChatSearch(QSortFilterProxyModel):
    def __init__(self, model, parent):
        super().__init__(parent)
        self.query = ""
        self.category = 0
        self.setSourceModel(model)

    def filterAcceptsRow(self, row, _parent):
        item = self.sourceModel().rows[row]
        if self.category == 1 and not item["unread"]:
            return False
        if self.category == 3 and not item.get("pinned"):
            return False
        if self.category == 2 and not item["chat"].endswith("@g.us"):
            return False
        return self.query in item["lookup"]

    def search(self, text):
        term = fold(text.strip())
        if term != self.query:
            self.query = term
            self.invalidateFilter()


class WhatsAppService(QObject):
    command = pyqtSignal(str, object)
    stateChanged = pyqtSignal()
    recordChanged = pyqtSignal()
    unreadChanged = pyqtSignal()
    contactChanged = pyqtSignal()
    timelineChanged = pyqtSignal()
    inboxChanged = pyqtSignal("QVariantList")
    replyResult = pyqtSignal(str, bool)
    notification = pyqtSignal("QVariantMap")
    error = pyqtSignal(str)
    openChat = pyqtSignal(str)
    accepted = pyqtSignal(str)
    scrollToEnd = pyqtSignal()
    matches = pyqtSignal(int, "QVariantList")
    videoReady = pyqtSignal(str, str)
    incomingCallChanged = pyqtSignal()
    stickersReady = pyqtSignal("QVariantList")
    stickerPreview = pyqtSignal(str, str)

    def __init__(self, root=None, **kwargs):
        super().__init__()
        self.contacts = Rows("chat", "chat chatName avatar unread preview updated timeLabel typing lookup pinned draft", self)
        self.filtered = ChatSearch(self.contacts, self)
        self.items = Rows("seq", "seq chat mid author sender body kind mine stamp status reply mediaUrl wave seconds clock day starred temporary reactions own edited original", self)
        self._state = {"phase": "idle", "linked": False, "online": False, "qr": "", "code": "", "info": ""}
        self._more = self._active = self._closing = False
        self.access = lambda key: True
        self._record = {}
        self._current = ""
        self._phone = ""
        self._call = ""
        self._ring = QTimer(self)
        self._ring.setSingleShot(True)
        self._ring.timeout.connect(self.dismissCall)
        self._contact = {}
        self._unread = 0
        self._find_token = 0
        self._pending_drafts = {}
        self._inbox = []
        self.thread_io = QThread(self)
        self.thread_io.setObjectName("BeyondOS-WhatsApp")
        self.worker = WhatsAppWorker(root or Path.home() / ".local/share/beyondos/whatsapp", **kwargs)
        self.worker.moveToThread(self.thread_io)
        self.thread_io.started.connect(self.worker.start)
        self.command.connect(self.worker.command)
        self.worker.output.connect(self.receive)
        self.thread_io.start(QThread.Priority.LowPriority)

    @pyqtProperty(QObject, constant=True)
    def chats(self):
        return self.filtered

    @pyqtProperty(QObject, constant=True)
    def messages(self):
        return self.items

    @pyqtProperty("QVariantMap", notify=stateChanged)
    def state(self):
        return self._state

    @pyqtProperty("QVariantMap", notify=recordChanged)
    def voice(self):
        return self._record

    @pyqtProperty("QVariantMap", notify=contactChanged)
    def contact(self):
        return self._contact

    @pyqtProperty(bool, notify=timelineChanged)
    def hasOlder(self):
        return self._more

    @pyqtProperty("QVariantList", notify=inboxChanged)
    def inbox(self):
        return self._inbox

    @pyqtProperty(int, notify=unreadChanged)
    def unread(self):
        return self._unread

    @pyqtSlot(str, object)
    def receive(self, kind, event):
        if self._closing:
            return
        if kind == "state":
            self._state = event
            if not event["online"]:
                self.dismissCall()
            self.stateChanged.emit()
        elif kind == "call":
            key, ringing = event
            if ringing:
                self._call = key
                self._ring.start(45000)
                self.incomingCallChanged.emit()
            elif key == self._call:
                self.dismissCall()
        elif kind == "video":
            chat, phone, qr = event
            if chat == self._current:
                self._phone = phone
                self.videoReady.emit(chat, qr)
        elif kind == "stickers":
            self.stickersReady.emit(event)
        elif kind == "preview":
            self.stickerPreview.emit(*event)
        elif kind == "chats":
            for entry in event:
                entry["lookup"] = fold(" ".join([entry["chatName"], entry.get("phone", "").split("@")[0], entry["chat"].split("@")[0], entry["preview"]]))
            self.contacts.update(sorted(event, key=lambda item: not item.get("pinned", False)))
            inbox = [{k: row[k] for k in ("chat", "chatName", "preview", "updated", "unread")}
                     for row in event if row["unread"] and not row.get("hidden")][:80]
            if inbox != self._inbox:
                self._inbox = inbox
                self.inboxChanged.emit(inbox)
            self._update_contact()
            count = sum(item["unread"] for item in event)
            if count != self._unread:
                self._unread = count
                self.unreadChanged.emit()
        elif kind == "found":
            chat, token, rows = event
            if chat == self._current and token == self._find_token:
                self.matches.emit(token, rows)
        elif kind == "saved":
            chat, text = event
            if self._pending_drafts.get(chat) == text:
                self._pending_drafts.pop(chat, None)
        elif kind == "messages":
            chat, messages, more = event
            if chat == self._current:
                previous = self.items.rows[-1]["seq"] if self.items.rows else None
                self.items.update(messages)
                self._more = more
                self.timelineChanged.emit()
                if messages and (not previous or (messages[-1]["seq"] != previous and messages[-1]["mine"])):
                    self.scrollToEnd.emit()
        elif kind == "reply":
            self.replyResult.emit(*event)
        elif kind == "notification":
            self.notification.emit(event)
        elif kind == "record":
            self._record = event
            self.recordChanged.emit()
        elif kind == "accepted":
            self.accepted.emit(event)
        elif kind == "error":
            self.error.emit(event)
        elif kind == "open":
            self.openChat.emit(event)
        elif kind == "clear":
            self._pending_drafts.clear()
            self._find_token += 1
            self._unread = 0
            self._more = False
            self._current = ""
            self.contacts.replace([])
            self._inbox = []
            self.inboxChanged.emit([])
            self.items.replace([])
            self._update_contact()
            self.filtered.search("")
            self.unreadChanged.emit()
            self.timelineChanged.emit()

    def _update_contact(self):
        item = next((entry for entry in self.contacts.rows if entry["chat"] == self._current), {})
        if self._contact != item:
            self._contact = item
            self.contactChanged.emit()

    @pyqtSlot(str)
    def search(self, text):
        self.filtered.search(text)

    @pyqtSlot(str)
    def link(self, phone):
        self.command.emit("connect", phone)

    @pyqtSlot()
    def cancelLink(self):
        self.command.emit("cancel", None)

    @pyqtSlot()
    def unlink(self):
        self.command.emit("logout", None)

    @pyqtSlot(bool, str)
    def view(self, active, chat):
        if self._closing:
            return
        if chat != self._current:
            self._phone = ""
            self._current = chat
            self.items.replace([])
            self._more = False
            self.timelineChanged.emit()
            self._update_contact()
        self._active = active
        self.command.emit("view", (active, chat))

    @pyqtProperty(bool, notify=incomingCallChanged)
    def incomingCall(self):
        return bool(self._call)

    @pyqtSlot()
    def dismissCall(self):
        if self._call:
            self._call = ""
            self._ring.stop()
            self.incomingCallChanged.emit()

    @pyqtSlot(str, "QVariantMap")
    def chatStyle(self, chat, values):
        self.command.emit("option", (chat, "style", values))

    @pyqtSlot(str, bool)
    def pin(self, chat, value):
        self.command.emit("option", (chat, "pinned", value))

    @pyqtSlot(str, str)
    def saveDraft(self, chat, text):
        if chat and not self._closing:
            self._pending_drafts[chat] = text[:4096]
            self.command.emit("option", (chat, "draft", text[:4096]))

    @pyqtSlot(str, result=str)
    def draft(self, chat):
        if chat in self._pending_drafts:
            return self._pending_drafts[chat]
        return next((row.get("draft", "") for row in self.contacts.rows if row["chat"] == chat), "")

    @pyqtSlot(str, bool, result=int)
    def findMessages(self, query, starred):
        self._find_token += 1
        self.command.emit("find", (self._current, self._find_token, query, starred))
        return self._find_token

    @pyqtSlot(str, bool)
    def star(self, mid, value):
        self.command.emit("star", (self._current, mid, value))

    @pyqtSlot(str, str)
    def react(self, mid, emoji):
        self.command.emit("react", (self._current, mid, emoji))

    @pyqtSlot(str, str)
    def setAlias(self, chat, text):
        self.command.emit("alias", (chat, text))

    @pyqtSlot(int)
    def filterChats(self, category):
        self.filtered.category = category
        self.filtered.invalidateFilter()

    @pyqtSlot()
    def prepareVideo(self):
        self._phone = ""
        self.command.emit("video", self._current)

    @pyqtSlot(bool)
    def stickerShelf(self, active):
        self.command.emit("shelf", active)

    @pyqtSlot(str)
    def fetchSticker(self, key):
        self.command.emit("sticker", key)

    @pyqtSlot(str, str)
    def reuseSticker(self, key, quote):
        self.command.emit("send", {"chat":self._current, "kind":"sticker", "quote":quote, "key":key})

    @pyqtSlot(QImage, str)
    def sendSticker(self, image, quote):
        self.command.emit("send", {"chat": self._current, "kind": "sticker", "quote": quote, "image": QImage(image)})

    @pyqtSlot(str)
    def startChat(self, number):
        self.command.emit("new", number)

    @pyqtSlot(str)
    def avatar(self, chat):
        self.command.emit("avatar", chat)

    @pyqtSlot()
    def earlier(self):
        self.command.emit("older", None)

    @pyqtSlot(bool)
    def typing(self, active):
        self.command.emit("typing", active)

    @pyqtSlot(str, str, str, str)
    def send(self, text, quote, kind, path):
        self.command.emit("send", {"chat": self._current, "kind": kind, "text": text,
                                    "quote": quote, "path": path})

    @pyqtSlot(str, str, QImage)
    def sendDrawing(self, text, quote, image):
        self.command.emit("send", {"chat": self._current, "kind": "photo", "text": text,
                                    "quote": quote, "image": QImage(image)})

    @pyqtSlot(str)
    def download(self, mid):
        self.command.emit("download", mid)

    @pyqtSlot("QVariantList")
    def dismissNotifications(self, rows):
        self.command.emit("dismiss", rows)

    @pyqtSlot(str, str)
    def quickReply(self, chat, text):
        self.command.emit("reply", (chat, text.strip()))

    @pyqtSlot(str, bool)
    def accessChanged(self, key, enabled):
        if key == "voice" and not enabled:
            self.stopRecording(True)

    @pyqtSlot()
    def record(self):
        if not self.access("voice"):
            self.error.emit("Activá el micrófono de WhatsApp en Ajustes → Permisos.")
            return
        self.command.emit("record", None)

    @pyqtSlot(bool)
    def stopRecording(self, discard):
        self.command.emit("stop", discard)

    @pyqtSlot()
    def shutdown(self):
        if self._closing:
            return
        self._closing = True
        self.command.emit("shutdown", None)
        self.thread_io.wait()
