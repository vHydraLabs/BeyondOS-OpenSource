"""All conversations and account events are generated in memory. No network."""
from pathlib import Path
import hashlib
import io
from unittest.mock import Mock
from PIL import Image
import tempfile
import threading
import time
import unittest

from PyQt6.QtCore import QCoreApplication
from PyQt6.QtTest import QTest
from neonize.proto import Neonize_pb2 as p

from whatsapp_service import WhatsAppService
from whatsapp_store import ChatStore, from_event, jid_object, phone_jid
from whatsapp_media import qr_image, record, send
from whatsapp_stickers import fetch

CHAT = "00000000001@s.whatsapp.net"
SELF = "00000000002@s.whatsapp.net"


def incoming(mid, name="Lucía", text="¿Nos vemos mañana?", chat=CHAT):
    event = p.Message()
    event.Info.ID = mid
    event.Info.Pushname = name
    event.Info.MessageSource.Chat.CopyFrom(jid_object(chat))
    event.Info.MessageSource.Sender.CopyFrom(jid_object(chat))
    event.Info.Timestamp = int(time.time())
    event.Message.conversation = text
    return event


class LocalConnection:
    """Stub of the Go transport. Never creates a socket or reads a real device database."""
    def __init__(self, root, post):
        self.post = post
        self.calls = []
        self.sent = []
        self.stopped = False
        self.post("qr", b"test-qr")

    def stop(self):
        self.stopped = True

    def call(self, action, function, *args, context=None, **kwargs):
        self.calls.append((action, function.__name__, args))
        if action in ("send", "reply"):
            row, quoted = args
            self.sent.append((row, quoted))
            response = p.SendResponse(ID="sent" + str(len(self.sent)), Timestamp=int(time.time()))
            response.Sender.CopyFrom(jid_object(SELF))
            response.Message.conversation = row["body"]
            self.post("done:" + action, (context, response))
        elif action == "reaction":
            self.post("done:reaction", (context, None))
        elif action in ("code", "me", "names", "logout"):
            self.post("done:" + action, (context, {"code": "ABCD-2345", "me": SELF, "names": {}, "logout": None}[action]))


