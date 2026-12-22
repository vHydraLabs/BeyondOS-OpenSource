"""Adapter for the pinned neonize/whatsmeow client. No account data in logs."""
import logging
from pathlib import Path
import sqlite3
import threading
import uuid

from threads import enqueue
from whatsapp_store import jid_object, jid_text


def has_session(directory):
    path = Path(directory) / "session.db"
    if not path.is_file():
        return False
    path.chmod(0o600)
    db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=2)
    try:
        if db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='whatsmeow_device'").fetchone():
            return bool(db.execute("SELECT 1 FROM whatsmeow_device LIMIT 1").fetchone())
        return False
    finally:
        db.close()


class Connection:
    """One connection generation. Go callbacks only enqueue a typed Qt signal."""

    def __init__(self, directory, post):
        from neonize import events
        from neonize.client import NewClient, DeviceProps
        from neonize.utils.log import log
        log.setLevel(logging.ERROR)
        for logger in ("whatsmeow", "Whatsmeow", "neonize"):
            logging.getLogger(logger).setLevel(logging.CRITICAL)
        self.post = post
        self.stopping = threading.Event()
        self.client = NewClient(str(directory / "session.db"), uuid=uuid.uuid4().hex,
                                props=DeviceProps(os="BeyondOS", platformType=DeviceProps.SAFARI))
        self.client.event.qr(lambda _client, data: self.post("qr", data))
        handlers = {
            events.ConnectedEv: "online", events.PairStatusEv: "pair",
            events.ConnectFailureEv: "failure", events.DisconnectedEv: "offline",
            events.LoggedOutEv: "logout", events.ClientOutdatedEv: "outdated",
            events.StreamReplacedEv: "replaced", events.TemporaryBanEv: "limited",
            events.HistorySyncEv: "history", events.MessageEv: "message",
            events.AppStateEv: "stickerState",
            events.ReceiptEv: "receipt", events.ChatPresenceEv: "typing",
            events.PushNameEv: "name", events.ContactSyncEv: "contactsChanged",
            events.ChatMarkAsReadEv: "seen", events.MessageDeleteForMeEv: "delete",
            events.ChatDeleteEv: "deleteChat", events.PictureEv: "picture",
            events.CallOfferEv: "call", events.CallOfferNoticeEv: "call",
            events.CallAcceptEv: "callEnd", events.CallRejectEv: "callEnd",
            events.CallTerminateEv: "callEnd",
        }
        for event, name in handlers.items():
            self.client.event(event)(lambda _client, data, key=name: self.post(key, data))
        self.job = enqueue(self._listen, pool="waSocket")

    def _listen(self):
        try:
            if not self.stopping.is_set():
                self.client.connect()
        except Exception:
            pass
        finally:
            if not self.stopping.is_set():
                self.post("ended", None)

    def stop(self):
        self.stopping.set()
        self.client.stop()
        # A cancellation can arrive between entering connect() and Go
        # registering its cancellation callback. Repeat only during that race.
        if self.job.is_alive():
            enqueue(self._finish_stop, pool="network", priority=1)

    def _finish_stop(self):
        while not self.job.finished.wait(0.15):
            self.client.stop()

    def call(self, action, function, *args, pool="network", context=None):
        def run():
            if self.stopping.is_set():
                return
            try:
                result = function(self.client, *args)
            except Exception:
                if action:
                    self.post("failure:" + action, context)
            else:
                if action and not self.stopping.is_set():
                    self.post("done:" + action, (context, result))
        enqueue(run, pool=pool)


def phone_address(client, chat):
    if chat.endswith("@lid"):
        return jid_text(client.get_pn_from_lid(jid_object(chat)))
    return chat


def address_book(client, lids):
    # Resolve existing conversations from whatsmeow's linked-device store.
    pairs = {}
    for lid in lids:
        try:
            pairs[lid] = phone_address(client, lid)
        except Exception:
            continue
    return pairs


def contacts(client):
    names = {}
    for entry in client.contact.get_all_contacts():
        info = entry.Info
        name = info.FullName or info.FirstName or info.PushName or info.BusinessName
        if name:
            names[jid_text(entry.JID)] = name
    return names


def available(client):
    from neonize.utils.enum import Presence
    client.send_presence(Presence.AVAILABLE)


def react(client, chat, author, mid, emoji):
    destination = jid_object(chat)
    message = client.build_reaction(destination, jid_object(author), mid, emoji)
    client.send_message(destination, message)


def mark_read(client, chat, entries):
    from neonize.utils.enum import ReceiptType
    for author, ids in entries.items():
        if author and ids:
            client.mark_read(*ids, chat=jid_object(chat), sender=jid_object(author), receipt=ReceiptType.READ)


def typing(client, chat, state, audio):
    from neonize.utils.enum import ChatPresence, ChatPresenceMedia
    status = ChatPresence.CHAT_PRESENCE_COMPOSING if state else ChatPresence.CHAT_PRESENCE_PAUSED
    kind = (ChatPresenceMedia.CHAT_PRESENCE_MEDIA_AUDIO if audio else
            ChatPresenceMedia.CHAT_PRESENCE_MEDIA_TEXT)
    client.send_chat_presence(jid_object(chat), status, kind)
