"""Local Picker harness. Uses loopback and synthetic media, never Google credentials."""
from contextlib import ExitStack
import io
import json
from pathlib import Path
import tempfile
import threading
import time
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit
import urllib.request
import zipfile

import google_photos as photos


class ImportTests(unittest.TestCase):
    def setUp(self):
        self.stack = ExitStack()
        self.addCleanup(self.stack.close)
        self.root = Path(self.stack.enter_context(tempfile.TemporaryDirectory()))
        self.stack.enter_context(patch.object(photos, "location", return_value=self.root))
        self.ui = photos.GooglePhotos()
        self.results = []
        self.ui.finished.connect(self.results.append)

    def test_archive_and_cancel(self):
        file = self.root / "takeout.zip"
        with zipfile.ZipFile(file, "w") as archive:
            archive.writestr("Takeout/Google Photos/enero/ejemplo.png", b"image")
            archive.writestr("Takeout/Google Photos/enero/ejemplo.png.json", b"{}")
            archive.writestr("../../otro.mp4", b"video")
            archive.writestr("archivo.sh", b"no")
        self.ui._takeout(file)
        self.ui._takeout(file)
        self.assertIn("2 archivos", self.results[0])
        self.assertIn("0 archivos", self.results[1])
        self.assertEqual({f.read_bytes() for f in (self.root / "Google Fotos").iterdir()}, {b"image", b"video"})
        self.ui.stop()
        with self.assertRaises(InterruptedError):
            photos.save_stream(io.BytesIO(b"not complete"), self.root / "target", self.ui._cancelled)
        self.assertFalse((self.root / "target").exists())
        self.assertFalse(list(self.root.glob(".import-*")))

    def test_picker(self):
        open_url = urllib.request.urlopen
        calls = []
        submitted = {}
        item = {"id": "first", "type": "PHOTO", "mediaFile": {
            "baseUrl": "https://lh3.googleusercontent.com/item", "filename": "test.jpg"}}

        def stub(request, data=None, **kw):
            if isinstance(request, str) and request.startswith("https://oauth2.googleapis.com/"):
                submitted.update(parse_qs(data.decode()))
                return io.BytesIO(b'{"access_token":"token"}')
            url = request.full_url
            self.assertEqual(request.get_header("Authorization"), "Bearer token")
            calls.append((request.get_method(), url))
            if url == photos.PICKER + "sessions":
                return io.BytesIO(b'{"id":"a","pickerUri":"https://photos.google.com/picker","pollingConfig":{"pollInterval":"1s"}}')
            if url == photos.PICKER + "sessions/a":
                return io.BytesIO(b'{"id":"a","mediaItemsSet":true}')
            if url.startswith(photos.PICKER + "mediaItems?"):
                page = {"mediaItems": [item]}
                if "pageToken=" not in url:
                    page["nextPageToken"] = "2"
                return io.BytesIO(json.dumps(page).encode())
            self.assertTrue(url.endswith("/item=d"))
            return io.BytesIO(b"photo")

        # A local browser simulator follows only the loopback callback.
        class StopRedirect(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, *args, **kw):
                return None
        opener = urllib.request.build_opener(StopRedirect())
        browser_errors = []

        def authorize():
            try:
                for _ in range(50):
                    try:
                        opener.open(photos.CALLBACK, timeout=1)
                    except urllib.error.HTTPError as redirect:
                        target = redirect.headers["Location"]
                        break
                    except OSError:
                        time.sleep(.02)
                args = parse_qs(urlsplit(target).query)
                self.assertEqual(args["scope"], [photos.SCOPE])
                self.assertEqual(args["code_challenge_method"], ["S256"])
                with self.assertRaises(urllib.error.HTTPError):
                    open_url(photos.CALLBACK + "/callback?state=invalid&code=bad")
                url = photos.CALLBACK + "/callback?state=" + args["state"][0] + "&code=approved"
                with open_url(url, timeout=2) as callback:
                    self.assertEqual(callback.status, 200)
            except BaseException as exc:
                browser_errors.append(exc)
                self.ui.stop()

        with patch.object(photos.urllib.request, "urlopen", side_effect=stub):
            browser = threading.Thread(target=authorize, daemon=True)
            browser.start()
            self.ui._import({"client_id": "demo", "client_secret": "test"})
            browser.join(3)
        self.assertEqual(browser_errors, [])
        self.assertEqual(submitted["code"], ["approved"])
        self.assertTrue(submitted["code_verifier"])
        self.assertIn("1 archivos", self.results[0])
        self.assertEqual(len(list(self.root.rglob("*.jpg"))), 1)
        self.assertEqual(calls[-1], ("DELETE", photos.PICKER + "sessions/a"))
        self.assertEqual(len([url for _, url in calls if "/item=d" in url]), 1)

    def test_origin(self):
        with self.assertRaises(ValueError):
            photos.download({"type": "PHOTO", "mediaFile": {"baseUrl": "https://example.invalid/file"}},
                            "test-token", threading.Event())