class StorageTests(unittest.TestCase):
    def test_private_chat_state_and_cleanup(self):
        with tempfile.TemporaryDirectory() as root:
            store = ChatStore(root)
            store.put(from_event(incoming("msg", text="¿Dónde está el álbum?")))
            store.set_option(CHAT, "draft", "Primer párrafo\nSegundo párrafo")
            store.set_option(CHAT, "style", {"paper":3, "palette":2, "size":44})
            store.set_option(CHAT, "pinned", True)
            store.star(CHAT, "msg", True)
            with store.db:
                store.react(CHAT, "msg", SELF, "👍", 22)
                store.react(CHAT, "msg", SELF, "", 25)
                store.react(CHAT, "msg", SELF, "😢", 24)
                store.react(CHAT, "msg", "self", "❤️", 23)
            store.close()
            store = ChatStore(root)
            contact = store.contacts(CHAT)[0]
            self.assertTrue(contact["pinned"])
            self.assertEqual(contact["draft"], "Primer párrafo\nSegundo párrafo")
            self.assertEqual(contact["style"], {"paper":3, "palette":2})
            self.assertEqual(store.find(CHAT, "DONDE", True)[0]["mid"], "msg")
            self.assertEqual(store.timeline(CHAT)[0]["reactions"], "❤️")
            store.remove(CHAT, "msg")
            # Message sequence numbers can be reused after the last row is deleted.
            store.put(from_event(incoming("new")))
            self.assertFalse(store.timeline(CHAT)[0]["starred"])
            self.assertEqual(store.timeline(CHAT)[0]["reactions"], "")
            store.clear()
            store.ensure(CHAT)
            self.assertFalse(store.contacts()[0]["draft"])
            self.assertFalse(store.contacts()[0]["pinned"])
            self.assertFalse(store.contacts()[0]["style"])
            store.close()

    def test_private_messages_are_not_saved_in_search(self):
        with tempfile.TemporaryDirectory() as root:
            store = ChatStore(root)
            for kind in ("viewOnce", "temporary"):
                row = from_event(incoming(kind, text="oculto"))
                if kind == "temporary":
                    row["expires"] = time.time() + 30
                else:
                    row["kind"] = "viewOnce"
                store.put(row)
                store.star(CHAT, kind, True)
                store.react(CHAT, kind, "self", "👍", 1)
            self.assertEqual(store.find(CHAT, "oculto", False), [])
            self.assertEqual(store.find(CHAT, "", True), [])
            self.assertFalse(any(r["reactions"] for r in store.timeline(CHAT)))
            store.close()

    def test_lid_directory_and_persistent_alias(self):
        with tempfile.TemporaryDirectory() as root:
            lid = "10000006214@lid"
            store = ChatStore(root)
            store.ensure(lid)
            self.assertEqual(store.unresolved(), [lid])
            sync = p.HistorySync().Data
            sync.phoneNumberToLidMappings.add(lidJID=lid, pnJID=CHAT)
            sync.pushnames.add(ID=CHAT, pushname="Luci")
            store.history(sync, SELF)
            self.assertFalse(store.unresolved())
            self.assertEqual(store.contacts()[0]["chatName"], "Luci")
            store.db.execute("INSERT INTO directory VALUES (?,?)", (CHAT, "Lucía A."))
            store.set_alias(lid, " Lu ")
            store.close()
            store = ChatStore(root)
            self.assertEqual(store.contacts()[0]["chatName"], "Lu")
            store.set_alias(lid, "")
            self.assertEqual(store.contacts()[0]["chatName"], "Lucía A.")
            store.clear()
            store.ensure(lid)
            self.assertEqual(store.contacts()[0]["nickname"], "")
            self.assertEqual(store.contacts()[0]["phone"], "")
            store.close()

    def test_phone_stickers_and_existing_chats(self):
        with tempfile.TemporaryDirectory() as root:
            store = ChatStore(root)
            dest = io.BytesIO()
            Image.new("RGBA", (512,512), "#fbb177").save(dest, "WEBP")
            raw = dest.getvalue()
            sha = hashlib.sha256(raw).digest()
            event = incoming("sticker")
            event.Message.Clear()
            event.Message.stickerMessage.fileSHA256 = sha
            event.Message.stickerMessage.mediaKey = b"t"*32
            store.put(from_event(event))
            self.assertTrue(store.stickers.list()[0]["chat"])
            sync = p.HistorySync()
            sync.Data.favoriteStickers.add(fileSHA256=sha, mediaKey=b"t"*32)
            sync.Data.recentStickers.add(fileSHA256=sha, mediaKey=b"t"*32)
            store.history(sync.Data, SELF)
            store.close()
            store = ChatStore(root)
            items = store.stickers.list()
            self.assertEqual(len(items), 1)
            self.assertTrue(items[0]["favorite"] and items[0]["recent"])
            client = Mock()
            client.download_any.return_value = raw
            key = items[0]["key"]
            payload = fetch(client, key, store.stickers.catalog[key]["raw"])
            self.assertEqual(client.download_any.call_args.args[0].stickerMessage.mediaKey, b"t"*32)
            store.stickers.path(key).write_bytes(payload)
            target = store.media / "reuse.webp"
            store.stickers.copy(key, target)
            self.assertEqual(target.read_bytes(), raw)
            send(client, {"kind":"sticker","local":str(target),"chat":CHAT,"body":""}, None)
            self.assertTrue(client.send_sticker.call_args.kwargs["passthrough"])
            event = p.AppState(Index=["favoriteSticker", key])
            event.Action.stickerAction.isFavorite = False
            store.stickers.change(event)
            self.assertFalse(store.stickers.list()[0]["favorite"])
            event.Action.stickerAction.isFavorite = True
            store.stickers.change(event)
            self.assertTrue(store.stickers.list()[0]["favorite"])
            client.download_any.return_value = b"invalid"
            with self.assertRaises(ValueError):
                fetch(client, key, store.stickers.catalog[key]["raw"])
            store.clear()
            self.assertEqual(store.stickers.list(), [])
            self.assertFalse(target.exists())
            store.close()

    def test_chat_history_and_cleanup(self):
        with tempfile.TemporaryDirectory() as root:
            store = ChatStore(root)
            sync = p.HistorySync()
            conversation = sync.Data.conversations.add(ID=CHAT, name="Lucía", unreadCount=2)
            for i in range(5):
                msg = conversation.messages.add().message
                msg.key.ID = str(i)
                msg.message.conversation = "Mensaje " + str(i)
                msg.messageTimestamp = int(time.time()) - 10 + i
            store.history(sync.Data, SELF)
            store.history(sync.Data, SELF)
            self.assertEqual(store.contacts()[0]["unread"], 2)
            self.assertEqual(len(store.timeline(CHAT)), 5)
            self.assertEqual(store.mark_seen(CHAT)[CHAT], ["4", "3"])
            self.assertEqual(store.quoted(CHAT, "1").Message.conversation, "Mensaje 1")
            store.close()
            store = ChatStore(root)
            self.assertEqual(store.contacts()[0]["unread"], 0)
            row = from_event(incoming("expired"))
            row["expires"] = time.time() - 1
            store.put(row)
            self.assertTrue(store.purge())
            self.assertIsNone(store.get(CHAT, "expired"))
            store.clear()
            self.assertEqual(store.timeline(CHAT), [])
            store.close()

    def test_message_types(self):
        event = incoming("a")
        event.Message.Clear()
        part = event.Message.audioMessage
        part.PTT = True
        part.waveform = bytes([1, 2, 8])
        part.seconds = 11
        row = from_event(event)
        self.assertEqual((row["kind"], row["seconds"], row["wave"]), ("voice", 11, [1, 2, 8]))
        event.IsViewOnce = True
        row = from_event(event)
        self.assertEqual((row["raw"], row["kind"]), (b"", "viewOnce"))
        self.assertEqual(phone_jid("+1 (333) 000-0000"), "13330000000@s.whatsapp.net")
        with self.assertRaises(ValueError):
            phone_jid("https://example.test")
        self.assertTrue(qr_image(b"test").startswith("data:image/png;base64,"))

    def test_voice_encoding(self):
        levels = []
        payload, _, seconds, wave = record(threading.Event(), threading.Event(),
                                          lambda time, values: levels.append(values),
                                          ["-f", "lavfi", "-i", "sine=frequency=650:duration=1"])
        self.assertTrue(payload.startswith(b"OggS"))
        self.assertIn(b"OpusHead", payload)
        self.assertEqual(seconds, 1)
        self.assertEqual(len(wave), 64)
        self.assertGreater(max(wave), 0)
        self.assertTrue(levels)


class ServiceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.wa = WhatsAppService(Path(self.folder.name), factory=LocalConnection)
        self.errors = []
        self.wa.error.connect(self.errors.append)
        self.wa.link("")
        self.wait(lambda: self.wa.state["phase"] == "qr")
        self.channel = self.wa.worker.connection

    def tearDown(self):
        self.wa.shutdown()
        self.assertFalse(self.wa.thread_io.isRunning())
        self.folder.cleanup()

    def wait(self, test):
        stop = time.monotonic() + 5
        while not test() and time.monotonic() < stop:
            QTest.qWait(12)
        self.assertTrue(test(), self.errors)

    def test_contact_from_alt_address_filter_and_alias(self):
        self.channel.post("online", None)
        lid = "10000006214@lid"
        event = incoming("alt", name="", chat=lid)
        event.Info.MessageSource.SenderAlt.CopyFrom(jid_object(CHAT))
        self.channel.post("done:names", (None, {CHAT:"María"}))
        self.channel.post("message", event)
        self.wait(lambda: self.wa.inbox and self.wa.inbox[0]["chatName"] == "María")
        self.wa.filterChats(2)
        self.assertEqual(self.wa.chats.rowCount(), 0)
        self.wa.filterChats(1)
        self.assertEqual(self.wa.chats.rowCount(), 1)
        self.wa.view(True, lid)
        self.wa.setAlias(lid, "Maru")
        self.wait(lambda: self.wa.contact.get("chatName") == "Maru")
        self.assertEqual(self.wa.chats.rowCount(), 0)
        self.wa.filterChats(0)
        self.wa.search("maru")
        self.assertEqual(self.wa.chats.rowCount(), 1)

    def test_reply_from_center_without_open_chat(self):
        inbox, replies, accepted = [], [], []
        self.wa.inboxChanged.connect(inbox.append)
        self.wa.replyResult.connect(lambda jid, ok: replies.append((jid, ok)))
        self.wa.accepted.connect(accepted.append)
        self.channel.post("online", None)
        self.channel.post("message", incoming("notice"))
        self.wait(lambda: inbox and inbox[-1])
        self.wa.quickReply(SELF, "Destino desconocido")
        self.wait(lambda: replies == [(SELF, False)])
        self.assertFalse(self.channel.sent)
        self.wa.quickReply(CHAT, "Hola")
        self.wait(lambda: replies[-1] == (CHAT, True))
        self.assertEqual(self.channel.sent[0][0]["chat"], CHAT)
        self.assertEqual(self.channel.sent[0][0]["body"], "Hola")
        self.assertFalse(accepted)
        self.wa.dismissNotifications(inbox[-1])
        self.wait(lambda: not inbox[-1])
        self.assertEqual(self.wa.unread, 1)
        self.channel.post("message", incoming("next"))
        self.wait(lambda: inbox[-1] and inbox[-1][0]["unread"] == 2)
        self.wa.dismissNotifications([{"chat": CHAT, "unread": 1}])
        QTest.qWait(100)
        self.assertTrue(inbox[-1])
        self.assertFalse(self.errors)

    def test_private_draft_reaction_pin_and_history_search(self):
        wa, socket = self.wa, self.channel
        alerts, found = [], []
        wa.notification.connect(alerts.append)
        wa.matches.connect(lambda token, rows: found.append((token,rows)))
        socket.post("online", None)
        socket.post("message", incoming("first"))
        self.wait(lambda: wa.unread == 1)
        wa.pin(CHAT, True)
        wa.saveDraft(CHAT, "Esto queda en el teléfono")
        self.assertTrue(wa.draft(CHAT))
        self.wait(lambda: wa.contacts.rows[0]["pinned"] and not wa._pending_drafts)
        self.assertFalse(socket.sent)
        socket.post("message", incoming("second", text="Un café"))
        self.wait(lambda: len(alerts) == 2)
        self.assertNotIn("draft", alerts[-1])
        wa.filterChats(3)
        self.assertEqual(wa.chats.rowCount(), 1)
        wa.view(True, CHAT)
        self.wait(lambda: wa.messages.rowCount() == 2)
        wa.star("second", True)
        wa.react("second", "👍")
        self.wait(lambda: wa.items.rows[-1]["own"] == "👍")
        token = wa.findMessages("cafe", True)
        self.wait(lambda: bool(found))
        self.assertEqual(found[-1][0], token)
        self.assertEqual(found[-1][1][0]["mid"], "second")
        wa.react("second", "")
        self.wait(lambda: not wa.items.rows[-1]["own"])
        event = incoming("r")
        event.Message.Clear()
        event.Message.reactionMessage.key.ID = "first"
        event.Message.reactionMessage.text = "😮"
        socket.post("message", event)
        self.wait(lambda: wa.items.rows[0]["reactions"] == "😮")
        self.assertEqual(wa.messages.rowCount(), 2)
        self.assertEqual(wa.unread, 0)
        self.assertFalse(self.errors)

    def test_call_notice_and_phone(self):
        self.channel.post("online", None)
        call = p.CallOffer()
        call.basicCallMeta.callID = "fake-call"
        self.channel.post("call", call)
        self.wait(lambda: self.wa.incomingCall)
        ended = p.CallReject()
        ended.CallMeta.callID = "fake-call"
        self.channel.post("callEnd", ended)
        self.wait(lambda: not self.wa.incomingCall)
        target = phone_jid("15555550123")
        self.wa.startChat("15555550123")
        self.wa.view(True, target)
        received = []
        self.wa.videoReady.connect(lambda chat, qr: received.append((chat,qr)))
        self.wa.prepareVideo()
        self.wait(lambda: bool(received))
        self.assertEqual(received[0][0], target)
        self.assertTrue(received[0][1].startswith("data:image/png;base64,"))
        self.assertFalse(self.channel.sent)

    def test_pairing_cancellation_and_late_callback(self):
        self.wa.cancelLink()
        self.wait(lambda: self.wa.state["phase"] == "idle")
        self.channel.post("online", None)
        self.wa.link("+1 (333) 000-0000")
        self.wait(lambda: self.wa.state["phase"] == "code")
        self.assertTrue(self.channel.stopped)
        self.assertIn("2345", self.wa.state["code"])
        self.assertFalse(self.wa.state["linked"])

    def test_background_swipe_reply_delivery_typing_and_logout(self):
        wa, socket = self.wa, self.channel
        alerts = []
        wa.notification.connect(alerts.append)
        socket.post("online", None)
        socket.post("message", incoming("one"))
        socket.post("message", incoming("one"))
        self.wait(lambda: wa.unread == 1)
        self.assertEqual(len(alerts), 1)
        self.assertEqual(wa.chats.rowCount(), 1)
        wa.search("lucia")
        self.assertEqual(wa.chats.rowCount(), 1)
        wa.search("absent")
        self.assertEqual(wa.chats.rowCount(), 0)
        wa.search("")
        wa.view(True, CHAT)
        self.wait(lambda: wa.unread == 0 and wa.messages.rowCount() == 1)
        self.assertTrue(any(call[1] == "mark_read" for call in socket.calls))
        event = p.ChatPresence(State=1)
        event.MessageSource.Chat.CopyFrom(jid_object(CHAT))
        socket.post("typing", event)
        self.wait(lambda: wa.contact.get("typing"))
        wa.send("Hola", "one", "text", "")
        self.wait(lambda: len(wa.items.rows) == 2 and wa.items.rows[1]["status"] == 1)
        self.assertEqual(socket.sent[0][1].Info.ID, "one")
        receipt = p.Receipt(Type=4, MessageIDs=["sent1"])
        receipt.MessageSource.Chat.CopyFrom(jid_object(CHAT))
        socket.post("receipt", receipt)
        self.wait(lambda: wa.items.rows[1]["status"] == 3)
        wa.view(False, CHAT)
        socket.post("message", incoming("two"))
        self.wait(lambda: wa.unread == 1)
        self.assertEqual(len(alerts), 2)
        wa.unlink()
        self.wait(lambda: not wa.state["linked"] and wa.chats.rowCount() == 0)
        self.assertFalse(self.errors)


if __name__ == "__main__":
    unittest.main()
