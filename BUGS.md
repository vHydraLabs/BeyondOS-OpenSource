# BUGS.md — Code review of BeyondOS

Scope of part 1: all non-test Python (~5,000 lines), shell scripts, Dockerfile, web frontend.
Tests could not be run (`pytest` not installed). Findings below are from reading the code; items marked
"verified" were reproduced or checked on this machine.

## 1. Likely real bugs (most important first)

1. ✅ **DONE** — **Camera can hang on "Abriendo cámara…"** — `camera.py:247-259`.
   If `import gi` fails, or `sources()` raises, the exception reaches `threads.Call.run`, which only logs it.
   `_unavailable` is never emitted, so the UI never reports the camera as unavailable.
   `sources()` also has unguarded `read_text()` calls (`camera.py:24`).

2. ✅ **DONE** — **Uncaught network exceptions leave the UI waiting forever.**
   `fetchWeather` (`main.py:295`), `GooglePhotos._import` (`google_photos.py:268`) and `fetchRates`
   (`device.py:178`) catch `OSError`/`ValueError`. A dropped connection can raise
   `http.client.IncompleteRead` or `BadStatusLine`, which are neither. `Call.run` logs it, nothing is emitted:
   the weather spinner stays up and the Google import never reports "finished".

3. ✅ **DONE** — **Home-folder checks break when the home path is a symlink.**
   `library.py` and `documents.py` use `Path.home().resolve()`. These compare a resolved path against an
   unresolved `Path.home()`: `speech.py:45`, `connections.py:143`, `google_photos.py:117`,
   `tiktok_service.py:107`, `whatsapp_media.py:41`. Transcription, KDE Connect sharing, Takeout import,
   TikTok inbox and WhatsApp attachments then fail.

4. ✅ **DONE** — **Permission toggles are enforced only in some places.**
   `Work.submit` checks only `record` (`work.py:139`). `safe_local()` (`documents.py:21`) never checks
   `library.allowed("files")` / `"photos"`. Studio, PDF, OCR and Mind Pilot jobs can read files and photos
   even when the user switched those permissions off in Settings.

5. ✅ **DONE** — **`.desktop` launcher mishandles field codes** — `main.py:214`.
   Only arguments that *start* with `%` are dropped. `--file=%f` stays in, `%%` is not unescaped, and
   `shlex.split` does not follow desktop-entry quoting rules.

6. ✅ **DONE (revisado 2026-12-14: ya resuelto en el código)** — **Wrong app icons** — `main.py:45-47`, `main.py:87`. The `APPS` regexes match substrings:
   `file` matches "profile", `web` matches "webkit…", `image` matches "imagemagick", `audio` matches any
   audio device.

7. ✅ **DONE (verified in code 2026-12-14)** — **Wi-Fi password passed on the command line** — `main.py:250`. Visible to other local users via `ps`.

8. ✅ **DONE (verified in code 2026-12-14)** — **Data race on `_cpu_samples`** — `main.py:142` and `main.py:163`. Written from the main thread and a worker.

9. ✅ **DONE (verified in code 2026-12-14)** — **Brightness slider is unthrottled** — `main.py:383-396`. Each change spawns a `busctl` process, and `v`
   is not clamped to 1.0.

10. ✅ **DONE (verified in code 2026-12-14)** — **SQLite connections never closed** — `work.py:80`, `work.py:88`. `with sqlite3.connect()` commits but
    does not close the connection.

11. ✅ **DONE (verified in code 2026-12-14)** — **`DeviceLinks._set_dual` only catches `OSError`** — `connections.py:107`. If `pactl` times out
    (`TimeoutExpired`), the combined sink stays loaded and the default sink is not restored.

