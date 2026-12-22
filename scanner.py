"""Local OCR, YOLOX object detection and USDA SR Legacy serving estimates."""
import csv
from functools import lru_cache
import io
from pathlib import Path
import shutil
import subprocess

from PyQt6.QtGui import QImage
from PIL import Image, ImageOps

from documents import safe_local
from library import PICTURES
from models import session

CLASSES = (
    "Persona|Bicicleta|Coche|Moto|Avión|Autobús|Tren|Camión|Barco|Semáforo|Hidrante|Señal de alto|"
    "Parquímetro|Banco|Pájaro|Gato|Perro|Caballo|Oveja|Vaca|Elefante|Oso|Cebra|Jirafa|Mochila|Paraguas|"
    "Bolso|Corbata|Maleta|Disco volador|Esquís|Tabla de snowboard|Pelota|Cometa|Bate|Guante de béisbol|"
    "Monopatín|Tabla de surf|Raqueta|Botella|Copa|Taza|Tenedor|Cuchillo|Cuchara|Cuenco|Plátano|Manzana|"
    "Sándwich|Naranja|Brócoli|Zanahoria|Perrito caliente|Pizza|Dona|Pastel|Silla|Sofá|Planta|Cama|"
    "Mesa|Inodoro|Televisor|Portátil|Ratón|Mando|Teclado|Teléfono|Microondas|Horno|Tostadora|Fregadero|"
    "Nevera|Libro|Reloj|Jarrón|Tijeras|Oso de peluche|Secador|Cepillo de dientes"
).split("|")

# Suggestions only. The user always chooses the actual recipe and serving weight.
FOODS = {46: 173944, 47: 171688, 48: 170707, 49: 169097, 50: 170379, 51: 170393,
         52: 174614, 53: 170317, 54: 172758, 55: 174934}


def from_qimage(image):
    if image.isNull():
        raise ValueError("La cámara todavía no tiene imagen.")
    frame = image.convertToFormat(QImage.Format.Format_RGB888)
    return Image.frombytes("RGB", (frame.width(), frame.height()), frame.constBits().asstring(frame.sizeInBytes()),
                           "raw", "RGB", frame.bytesPerLine(), 1)


def read_text(image):
    if not shutil.which("tesseract"):
        raise ValueError("Instala Tesseract y los idiomas español e inglés para leer imágenes.")
    image = ImageOps.autocontrast(image.convert("L"))
    if image.width < 1000:
        image = image.resize((image.width * 2, image.height * 2), Image.Resampling.LANCZOS)
    image.thumbnail((3400, 3400))
    # A dark system screen is easier to read after normalizing its polarity.
    if image.resize((1, 1)).getpixel((0, 0)) < 110:
        image = ImageOps.invert(image)
    buffer = io.BytesIO()
    image.save(buffer, "PNG")
    try:
        result = subprocess.run(["tesseract", "stdin", "stdout", "-l", "spa+eng", "--psm", "6"],
                                input=buffer.getvalue(), capture_output=True, timeout=45)
    except subprocess.TimeoutExpired:
        raise ValueError("La lectura ha tardado demasiado. Prueba otra imagen.") from None
    text = result.stdout.decode("utf-8", "replace").strip()
    if result.returncode or not text:
        raise ValueError("No pude leer el texto. Acerca el documento y mejora la luz.")
    return text


@lru_cache(maxsize=1)
def anchors():
    import numpy as np
    grids, strides = [], []
    for s in (8, 16, 32):
        size = 640 // s
        y, x = np.mgrid[:size, :size]
        grids.append(np.stack((x, y), -1).reshape(-1, 2))
        strides.append(np.full((size * size, 1), s))
    return np.vstack(grids).astype("float32"), np.vstack(strides).astype("float32")


def detect(image, engine):
    import cv2
    import numpy as np
    cv2.setNumThreads(1)
    w, h = image.size
    scale = min(640 / w, 640 / h)
    sw, sh = max(1, round(w * scale)), max(1, round(h * scale))
    canvas = np.full((640, 640, 3), 114, dtype=np.float32)
    canvas[:sh, :sw] = np.asarray(image.resize((sw, sh), Image.Resampling.BILINEAR))[:, :, ::-1]
    tensor = np.ascontiguousarray(canvas.transpose(2, 0, 1)[None])
    pred = engine.run(None, {engine.get_inputs()[0].name: tensor})[0][0]
    grid, steps = anchors()
    scores = pred[:, 4:5] * pred[:, 5:]
    labels = scores.argmax(axis=1)
    best = scores.max(axis=1)
    keep = best > 0.42
    if not keep.any():
        return []
    centers = (pred[keep, :2] + grid[keep]) * steps[keep]
    sizes = np.exp(np.clip(pred[keep, 2:4], -10, 10)) * steps[keep]
    rects = np.concatenate([centers - sizes * 0.5, sizes], axis=1)
    ids = cv2.dnn.NMSBoxes(rects.tolist(), best[keep].tolist(), 0.42, 0.45)
    result = []
    for i in np.asarray(ids).flatten()[:12]:
        x, y, width, height = map(float, rects[i])
        left, top = max(0, x / sw), max(0, y / sh)
        right, bottom = min(1, (x + width) / sw), min(1, (y + height) / sh)
        if left >= right or top >= bottom:
            continue
        category = int(labels[keep][i])
        result.append({"label": CLASSES[category], "score": round(100 * float(best[keep][i])),
                       "x": left, "y": top, "w": right-left, "h": bottom-top,
                       "food": FOODS.get(category, 0)})
    return result


def food(args):
    with Path(__file__).with_name("assets").joinpath("foods.csv").open(encoding="utf-8") as source:
        items = list(csv.DictReader(source))
    index = int(args.get("id") or items[0]["id"])
    current = next((entry for entry in items if int(entry["id"]) == index), items[0])
    try:
        grams = float(str(args.get("grams", "100")).replace(",", "."))
    except ValueError:
        grams = 0
    if not 0 < grams <= 5000:
        raise ValueError("Indica el peso de la porción entre 1 y 5000 g.")
    totals = {nutrient: round(float(current[nutrient]) * grams / 100, 1)
              for nutrient in ("kcal", "protein", "fat", "carbs")}
    return {**totals, "name": current["name"], "id": int(current["id"]), "grams": grams,
            "choices": [{"name": item["name"], "id": int(item["id"])} for item in items]}


_detector = None


def process(task):
    global _detector
    args = task.arguments
    if task.operation == "food":
        return food(args)
    if task.operation == "releaseVision":
        _detector = None
        return {}
    if args.get("path"):
        with Image.open(safe_local(args["path"], PICTURES)) as source:
            source.thumbnail((3000, 3000))
            image = ImageOps.exif_transpose(source).convert("RGB")
    else:
        image = from_qimage(args["frame"].toImage())
    if task.operation == "ocr":
        task.progress("Leyendo el texto…")
        return {"text": read_text(image)}
    if _detector is None:
        task.progress("Cargando el detector de objetos…")
        _detector = session("yolox", task.progress)
    task.check()
    return {"objects": detect(image, _detector), "aspect": image.width / image.height}
