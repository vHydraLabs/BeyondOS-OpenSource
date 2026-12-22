"""Public feed parsing and local message import without network or user files."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

from tiktok_service import TikTokService, video, read_inbox, parse_page


class PublicVideoTests(TestCase):
    def test_native_playback_inputs(self):
        item = {"video_id":"7700000000000000001", "author":{"unique_id":"prueba"},
                "duration":30, "wmplay":"https://v16.tiktokcdn.com/video.mp4",
                "digg_count":32, "comment_count":4}
        result = video(item)
        self.assertEqual(result["hearts"], 32)
        self.assertEqual(result["videoUrl"], item["wmplay"])
        self.assertIsNone(video(dict(item, is_ad=True)))
        for bad in ("file:///private", "http://v16.tiktokcdn.com/v", "https://tiktokcdn.com.test/v",
                    "https://user@v16.tiktokcdn.com/v", "https://v16.tiktokcdn.com:8443/v"):
            self.assertIsNone(video(dict(item, wmplay=bad)))

    def test_lightweight_start_and_metadata(self):
        item = {"id": "7700000000000000001", "author": {"unique_id": "demo", "avatar": "file:///private"},
                "wmplay": "https://v16.tiktokcdn.com/v", "duration": 25, "wm_size": 9000000,
                "cover": "https://img.tiktokcdn.com/cover", "music_info": {"title": "Jazz"},
                "share_count": 34, "collect_count": 65}
        other = dict(item, id="7700000000000000002", wm_size=500000)
        results = parse_page([item, item, other, dict(other, id="7700000000000000003",
                              wm_size=80000000), {"id": "bad"}, None], "PY")
        self.assertEqual([r["key"] for r in results], [other["id"], item["id"]])
        self.assertEqual(results[0]["song"], "Jazz")
        self.assertEqual(results[0]["avatar"], "")
        self.assertEqual(results[0]["cover"], item["cover"])
        self.assertEqual((results[0]["shares"],results[0]["saves"]), (34,65))

    def test_bookmark_resolves_only_the_requested_public_id(self):
        service = TikTokService(True)
        key = "7700000000000000001"
        item = {"id": key, "author": {"unique_id": "demo"},
                "wmplay": "https://v16.tiktokcdn.com/v", "duration": 20}
        events = []
        service.videos.connect(lambda token, rows, error: events.append(rows))
        with patch("tiktok_service.enqueue", side_effect=lambda work, **opts: work()), \
             patch("tiktok_service.request", return_value=item) as mock:
            service.resolve("file:///bad")
            mock.assert_not_called()
            service.resolve("7700000000000000002")
            service.resolve(key)
        self.assertFalse(events[0])
        self.assertFalse(events[1])
        self.assertEqual(events[2][0]["key"], key)

    def test_cancel_superseded_download_and_reuse(self):
        service = TikTokService(True)
        service.allowed = {k: dict(key=k, videoUrl=k + ".mp4", region="PY") for k in "abc"}
        with patch("tiktok_service.enqueue") as jobs:
            self.assertEqual(service.prepare("a", "b"), "")
            a, b = service.loading.values()
            service.prepare("b", "c")
            self.assertTrue(a.is_set())
            self.assertFalse(b.is_set())
            self.assertEqual(jobs.call_count, 3)
            service.complete("a", a, "/tmp/late.mp4")
            self.assertNotIn("a", service.cache)
            service.complete("b", b, "/tmp/b.mp4")
            self.assertEqual(service.prepare("b", "c"), "file:///tmp/b.mp4")
            service.close()
            self.assertFalse(service.loading)
            self.assertFalse(service.allowed)
            self.assertEqual(list(service.warm), ["b"])
            service.folder.cleanup()

    def test_local_export(self):
        with TemporaryDirectory() as folder, patch.object(Path, "home", return_value=Path(folder).resolve()):
            path = Path(folder) / "user_data.json"
            path.write_text(json.dumps({"Direct Message":{"Direct Messages":{"ChatHistory":{
                "Chat A":[{"From":"A","Content":"Segundo","Date":"2026-10-02"},
                          {"From":"B","Content":"Primero","Date":"2026-10-01"}]
            }}}}))
            with patch("tiktok_service.request", side_effect=AssertionError("offline")):
                self.assertEqual(read_inbox(path)[0]["messages"][0]["text"], "Primero")