12. ✅ **DONE (revisado 2026-12-14: ya resuelto en el código)** — **WhatsApp worker gaps** — `whatsapp_worker.py`:
    - Unlinking while offline does nothing and shows no message (`:167`).
    - Reactions are silently ignored when the chat/row checks fail (`:195-196`); no error is shown.
      (Correction: the UI sends `"❤️"` with the variation selector, so the emoji list itself matches.)
    - Edited messages are not shown: `editedMessage` unwraps to a protocol message that
      `display_content` cannot read.

13. ✅ **DONE (verified in code 2026-12-14)** — **`web/desktop.js:20` throws a `TypeError`.** It reads `#error`, which exists only in `login.html`.
    It runs after the RFB setup, so it is harmless but logs an error on every load.

## 2. Smaller problems

- **PIN lock (`device.py`)**
  - Attempt counter lives in memory; restarting the app resets it.
  - A 4-digit PIN is easy to brute-force offline from the hash file.
  - The file is `chmod`ed only after the save (`:112`).
  - `_verifying` is reset outside a `finally` (`:136`); an unexpected exception disables fingerprint unlock
    permanently.
- **Google Photos (`google_photos.py`)**
  - `os.link` (`:68`) fails on FAT/exFAT and some network filesystems.
  - An empty download is reported as "cancelada" (`:65`).
  - `compare_digest` raises `TypeError` on a non-ASCII `state` (`:189`).
  - The OAuth callback binds `0.0.0.0` in web mode (`:199`).
- **`studio.py:84-115`** — keyword matching is by substring: "calidad" triggers the warm filter, "prosa"
  triggers rose, "rota" matches inside other words. Temporary folders are created inside the gallery
  folders, so a scan during an export can briefly list partial files (`studio.py:308`).
- **`language.py`** — the action-item regex matches "para el", flagging many ordinary lines. The translation
  model is reloaded on every call (`:157`); `models.session()` does not cache ONNX sessions either.
- **Misc**
  - `main.py:233` — SSID unescape order is wrong for `\\:`.
  - `main.py:316` — `usage()` is not guarded against `disk.total == 0`.
  - `whatsapp_media.py:203` — an odd-length PCM read can raise `ValueError` in the level meter.
  - `whatsapp_media.py:220` — message says "medio segundo" but the check is 0.4 s.
  - `speech.py:44` — `Path("")` resolves to the current folder instead of failing fast.
- **`start-web.sh`** — `sleep 2` races Xvfb startup; nothing supervises the background processes.
- **`web_gateway.py`**
  - `os.environ["XDG_RUNTIME_DIR"]` raises a bare `KeyError` if unset.
  - `access-key` is created with the default umask and `chmod`ed afterwards (short race).
  - `novnc()` compares a resolved path to an unresolved `NOVNC`; fails if `/usr/share/novnc` is a symlink.
  - Rate limiting trusts the spoofable `CF-Connecting-IP` header.
  - Local mode binds `0.0.0.0` with no password; only the `Host` check protects it.
- **Unused code** — `device.py:8` and `work.py:7` (`Path`), `tests/check_playback.py:11` (`QTimer`),
  `tests/test_glass.py:32` (`app`).
- **Dependency risk** — `tiktok_service.py` depends on the third-party `tikwm.com` scraper, which may break
  or violate terms without warning.

## 3. Checked and not bugs (verified)

Pillow behaviours suspected but fine on Pillow 12: `alpha_composite` with negative offsets,
`ImageDraw.line` with a single point, float lambdas in `Image.point`. YOLOX decoding and letterbox
normalisation, COCO class indices for the food map, `/proc/<pid>/stat` field offsets, pinned
`aiohttp==3.14.5` (exists), all referenced glyph icons exist, and every `backend.x`/`library.x`/`whatsApp.x`
call in QML has a matching Python slot/signal/property.

---

# Part 2 — QML review

## Coverage (be aware of what was and was not read)

