"""Planes de Mind Pilot y exportación a PDF. Las operaciones dejan intactos los originales."""
from datetime import datetime
import hashlib
import io
from pathlib import Path
import re
import shutil
import tempfile
import textwrap

from PyQt6.QtCore import QStandardPaths

from language import simple
from library import AUDIO, PICTURES, ROOT, TEXT, VIDEOS, entry, location, pictures_dir


def documents_dir():
    return location(QStandardPaths.StandardLocation.DocumentsLocation) / "BeyondOS"


def safe_local(name, extensions):
    path = Path(name).resolve(strict=True)
    if not (path.is_relative_to(Path.home().resolve()) or path in (ROOT / "wallpaper.jpg", ROOT / "assets/wallpapers/lago.jpg")):
        raise ValueError("El archivo está fuera de la carpeta personal.")
    if not path.is_file() or path.suffix.lower() not in extensions:
        raise ValueError("Elige un archivo compatible.")
    return path


def stamp():
    return datetime.now().strftime("%Y%m%d_%H%M%S_%f")


def pdf(target, title, text, images, task):
    from reportlab.pdfgen.canvas import Canvas
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.colors import HexColor, white
    from reportlab.lib.utils import ImageReader
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from PIL import Image, ImageOps
    font = "PlusJakartaSans"
    if font not in pdfmetrics.getRegisteredFontNames():
        pdfmetrics.registerFont(TTFont(font, str(ROOT / "assets/fonts/PlusJakartaSans-Regular.ttf")))
    page = Canvas(str(target), pagesize=A4, pageCompression=1)
    page.setTitle(title)
    page.setAuthor("BeyondOS")
    width, height = A4
    dark = HexColor("#12293a")
    sea = HexColor("#087762")

    def header(name):
        page.setFillColor(sea)
        page.setFont(font, 10)
        page.drawString(42, height - 46, "BeyondOS")
        page.drawRightString(width - 42, height - 46, f"{page.getPageNumber():02d}")
        page.setFillColor(dark)
        page.setFont(font, 19)
        while pdfmetrics.stringWidth(name, font, 19) > width - 88:
            name = name[:-1]
        page.drawString(42, height - 86, name)
        page.setFont(font, 9)
        page.drawString(42, 28, datetime.now().strftime("%d/%m/%Y"))

    if text.strip():
        lines = [part for line in text.splitlines() for part in (textwrap.wrap(line, width=72) or [""])]
        for i in range(0, len(lines), 38):
            task.check()
            header(title)
            # Separate rows keep all fields visible in viewers that rely on
            # the embedded appearance instead of regenerating it.
            typographic = str.maketrans({"“":'"', "”":'"', "’":"'", "•":"-", "—":"-", "…":"..."})
            for j, line in enumerate(lines[i:i + 38]):
                value = line.translate(typographic)
                y = height - 120 - 17 * j
                if not all(ord(c) < 256 for c in value):
                    page.setFont(font, 10)
                    page.drawString(43, y + 3, line)
                    continue
                page.acroForm.textfield(name=f"texto_{i+j+1}", tooltip="Texto editable",
                                        value=value, x=42, y=y, width=width - 84, height=16,
                                        fontName="Helvetica", fontSize=11, fillColor=white, textColor=dark,
                                        borderWidth=0, maxlen=256)
            page.showPage()
    for i, image in enumerate(images):
        task.progress(f"Añadiendo imágenes · {i + 1} de {len(images)}")
        header(image.name)
        with Image.open(image) as photo:
            photo.thumbnail((1800, 2400))
            corrected = ImageOps.exif_transpose(photo).convert("RGB")
            encoded = io.BytesIO()
            corrected.save(encoded, format="JPEG", quality=90)
            encoded.seek(0)
            page.drawImage(ImageReader(encoded), 42, 48, width - 84, height - 160,
                           preserveAspectRatio=True, anchor="c")
        page.showPage()
    page.save()


def export_pdf(args, task):
    text = args.get("text", "").strip()
    images = [safe_local(name, PICTURES) for name in args.get("images", [])]
    if not text and not images:
        raise ValueError("Añade texto o imágenes antes de exportar.")
    folder = documents_dir()
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / ("Documento_" + stamp() + ".pdf")
    with tempfile.TemporaryDirectory(dir=folder) as tmp:
        staging = Path(tmp) / "result.pdf"
        pdf(staging, args.get("title") or "Documento", text, images, task)
        staging.replace(path)
    return {"item": entry(path), "folder": str(folder), "message": "PDF guardado en Documentos"}


def category(file):
    kind = file.suffix.lower()
    for label, types in (("Fotos", PICTURES), ("Música", AUDIO), ("Vídeos", VIDEOS),
                         ("Documentos", TEXT | {".pdf", ".docx", ".odt", ".ods", ".xlsx", ".pptx"})):
        if kind in types:
            return label
    return "Otros"


