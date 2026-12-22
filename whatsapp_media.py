"""Local WhatsApp media and microphone processing for the Qt worker pools."""
import array
import base64
import io
import math
import os
from pathlib import Path
import selectors
import subprocess
import tempfile
import time
import urllib.parse
import urllib.request

from PyQt6.QtCore import QUrl

from library import PICTURES, VIDEOS
from whatsapp_store import jid_object

MAX_MEDIA = 64 * 1024 * 1024
RATE = 48000


def qr_image(payload):
    """Use a lossless, high-contrast PNG in memory. The linking secret never touches disk."""
    import segno
    buffer = io.BytesIO()
    segno.make_qr(payload, error="m", boost_error=False).save(buffer, kind="png", scale=5, border=4)
    return "data:image/png;base64," + base64.b64encode(buffer.getvalue()).decode("ascii")


def private_write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        temp.write(data)
    os.replace(temp.name, path)


def media_file(source, kind):
    text = QUrl(source).toLocalFile() if source.startswith("file:") else source
    path = Path(text).resolve(strict=True)
    if not path.is_relative_to(Path.home().resolve()) or not path.is_file():
        raise ValueError("Elige un archivo de tu biblioteca.")
    if path.suffix.lower() not in (PICTURES if kind == "photo" else VIDEOS):
        raise ValueError("Formato de archivo incompatible.")
    if path.stat().st_size > MAX_MEDIA:
        raise ValueError("Elige un archivo menor de 64 MB.")
    return path


def sticker_file(source, target, image=None):
    """Render a bounded transparent 512px WebP. Strip location and other EXIF data."""
    from PIL import Image, ImageOps
    if image is not None:
        from PyQt6.QtCore import QBuffer, QIODevice
        output = QBuffer()
        output.open(QIODevice.OpenModeFlag.WriteOnly)
        if image.isNull() or not image.save(output, "PNG"):
            raise ValueError("No se pudo dibujar el sticker.")
        origin = io.BytesIO(bytes(output.data()))
    else:
        origin = media_file(source, "photo")
    frames, durations = [], []
    try:
        with Image.open(origin) as photo:
            count = getattr(photo, "n_frames", 1)
            if count > 90 or photo.width * photo.height * count > 40_000_000:
                raise ValueError("Usa una imagen más pequeña o una animación más corta.")
            for n in range(count):
                photo.seek(n)
                frame = ImageOps.exif_transpose(photo).convert("RGBA")
                frame.thumbnail((488, 488), Image.Resampling.LANCZOS)
                canvas = Image.new("RGBA", (512, 512))
                canvas.alpha_composite(frame, ((512-frame.width)//2, (512-frame.height)//2))
                frames.append(canvas)
                durations.append(max(30, min(1000, int(photo.info.get("duration") or 100))))
    except (OSError, Image.DecompressionBombError, EOFError) as exc:
        raise ValueError("No se pudo leer la imagen del sticker.") from exc
    if sum(durations) > 10000:
        raise ValueError("La animación debe durar como máximo diez segundos.")
    animated = len(frames) > 1
    for quality in (85, 60, 36):
        payload = io.BytesIO()
        frames[0].save(payload, "WEBP", quality=quality, method=3, save_all=animated,
                       append_images=frames[1:], loop=0, duration=durations)
        if payload.tell() <= (500 if animated else 100) * 1024:
            private_write(target, payload.getvalue())
            return str(target)
    raise ValueError("La imagen pesa demasiado. Prueba un sticker más sencillo.")


def avatar(client, chat):
    from neonize.proto.Neonize_pb2 import GetProfilePictureParams
    from PIL import Image, ImageDraw, ImageOps
    picture = client.get_profile_picture(jid_object(chat), GetProfilePictureParams(Preview=True))
    parsed = urllib.parse.urlparse(picture.URL)
    host = parsed.hostname or ""
    if parsed.scheme != "https" or not host.endswith((".whatsapp.net", ".whatsapp.com", ".fbcdn.net")):
        return None
    opener = urllib.request.build_opener(_NoRedirect)
    with opener.open(picture.URL, timeout=8) as response:
        raw = response.read(2_000_001)
    if len(raw) > 2_000_000:
        return None
    with Image.open(io.BytesIO(raw)) as original:
        if original.width * original.height > 12_000_000:
            return None
        face = ImageOps.fit(original.convert("RGB"), (256, 256))
    mask = Image.new("L", face.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, 255, 255), fill=255)
    face.putalpha(mask)
    result = io.BytesIO()
    face.resize((128, 128), Image.Resampling.LANCZOS).save(result, "PNG")
    return result.getvalue()


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def ffmpeg(*args, data=None, timeout=50):
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-loglevel", "error", "-y", *args],
                          input=data, capture_output=True, check=True, timeout=timeout).stdout