QML is ~11,800 lines. **Read in full or nearly in full:** `BeyondWindow.qml`, `HomeScreen.qml`, `Timekeeper.qml`,
`PinPad.qml`, `Player.qml`, `shell.qml`, `BeyondUI/Theme.qml`, `BeyondUI/Job.qml`, `BeyondUI/LaunchSpring.qml`,
`BeyondUI/RotatingStage.qml`, `apps/Catalog.js`, and the apps `WhatsApp`, `Files`, `Camera`, `Gallery`,
`Calculator`, `Converter`, `Calendar`, `Tasks`, `Notebook`, `Mind`, `Scan`; plus the job-call sites of `Studio`,
`VideoEditor`, `Translate`, `InkPad`, and the first ~200 lines of `TikTok.qml`.

**Not read line by line:** `Settings`, `SettingsPanel` (permissions toggle only), `Appearance`, `Privacy`,
`Clock`, `Weather`, `Notes`, `Music`, `Connect`, `Games`, `Sketch`, `Stickers`, `Translate`, `Studio`/`VideoEditor`
bodies, `Pilot`, `TikTokStage/Comments/Library/Thread/Avatar`, `Chat*` components, `LockScreen`, `LockClock`,
`HomeWidgets`, `HomeSearch`, `NoticeCenter`, `TaskSwitcher`, `ControlCenter`, `NetworkPanel`, `MessageIsland`,
`MountainPaper`, `Glass.qml`, and most of `BeyondUI/*` (visual primitives, shaders). Visual/animation/shader
correctness cannot be judged from source and was not assessed.

## Automated cross-checks (all clean)

- Every `backend.x`, `links.x`, `library.x`, `cameraStream.x`, `googlePhotos.x`, `device.x`, `jobs.x`,
  `whatsApp.x`, `tikTok.x` member used in QML exists in the Python side.
- Every `Connections { target: <python object> }` handler names a real signal, and none declares more parameters
  than the signal provides.
- Every `Theme.shell.x` / `shell.x` used in QML exists in `BeyondWindow.qml`.
- No duplicate `id`s within a file; all `glyph` icon names referenced exist in `assets/icons`.
- All `Job`/`jobs.submit` operation names are accepted by `work.ACTIONS`; argument keys match what the Python
  handlers read (`path`, `text`, `strokes`, `layers`, `paths`, `start`/`end` in seconds, etc.).

## Q1. Likely real bugs

1. ✅ **DONE** — **Mind Space memories grow without limit** — `BeyondWindow.qml:101-110` (`keep`), `Notebook.qml:42`.
   Each saved result includes the full transcript/OCR text, and the whole list is re-serialised on every save and
   loaded at startup. Other lists are capped (`alerts` 32, video marks 250); `memories` is not.

2. ✅ **DONE** — **Weather "fetching" state can stick forever** — `BeyondWindow.qml:144-148`, `:377-382`.
   `fetching = true` is cleared only by `onWeather`/`onWeatherFailed`. If the Python worker dies on an uncaught
   exception (Part 1 item 2) or `--profile` is used (`main.py:271` returns early), neither signal fires.

3. ✅ **DONE** — **Google Photos import can get stuck in "importing"** — `Gallery.qml:248`, `:259`, `:61-65`.
   `importing = true` is cleared only by `googlePhotos.finished`. If the worker dies (Part 1 item 2) the button
   stays on "Cancelar", which only sets a flag nobody is reading; the user cannot start a new import until the
   app page is destroyed and reopened.

4. ✅ **DONE** — **Gallery viewer keeps rotation between photos** — `Gallery.qml:138`, `:156-160`, `RotatingStage.qml:7`.
   `stage.turns` is reset only in `onClosing`. Rotate photo A, swipe to B, and B appears rotated too.

5. ✅ **DONE** — **Gallery viewer can silently switch photo during a rescan** — `Gallery.qml:19-21`, `:55-56`.
   `current` is `visiblePhotos[position]`. A `photoAdded`/foreground rescan replaces `photos` and re-sorts them,
   so the displayed photo changes under the user without any action.

