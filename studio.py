"""BeyondOS Studio. Edit copies, keep originals intact and publish atomically."""
from pathlib import Path
import re
import subprocess
import tempfile
import unicodedata

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps, ImageStat
from PyQt6.QtCore import QStandardPaths

from documents import safe_local, stamp
from library import PICTURES, VIDEOS, entry, location, pictures_dir
from models import session


def read_picture(name, limit=4096, mode="RGB"):
    with Image.open(safe_local(name, PICTURES)) as image:
        if image.width * image.height > 70_000_000:
            raise ValueError("La imagen es demasiado grande. Usa una copia más pequeña.")
        image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
        return ImageOps.exif_transpose(image).convert(mode)


def palette(image, reference):
    """Match luminance and channel dispersion without sending either image anywhere."""
    def stats(pic):
        small = pic.copy()
        small.thumbnail((300, 300))
        values = ImageStat.Stat(small.convert("YCbCr"))
        return values.mean, values.stddev
    src, dev = stats(image)
    target, spread = stats(reference)
    channels = image.convert("YCbCr").split()
    result = []
    for i, band in enumerate(channels):
        scale = min(2.3, max(0.42, spread[i] / max(2.5, dev[i])))
        table = [min(255, max(0, round((n-src[i])*scale + target[i]))) for n in range(256)]
        result.append(band.point(table))
    return Image.merge("YCbCr", result).convert("RGB")


def portrait(image):
    import cv2
    import numpy as np
    gray = image.convert("L")
    gray.thumbnail((1100, 1100))
    classifier = cv2.CascadeClassifier(cv2.data.haarcascades + "haarcascade_frontalface_default.xml")
    faces = classifier.detectMultiScale(np.asarray(gray), scaleFactor=1.1, minNeighbors=5, minSize=(32, 32))
    if not len(faces):
        raise ValueError("No encontré un rostro frontal con suficiente luz.")
    scale = image.width / gray.width
    mask = Image.new("L", image.size)
    draw = ImageDraw.Draw(mask)
    for x, y, w, h in faces:
        draw.ellipse(tuple(round(coord * scale) for coord in (x, y-h*0.1, x+w, y+h*1.09)), fill=210)
    mask = mask.filter(ImageFilter.GaussianBlur(max(6, image.width / 65)))
    light = image.point([min(255, round(255 * (i/255)**0.78)) for i in range(256)] * 3)
    return Image.composite(light, image, mask)


def warmth(image, value):
    channels = image.split()
    return Image.merge("RGB", (channels[0].point(lambda x: x*(1+value)),
                               channels[1].point(lambda x: x*(1+value*0.12)),
                               channels[2].point(lambda x: x*(1-value))))


