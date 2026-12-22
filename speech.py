"""Transcripción española con Vosk y agrupación aproximada de voces."""
import json
from pathlib import Path
import selectors
import subprocess
import time
import wave
from datetime import datetime

from PyQt6.QtCore import QStandardPaths

from language import summarize
from library import AUDIO, VIDEOS, ROOT, entry, location
from models import model


class Speakers:
    def __init__(self):
        self.voices = []

    def assign(self, result):
        import numpy as np
        if "spk" not in result or result.get("spk_frames", 0) < 60:
            return "Voz"
        vector = np.array(result["spk"], dtype=np.float32)
        vector /= max(np.linalg.norm(vector), 1e-6)
        scores = [float(vector @ sample) for sample in self.voices]
        if not scores or max(scores) < 0.52:
            self.voices.append(vector)
            return f"Voz {len(self.voices)}"
        index = scores.index(max(scores))
        average = self.voices[index] * .72 + vector * .28
        self.voices[index] = average / max(np.linalg.norm(average), 1e-6)
        return f"Voz {index + 1}"


def transcribe(task):
    import vosk
    vosk.SetLogLevel(-1)
    live = task.operation == "record"
    if live:
        source = ["-f", "pulse", "-i", "default"]
    else:
        path = Path(task.arguments.get("path", "")).resolve(strict=True)
        if (not path.is_relative_to(Path.home().resolve()) and not path.is_relative_to(ROOT / "assets/music")) \
                or path.suffix.lower() not in AUDIO | VIDEOS or not path.is_file():
            raise ValueError("Selecciona una grabación de audio o un vídeo local.")
        source = ["-i", str(path)]
    voices = Speakers()
    task.progress("Preparando reconocimiento de voz…")
    speech = model("voice.zip", task.progress)
    speaker = model("speakers.zip", task.progress)
    recognizer = vosk.KaldiRecognizer(vosk.Model(str(speech)), 16000, vosk.SpkModel(str(speaker)))
    task.check()
    lines = []
    started = time.monotonic()
    frames = 0
    last = 0
    recording = None
    target = None

    def append(message):
        result = json.loads(message)
        text = result.get("text", "").strip()
        if text:
            lines.append(f"{voices.assign(result)} · {text}")
            task.partial("\n".join(lines[-5:]))

    command = ["ffmpeg", "-nostdin", "-v", "error", "-threads", "1", *source,
               "-vn", "-ar", "16000", "-ac", "1", "-f", "s16le", "pipe:1"]
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0) as process:
        try:
            if live:
                root = location(QStandardPaths.StandardLocation.MusicLocation) / "Reuniones"
                root.mkdir(exist_ok=True, parents=True)
                target = root / datetime.now().strftime("Reunión_%Y%m%d_%H%M%S_%f.wav")
                recording = wave.open(str(target), "wb")
                recording.setparams((1, 2, 16000, 0, "NONE", ""))
                task.progress("Escuchando · 0:00")
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while not task.finish.is_set():
                    task.check()
                    if not selector.select(.2):
                        if live and frames == 0 and time.monotonic() - started > 8:
                            raise ValueError("No llega audio del micrófono.")
                        continue
                    data = process.stdout.read(8000)
                    if not data:
                        break
                    frames += len(data) // 2
                    if recording:
                        recording.writeframesraw(data)
                    if recognizer.AcceptWaveform(data):
                        append(recognizer.Result())
                    if time.monotonic() - last > .45:
                        elapsed = frames // 16000
                        prefix = "Escuchando" if live else "Transcribiendo"
                        task.progress(f"{prefix} · {elapsed // 60}:{elapsed % 60:02}")
                        partial = json.loads(recognizer.PartialResult()).get("partial")
                        if partial:
                            task.partial("\n".join([*lines[-4:], partial]))
                        last = time.monotonic()
            append(recognizer.FinalResult())
        finally:
            if recording:
                recording.close()
                if not frames:
                    target.unlink(missing_ok=True)
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    process.kill()
    if not frames:
        raise ValueError("No se pudo abrir el micrófono." if live else "El archivo no tiene audio compatible.")
    if not lines:
        raise ValueError("No se reconoció voz en español." + (" Audio guardado en Música." if live else ""))
    text = "\n".join(lines)
    result = summarize("\n".join(line.split(" · ", 1)[1] for line in lines))
    return {**result, "text": text, "recording": entry(target) if target else {},
            "message": "Grabación guardada en Música" if live else "Transcripción terminada"}