6. ✅ **DONE (revisado 2026-12-14: ya resuelto en el código)** — ✅ **DONE** — **Fingerprint spinner can stick** — `PinPad.qml:151-155` with `device.py:136`.
   `_verifying` is reset outside a `finally`; after an unexpected exception `fingerprint()` returns immediately
   forever, `fingerprintDone` is never emitted, and `pad.scanning` stays true.

7. ✅ **DONE** — **WhatsApp voice send can leave the composer disabled** — `WhatsApp.qml:646-648` with
   `whatsapp_worker.py:593-594`. The QML sets `waiting = true`; the worker `return`s silently when `self.draft`
   is missing, so neither `accepted` nor `error` arrives and send/mic stay disabled (`enabled: … && !waiting`).

8. ✅ **DONE** — **Calculator: digit after a function result inside a pending expression appends** — `Calculator.qml:77-78`.
   `fresh = !tokens.length`, so with `5 + √(9)` pending the result `3` is not "fresh" and typing `2` gives `32`
   instead of starting a new number.

9. ✅ **DONE** — **Music: any playback error ends the session instead of skipping** — `Player.qml:66-69`; and a library rescan
   (`:49-57`) replaces `tracks` but leaves `queue`/`index` pointing at the old list.

## Q2. Smaller problems and nits

- **Pinch-out clears all home-screen badges** (`HomeScreen.qml:337`). Undocumented; WhatsApp's badge disappears
  although unread chats remain, until the next unread change.
- **Installed-app list is loaded once** (`HomeScreen.qml:9-10`); newly installed `.desktop` apps appear only
  after a restart.
- **Mixed Spanish dialects.** Voseo ("Activá", "Elegí", "Tocá", "Probá", "Vinculá", "Guardá", "Necesitás",
  "Vos") is mixed with tuteo ("Activa", "Elige", "Revísalas") and the README: `BeyondWindow.qml:239`, `:468`,
  `HomeScreen.qml:479`, `BeyondUI/MediaPicker.qml:12`, `apps/TikTok.qml:277`, `apps/WhatsApp.qml:131`, `:285`,
  `:777`; Python: `work.py:140`, `whatsapp_worker.py:194`, `whatsapp_store.py:346`.
- **`Theme.fold` leaves "ñ" and other diacritics** (`Theme.qml:50-53`) while the Python `fold` strips them, so
  searching "nino" does not find "Niño" in Settings/HomeSearch/TikTok library.
- **`Theme.weatherIcon`** (`Theme.qml:86-96`) has no night variant (clear night shows a sun) and maps ice-pellet
  codes (350, 374, 377) to rain.
- **Favourites are keyed by file URL** (`Gallery.qml:10`, `:177`): moved/renamed/trashed photos leave stale
  entries and the list is never pruned.
- **`Files.qml:65-66`**: playing an audio file that is not in the currently listed items yields `findIndex = -1`
  and nothing plays, without feedback.
- **Calendar** (`Calendar.qml:18`, `:27`): changing month selects day 1, so the agenda jumps to the 1st.
- **`InkPad.qml:68`** mutates `strokes[last].points` in place on a `var` property (no change notification);
  repaint relies on a manual request.
- **Permissions revoked while a consumer is open** (`BeyondWindow.qml:324-331`): only the Gallery and Files
  pages are closed when `photos`/`files` are revoked; other consumers (Studio, VideoEditor, Scan pickers) keep
  working — see Part 1 item 4.

## Not bugs (checked)

`Camera.qml:25` passes `stage.angle / 90` to an `int` parameter, but `angle` is `turns * 90` (an integer); the
spring animation is applied to `rotation`, not `angle`, so no fractional turns occur. `VideoEditor.qml` mixes
`player.duration` (ms) and `editor.duration` (s) correctly. The Python-side `style` integer check in
`whatsapp_store.set_option` is compatible with QML integer values.