def edit(image, args, task):
    prompt = "".join(c for c in unicodedata.normalize("NFKD", args.get("prompt", "").casefold())
                     if not unicodedata.combining(c))
    changed = []
    if args.get("reference"):
        task.progress("Igualando la luz y el color…")
        image = palette(image, read_picture(args["reference"], 900))
        changed.append("Referencia")
    if re.search(r"\b(retrato|rostro|cara|portrait glow)\b", prompt):
        task.progress("Iluminando el rostro…")
        image = portrait(image)
        changed.append("Retrato")
    if re.search(r"blanco y negro|blanco negro|monocrom|grises|bolt bw|b&w", prompt):
        mono = ImageOps.autocontrast(image.convert("L"), cutoff=1)
        image = ImageEnhance.Contrast(mono).enhance(1.12).convert("RGB")
        changed.append("Bolt B&W")
    elif re.search("prem rose|rosad|rosa", prompt):
        red, green, blue = warmth(image, 0.085).split()
        image = Image.merge("RGB", (red.point(lambda x: 9 + 0.99*x), green.point(lambda x: 0.985*x),
                                    blue.point(lambda x: 12 + 0.97*x)))
        changed.append("Prem Rose")
    elif re.search("calid|calient|atardecer|dorado", prompt):
        image = warmth(image, 0.108)
        changed.append("Cálido")
    elif re.search("fria|frio|azulad", prompt):
        image = warmth(image, -0.095)
        changed.append("Frío")
    for pattern, name, enhancer in [
        ("brillo|luz|ilumina|aclara|oscurece|luminosa|luminoso|clara|claro|oscur[ao]", "Luz", ImageEnhance.Brightness),
        ("contraste", "Contraste", ImageEnhance.Contrast),
        ("satura\\w*|color(es)?|vibrante", "Color", ImageEnhance.Color),
        ("nitidez|nitid[ao]|enfoca", "Nitidez", ImageEnhance.Sharpness)
    ]:
        match = re.search(r"(menos|baja|reduce|disminuye|sube|aumenta|mas)?\s*(?:el |la )?\b(" +
                          pattern + r")\b(?:\s+(?:un )?(\d{1,3})\s*%)?", prompt)
        if match:
            amount = min(1.0, int(match.groups()[-1] or 20) / 100)
            negative = match.group(1) in {"menos", "baja", "reduce", "disminuye"} or "oscur" in match.group(0)
            image = enhancer(image).enhance(1+(-amount if negative else amount))
            changed.append(name)
    if "desenfoca" in prompt:
        image = image.filter(ImageFilter.GaussianBlur(max(2, image.width/300)))
        changed.append("Desenfoque")
    if "cuadrad" in prompt:
        image = ImageOps.fit(image, (min(image.size),)*2)
        changed.append("Cuadrado")
    if "gira" in prompt or "rota" in prompt:
        image = image.rotate(90 if "izquierda" in prompt else -90, expand=True)
        changed.append("Giro")
    if "espejo" in prompt:
        image = ImageOps.mirror(image)
        changed.append("Espejo")
    if not changed:
        raise ValueError("Prueba «más cálida y más contraste», «blanco y negro» o una foto de referencia.")
    return image, " · ".join(changed)


def subject(image, engine):
    import numpy as np
    data = np.asarray(image.resize((320, 320), Image.Resampling.LANCZOS), dtype=np.float32)/255
    data -= np.array([0.485, 0.456, 0.406], dtype=np.float32)
    data /= np.array([0.229, 0.224, 0.225], dtype=np.float32)
    result = engine.run([engine.get_outputs()[0].name],
                        {engine.get_inputs()[0].name: np.ascontiguousarray(data.transpose(2, 0, 1)[None])})[0].squeeze()
    matte = (result - result.min()) / max(1e-6, float(result.max()-result.min()))
    alpha = Image.fromarray((matte*255).astype(np.uint8)).resize(image.size, Image.Resampling.LANCZOS)
    result = image.convert("RGBA")
    result.putalpha(alpha)
    return result