def plan(args):
    instruction = simple(args.get("text", ""))
    kinds = QStandardPaths.StandardLocation
    folders = [kinds.DownloadLocation, kinds.PicturesLocation, kinds.DocumentsLocation, kinds.MusicLocation]
    index = int(args.get("source", 0))
    if not 0 <= index < len(folders):
        raise ValueError("Selecciona una carpeta.")
    source = (Path(args["folder"]) if args.get("folder") else location(folders[index])).resolve()
    if not source.is_relative_to(Path.home().resolve()) or not source.is_dir():
        raise ValueError("Abre una carpeta de tu usuario que contenga archivos.")
    steps = []
    if re.search(r"\b(organiz|clasific|orden|agrup|separ|distribu)\w*", instruction):
        steps.append("Organizar copias por tipo")
    album = re.search(r"\b(album|galeria|coleccion|carpeta de fotos)\w*", instruction)
    make_pdf = re.search(r"\bpdf\b", instruction)
    if album:
        steps.append("Crear un álbum en Galería")
    if make_pdf:
        steps.append("Generar un PDF con fotos y texto")
    if not steps:
        raise ValueError("Pide organizar archivos, crear un álbum o generar un PDF.")
    # The preview and execution must refer to exactly the same regular files.
    files = sorted((p for p in source.iterdir()
                    if not p.name.startswith(".") and not p.is_symlink() and p.is_file()),
                   key=lambda p: p.name.casefold())
    if not files:
        raise ValueError("La carpeta no contiene archivos. Elige otra ubicación.")
    pictures = [p for p in files if p.suffix.lower() in PICTURES]
    texts = [p for p in files if p.suffix.lower() in {".txt", ".md"}]
    if album and not pictures:
        raise ValueError("El álbum necesita una carpeta con fotos.")
    if make_pdf and not (texts or pictures):
        raise ValueError("El PDF necesita fotos o archivos TXT o Markdown.")
    digest = hashlib.sha256()
    digest.update(repr([str(source), steps]).encode())
    size = 0
    for file in files:
        stat = file.stat()
        size += stat.st_size
        digest.update(repr((file.name, stat.st_ino, stat.st_size, stat.st_mtime_ns)).encode())
    preview = {"steps": steps, "folder": str(source), "count": len(files), "pictures": len(pictures),
               "texts": len(texts), "size": size, "token": digest.hexdigest()}
    return preview, files, pictures, texts


def execute(args, task):
    preview, files, pictures, texts = plan(args)
    if task.operation == "plan":
        return preview
    if preview["token"] != args.get("token"):
        raise ValueError("Los archivos cambiaron. Revisa el plan de nuevo.")
    steps = preview["steps"]
    folder = documents_dir()
    folder.mkdir(parents=True, exist_ok=True)
    title = re.sub(r"[^\wáéíóúñ .-]", "", args.get("title", "")).strip(" .")[:60] or "Mi colección"
    result = folder / (title + " " + stamp())
    album = pictures_dir() / result.name
    create_album = any("álbum" in s for s in steps)
    organize = steps[0].startswith("Organizar")
    if not organize and len(steps) == 1 and create_album:
        result = album
    if create_album:
        album.parent.mkdir(parents=True, exist_ok=True)
    if organize and preview["size"] > shutil.disk_usage(folder).free:
        raise ValueError("No hay espacio para las copias.")
    with tempfile.TemporaryDirectory(dir=folder) as staging:
        directory = Path(staging)
        if organize:
            for i, file in enumerate(files):
                task.progress(f"Organizando · {i + 1} de {len(files)}")
                target = directory / category(file)
                target.mkdir(exist_ok=True)
                shutil.copy2(file, target)
        if steps[-1].startswith("Generar"):
            parts = []
            for file in texts:
                task.check()
                if file.stat().st_size > 2_000_000:
                    raise ValueError("El archivo de texto es demasiado grande para el PDF.")
                parts.append(file.stem + "\n" + file.read_text(encoding="utf-8", errors="replace"))
            pdf(directory / (title + ".pdf"), title, "\n\n".join(parts), pictures, task)
        if create_album:
            with tempfile.TemporaryDirectory(dir=album.parent) as tmp_album:
                for i, photo in enumerate(pictures):
                    task.progress(f"Creando álbum · {i + 1} de {len(pictures)}")
                    shutil.copy2(photo, tmp_album)
                Path(tmp_album).rename(album)
        if result != album:
            directory.rename(result)
    return {"folder": str(result), "album": str(album) if create_album else "",
            "message": f"Plan terminado · {len(steps)} pasos"}


def process(task):
    if task.operation == "pdf":
        return export_pdf(task.arguments, task)
    return execute(task.arguments, task)
