"""Modelos bajo demanda. Las entradas del usuario se procesan en el dispositivo."""
import hashlib
import os
from pathlib import Path
import shutil
import tempfile
import threading
import urllib.request
import zipfile

from PyQt6.QtCore import QStandardPaths

MODELS = {
    "voice.zip": (
        "https://alphacephei.com/vosk/models/vosk-model-small-es-0.42.zip",
        "09b239888f633ef2f0b4e09736e3d9936acfd810bc65d53fad45261762c6511f",
    ),
    "speakers.zip": (
        "https://alphacephei.com/vosk/models/vosk-model-spk-0.4.zip",
        "a74d8f51144484813e16af689bb0f916b7a111e2347f467c4933c1166097b5a7",
    ),
    "en_es.zip": (
        "https://argos-net.com/v1/translate-en_es-1_0.argosmodel",
        "d698d0ef87ad70d5d184b7fa6965905bf4368f09a2bb9ffb165a79bac96af0c4",
    ),
    "es_en.zip": (
        "https://argos-net.com/v1/translate-es_en-1_9.argosmodel",
        "c54df2b62fceaf54a3ce5d97db6bf56efd7940063329f6778f4212d2acb370d4",
    ),
    "u2netp.onnx": (
        "https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx",
        "309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8",
    ),
    "yolox.onnx": (
        "https://huggingface.co/opencv/object_detection_yolox/resolve/78c368f74ce73ee28fc7a1be418a598c71b58b52/object_detection_yolox_2022nov.onnx",
        "c5c2d13e59ae883e6af3b45daea64af4833a4951c92d116ec270d9ddbe998063",
    ),
    "lama.onnx": (
        "https://huggingface.co/IsGarrido/LaMa-ONNX/resolve/bec1a4a36db57461830b326d393420d1bc0d10e1/lama_fp32.onnx",
        "1faef5301d78db7dda502fe59966957ec4b79dd64e16f03ed96913c7a4eb68d6",
    ),
}

_locks = {name: threading.Lock() for name in MODELS}


def model_dir():
    override = os.getenv("BEYOND_MODEL_DIR")
    data = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppDataLocation)
    return Path(override) if override else Path(data) / "models"


def model(name, progress):
    url, checksum = MODELS[name]
    root = model_dir()
    target = root / (name[:-4] if name.endswith(".zip") else name)
    with _locks[name]:
        if target.exists():
            return target
        root.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=root) as staging:
            archive = Path(staging) / name
            progress("Preparando el modelo local…")
            digest = hashlib.sha256()
            source = root / name
            with source.open("rb") if source.is_file() else urllib.request.urlopen(url, timeout=90) as response:
                with archive.open("wb") as handle:
                    written = 0
                    while block := response.read(1024 * 1024):
                        digest.update(block)
                        handle.write(block)
                        written += len(block)
                        progress(f"Preparando el modelo · {written // 1048576} MB")
            if digest.hexdigest() != checksum:
                raise ValueError("Falló la verificación del modelo. Vuelve a intentarlo.")
            if name.endswith(".zip"):
                folder = Path(staging) / "extracted"
                with zipfile.ZipFile(archive) as pack:
                    for item in pack.infolist():
                        parts = Path(item.filename).parts[1:]
                        if not parts or item.is_dir() or "stanza" in parts or ".." in parts:
                            continue
                        destination = folder.joinpath(*parts)
                        destination.parent.mkdir(parents=True, exist_ok=True)
                        with pack.open(item) as src, destination.open("wb") as dest:
                            shutil.copyfileobj(src, dest)
                folder.replace(target)
            else:
                archive.replace(target)
    return target


def session(name, progress):
    path = model(name + ".onnx", progress)
    try:
        import onnxruntime as ort
    except ImportError:
        # Monterey on Intel has no compatible ONNX Runtime wheel for Python 3.13.
        return OpenCVSession(path, name)
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    options.enable_cpu_mem_arena = False
    return ort.InferenceSession(str(path), options, providers=["CPUExecutionProvider"])


class OpenCVSession:
    def __init__(self, path, name):
        import cv2
        from types import SimpleNamespace
        if name == "lama":
            raise ValueError("El borrador requiere ONNX Runtime.")
        cv2.setNumThreads(2)
        self.net = cv2.dnn.readNetFromONNX(str(path))
        self.inputs = [SimpleNamespace(name="images" if name == "yolox" else "input.1")]
        self.outputs = [SimpleNamespace(name=key) for key in self.net.getUnconnectedOutLayersNames()]

    def get_inputs(self):
        return self.inputs

    def get_outputs(self):
        return self.outputs

    def run(self, outputs, values):
        self.net.setInput(next(iter(values.values())))
        return [self.net.forward(outputs[0] if outputs else self.outputs[0].name)]