def erase(image, strokes, task):
    import numpy as np
    if not strokes:
        raise ValueError("Pinta sobre el objeto que quieres borrar.")
    mask = Image.new("L", image.size)
    draw = ImageDraw.Draw(mask)
    for stroke in strokes:
        points = stroke["points"]
        width = max(2, round(float(stroke["size"]) * image.width))
        coords = [(round(u*image.width), round(v*image.height)) for u, v in zip(points[::2], points[1::2])]
        draw.line(coords, fill=255, width=width, joint="curve")
        for x, y in coords[:1] + coords[-1:]:
            draw.ellipse((x-width//2, y-width//2, x+width//2, y+width//2), fill=255)
    if not mask.getbbox():
        raise ValueError("Marca una zona dentro de la foto.")
    task.progress("Rellenando la selección con LaMa…")
    engine = session("lama", task.progress)
    picture = np.asarray(image.resize((512, 512)), dtype=np.float32)/255
    selected = np.asarray(mask.resize((512, 512)), dtype=np.float32) > 15
    inputs = {"image": np.ascontiguousarray(picture.transpose(2, 0, 1)[None]),
              "mask": selected[None, None].astype(np.float32)}
    output = engine.run(None, inputs)[0][0].transpose(1, 2, 0)
    if output.max() <= 1.1:
        output = output * 255
    prediction = Image.fromarray(np.clip(output, 0, 255).astype("uint8")).resize(image.size, Image.Resampling.LANCZOS)
    return Image.composite(prediction, image, mask.filter(ImageFilter.GaussianBlur(1.15)))


def collage(layers, task):
    if not layers or len(layers) > 9:
        raise ValueError("Elige de una a nueve fotos.")
    side = 2160
    canvas = Image.new("RGBA", (side, side), "#19191d")
    for i, layer in enumerate(layers):
        task.progress(f"Componiendo capa {i+1} de {len(layers)}…")
        frame = read_picture(layer["path"], 3240, "RGBA")
        size = round(side * min(1.5, max(0.08, float(layer["size"]))))
        scale = size / max(frame.size)
        frame = frame.resize((max(1, round(frame.width*scale)), max(1, round(frame.height*scale))),
                             Image.Resampling.LANCZOS)
        x = round(float(layer["x"])*side - frame.width/2)
        y = round(float(layer["y"])*side - frame.height/2)
        canvas.alpha_composite(frame, (x, y))
    return canvas.convert("RGB")


def sticker(source, target, task):
    import cv2
    clip = cv2.VideoCapture(str(source))
    frames = []
    try:
        if not clip.isOpened():
            raise ValueError("No se pudo leer el clip.")
        engine = session("u2netp", task.progress)
        fps = max(1.0, clip.get(cv2.CAP_PROP_FPS) or 24)
        n = 0
        while len(frames) < 24 and clip.grab():
            n += 1
            if (n-1)/fps < len(frames)/8:
                continue
            success, data = clip.retrieve()
            if not success:
                break
            task.progress(f"Recortando fotograma {len(frames)+1} de 24…")
            frame = Image.fromarray(cv2.cvtColor(data, cv2.COLOR_BGR2RGB))
            frame.thumbnail((512, 512), Image.Resampling.LANCZOS)
            frames.append(subject(frame, engine))
        if not frames:
            raise ValueError("El vídeo está vacío.")
        frames[0].save(target, "WEBP", save_all=True, append_images=frames[1:], duration=125, loop=0, quality=87)
    finally:
        clip.release()


def run_video(args, target, task):
    options = ["ffmpeg", "-hide_banner", "-nostdin", "-y", "-loglevel", "error",
               "-filter_threads", "1", "-filter_complex_threads", "1", *args,
               "-c:v", "libx264", "-crf", "20", "-threads", "2", "-preset", "ultrafast",
               "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-c:a", "aac", str(target)]
    with tempfile.TemporaryFile() as errors:
        process = subprocess.Popen(options, stdout=subprocess.DEVNULL, stderr=errors)
        try:
            while process.poll() is None:
                task.check()
                try:
                    process.wait(timeout=0.2)
                except subprocess.TimeoutExpired:
                    pass
            if process.returncode:
                raise ValueError("No se pudo exportar el vídeo. Revisa el formato, la duración y el espacio libre.")
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()


def movie(args, target, task):
    path = safe_local(args["path"], VIDEOS)
    start = max(0, float(args.get("start", 0)))
    end = float(args.get("end", 0))
    speed = min(2.0, max(0.5, float(args.get("speed", 1))))
    angle = int(args.get("turn", 0)) % 4
    if end-start < 0.15:
        raise ValueError("Selecciona un tramo de al menos 0,15 segundos.")
    task.progress("Exportando vídeo en 4K…" if args.get("uhd") else "Exportando vídeo…")
    filters = [f"setpts=(PTS-STARTPTS)/{speed}"]
    filters.extend(["transpose=clock"] * angle)
    if args.get("uhd"):
        filters.append("scale=w='if(gte(iw,ih),3840,2160)':h='if(gte(iw,ih),2160,3840)':"
                       "force_original_aspect_ratio=decrease:force_divisible_by=2")
        filters.append("pad=w='if(gte(iw,ih),3840,2160)':h='if(gte(iw,ih),2160,3840)':x=(ow-iw)/2:y=(oh-ih)/2")
    else:
        filters.append("scale=trunc(iw/2)*2:trunc(ih/2)*2")
    filters.append("setsar=1")
    run_video(["-ss", str(start), "-t", str(end-start), "-i", str(path),
               "-map", "0:v:0", "-map", "0:a:0?", "-vf", ",".join(filters),
               "-af", f"asetpts=PTS-STARTPTS,atempo={speed}", "-metadata:s:v", "rotate=0"], target, task)


def live_clip(path, directory):
    # Some Motion Photos store a complete MP4 after the JPEG bitstream.
    if path.suffix.lower() in (".jpeg", ".jpg") and path.stat().st_size < 90_000_000:
        raw = path.read_bytes()
        end = raw.find(b"\xff\xd9")
        pos = raw.find(b"ftyp", end + 2) if end >= 0 else -1
        if pos > 4 and b"moov" in raw[pos:] and b"mdat" in raw[pos:]:
            clip = directory / (stamp()+".mp4")
            clip.write_bytes(raw[pos-4:])
            return clip
    return path


def montage(args, target, task):
    paths = [live_clip(safe_local(item, PICTURES | VIDEOS), target.parent) for item in args.get("paths", [])]
    if not 2 <= len(paths) <= 4:
        raise ValueError("Elige entre dos y cuatro fotos o vídeos.")
    width, height = (3840, 2160) if args.get("uhd") else (1920, 1080)
    seconds = max(1, min(30, int(args.get("duration", 6))))
    params, filters, layout = [], [], []
    for i, path in enumerate(paths):
        still = path.suffix.lower() in PICTURES
        params += (["-loop", "1", "-framerate", "24"] if still else ["-stream_loop", "-1"])
        params += ["-threads", "1", "-i", str(path)]
        full = len(paths) == 2 or (len(paths) == 3 and not i)
        w, h = width//2, height if full else height//2
        x = 0 if i == 0 or (len(paths) == 4 and i == 2) else width//2
        y = height//2 if i >= 2 else 0
        layout.append(f"{x}_{y}")
        filters.append(f"[{i}:v]fps=24,scale={w}:{h}:force_original_aspect_ratio=increase,"
                       f"crop={w}:{h},setsar=1,setpts=PTS-STARTPTS[v{i}]")
    streams = "".join(f"[v{i}]" for i in range(len(paths)))
    filters.append(streams + f"xstack=inputs={len(paths)}:layout=" + "|".join(layout) + "[out]")
    task.progress("Uniendo imágenes y vídeo…")
    run_video(params + ["-filter_complex", ";".join(filters), "-map", "[out]", "-an", "-t", str(seconds)],
              target, task)


def process(task):
    action, args = task.operation, task.arguments
    video = action in ("movie", "montage")
    extension = ".mp4" if video else ".webp" if action == "sticker" else ".png" if action == "cutout" else ".jpg"
    folder = (location(QStandardPaths.StandardLocation.MoviesLocation) / "BeyondOS") if video else pictures_dir()
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / ("Beyond_" + stamp() + extension)
    style = ""
    with tempfile.TemporaryDirectory(dir=folder) as staging:
        path = Path(staging) / target.name
        if action == "sticker":
            sticker(safe_local(args["path"], VIDEOS), path, task)
        elif action == "movie":
            movie(args, path, task)
        elif action == "montage":
            montage(args, path, task)
        else:
            if action == "collage":
                image = collage(args["layers"], task)
            else:
                image = read_picture(args["path"])
                if action == "edit":
                    image, style = edit(image, args, task)
                elif action == "cutout":
                    task.progress("Separando el sujeto…")
                    image = subject(image, session("u2netp", task.progress))
                elif action == "erase":
                    image = erase(image, args["strokes"], task)
            task.check()
            image.save(path, quality=95)
        task.check()
        path.replace(target)
    return {"item": entry(target), "style": style, "folder": str(folder),
            "message": "Vídeo guardado en Vídeos" if video else "Copia guardada en Galería"}