def download(client, raw, kind):
    from neonize.proto.waE2E.WAWebProtobufsE2E_pb2 import Message
    message = Message.FromString(raw)
    for wrapper in ("documentWithCaptionMessage", "editedMessage", "ephemeralMessage"):
        if message.HasField(wrapper):
            message = getattr(message, wrapper).message
    for attr in ("audioMessage", "imageMessage", "videoMessage", "stickerMessage"):
        if message.HasField(attr) and getattr(message, attr).fileLength > MAX_MEDIA:
            raise ValueError("El adjunto supera los 64 MB.")
    payload = client.download_any(message)
    if not payload or len(payload) > MAX_MEDIA:
        raise ValueError("No se pudo descargar el adjunto.")
    return {"photo": ".jpg", "video": ".mp4", "sticker": ".webp", "voice": ".ogg", "audio": ".ogg"}[kind], payload


def send(client, item, quoted):
    jid = jid_object(item["chat"])
    text = item["body"]
    kind = item["kind"]
    if kind == "sticker":
        return client.send_sticker(jid, item["local"], quoted=quoted, passthrough=True)
    if kind == "photo":
        return client.send_image(jid, item["local"], caption=text, quoted=quoted)
    if kind == "video":
        return client.send_video(jid, item["local"], caption=text, quoted=quoted)
    if kind == "voice":
        payload = client.build_audio_message(item["local"], ptt=True, quoted=quoted)
        payload.audioMessage.mimetype = "audio/ogg; codecs=opus"
        payload.audioMessage.waveform = bytes(item["wave"])
        payload.audioMessage.seconds = item["seconds"]
        return client.send_message(jid, payload)
    if quoted:
        return client.reply_message(text, quoted=quoted, to=jid)
    return client.send_message(jid, text)


def waveform(levels, size=64):
    """Compress measured microphone peaks while preserving pauses."""
    if not levels:
        return []
    top = max(250, max(levels))
    length = len(levels)
    reduced = []
    for n in range(size):
        start = n * length // size
        end = max(start + 1, (n + 1) * length // size)
        reduced.append(round(100 * math.sqrt(max(levels[start:end]) / top)))
    return reduced


def record(stop, cancel, on_peak, source=None):
    """Capture mono PCM, report live metering and encode the finished recording as Opus."""
    source = source or ["-f", "pulse", "-i", "default"]
    command = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", *source,
               "-vn", "-ar", str(RATE), "-ac", "1", "-f", "s16le", "pipe:1"]
    process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, bufsize=0)
    pcm = bytearray()
    levels = []
    last_input = time.monotonic()
    next_level = 0
    try:
        with selectors.DefaultSelector() as events:
            events.register(process.stdout, selectors.EVENT_READ)
            while not stop.is_set() and not cancel.is_set() and len(pcm) < RATE * 2 * 600:
                if not events.select(0.1):
                    if time.monotonic() - last_input > 8:
                        raise ValueError("No se recibe audio. Comprueba el micrófono.")
                    continue
                chunk = process.stdout.read(9600)
                if not chunk:
                    if source[1] != "lavfi":
                        raise ValueError("No se pudo abrir el micrófono.")
                    break
                pcm.extend(chunk)
                last_input = time.monotonic()
                if len(pcm) >= next_level:
                    samples = array.array("h", pcm[max(0, len(pcm) - 9600):len(pcm) & ~1])
                    if samples:
                        levels.append(max(max(samples), -min(samples)))
                        on_peak(len(pcm) / (RATE * 2), waveform(levels[-42:], 42))
                    next_level = len(pcm) + 9600
    finally:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        process.stdout.close()
    if cancel.is_set():
        return None
    seconds = len(pcm) / (RATE * 2)
    if seconds < 0.4:
        raise ValueError("Graba una nota de al menos medio segundo.")
    data = ffmpeg("-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "pipe:0", "-c:a", "libopus",
                  "-application", "voip", "-b:a", "24k", "-f", "ogg", "pipe:1", data=pcm)
    playback = None
    return data, playback, max(1, round(seconds)), waveform(levels)
