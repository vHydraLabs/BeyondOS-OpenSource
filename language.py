"""Herramientas locales de escritura, resumen y traducción español/inglés."""
from collections import Counter
from datetime import datetime
import math
import re
import textwrap
import unicodedata

from models import model


def simple(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower()) if not unicodedata.combining(c))


def sentences(text):
    return [line.strip(" \t•") for line in re.split(r"(?<=[.!?])\s+|\n+", text.strip()) if line.strip(" \t•")]


def words(line):
    return re.findall(r"[a-z]{4,}", simple(line))


COMMON = set("""ante aqui como desde dentro esto esta estan estas estos este eso esas eran donde para pueden puede
porque cuando otro otra otros cada todas todos aunque sobre hacia tiene tenemos entre durante tambien algo
muy mas pero hasta ahora luego despues contar hacer tener unos unas bajo sera solo decir sido tiempo fueron
antes habla hablante their there from that this with have been where your into about more them some these when""".split())
ACTION = re.compile(r"\b(acord\w*|decision\w*|decid\w*|debe\w*|tare\w*|pendient\w*|hay que|vamos a|"
                    r"proxim\w*|enviar|entrega\w*|revis\w*|confirm\w*|prepar\w*|compr\w*|para el|responsable|"
                    r"mañana|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|TODO|deadline|will|agreed)\b", re.I)


def summarize(text):
    lines = sentences(text)
    if not lines:
        raise ValueError("Escribe algo para resumir.")
    # Voice segments can be long and contain no punctuation.
    lines = [chunk for line in lines for chunk in textwrap.wrap(line, width=280, break_long_words=False)]
    terms = [Counter(w for w in words(line) if w not in COMMON) for line in lines]
    frequency = Counter()
    for group in terms:
        frequency.update(group.keys())
    ranked = []
    actions = []
    for i, (line, group) in enumerate(zip(lines, terms)):
        score = sum(math.log1p(frequency[word]) * min(2, count) for word, count in group.items())
        score /= math.sqrt(max(1, sum(group.values())))
        if ACTION.search(simple(line)):
            score *= 1.35
            actions.append(line)
        if i == 0:
            score *= 1.13
        ranked.append((score, -i))
    count = min(6, math.ceil(math.sqrt(len(lines))))
    chosen, seen = [], set()
    for _, reverse in sorted(ranked, reverse=True):
        current = lines[-reverse]
        if current in seen:
            continue
        chosen.append(-reverse)
        seen.add(current)
        if len(chosen) >= count:
            break
    important = [lines[i] for i in sorted(chosen)]
    tags = [w for w, _ in frequency.most_common(5)]
    return {"summary": "\n".join("• " + s for s in important), "tags": tags,
            "actions": list(dict.fromkeys(actions))[:12], "title": lines[0][:72]}


def write(text, kind):
    result = summarize(text)
    lines = sentences(text)
    cleaned = [line[0].upper() + line[1:] + ("" if line.endswith((".", "!", "?", ":")) else ".") for line in lines]
    if kind == "minutes":
        actions = "\n".join("☐ " + s for s in result["actions"]) or "Sin pendientes identificados."
        output = "Acta de reunión · " + datetime.now().strftime("%d/%m/%Y")
        output += "\n\nPuntos principales\n" + result["summary"] + "\n\nAcuerdos y pendientes\n" + actions
    elif kind == "mail":
        output = "Hola,\n\n" + "\n\n".join(cleaned) + "\n\nGracias y saludos."
    elif kind == "list":
        output = "\n".join("☐ " + s for s in dict.fromkeys(cleaned))
    else:
        output = "\n\n".join(cleaned)
    return {**result, "text": output}


def tokenizer(root, direction):
    if (root / "sentencepiece.model").exists():
        import sentencepiece
        codec = sentencepiece.SentencePieceProcessor(model_file=str(root / "sentencepiece.model"))
        return lambda text: codec.encode(text, out_type=str), codec.decode_pieces
    from sacremoses import MosesDetokenizer, MosesPunctNormalizer, MosesTokenizer
    from subword_nmt.apply_bpe import BPE
    source, target = direction.split("_")
    normalize = MosesPunctNormalizer(lang=source).normalize
    split = MosesTokenizer(source).tokenize
    join = MosesDetokenizer(target).detokenize
    with (root / "bpe.model").open() as stream:
        bpe = BPE(stream)
    return (lambda text: bpe.segment_tokens(split(normalize(text))),
            lambda tokens: join(" ".join(tokens).replace("@@ ", "").split()))


def register(text, direction, tone):
    # A conservative pass over common addresses. Don't rewrite unrecognized verb forms.
    english = direction == "es_en"
    rules = [
        ("Hi", "Hello"), ("Hey", "Hello"), ("Thanks", "Thank you"),
        ("Can you", "Could you"), ("I'd like", "I would like"), ("I'm", "I am"),
        ("you're", "you are"), ("I'll", "I will"), ("don't", "do not"),
        ("can't", "cannot"), ("won't", "will not"), ("it's", "it is"),
    ] if english else [
        ("puedes", "puede"), ("podrías", "podría"), ("quieres", "quiere"),
        ("necesitas", "necesita"), ("tienes", "tiene"), ("tú", "usted"),
        ("estás", "está"), ("te gustaría", "le gustaría"),
        ("te envío", "le envío"), ("avísame", "avíseme"), ("envíame", "envíeme"),
        ("dime", "dígame"), ("disculpa", "disculpe"), ("tu ayuda", "su ayuda"),
        ("tu tiempo", "su tiempo"), ("tu respuesta", "su respuesta"),
    ]
    if tone != "auto":
        for informal, formal in rules:
            old, new = (formal, informal) if tone == "casual" else (informal, formal)
            if not english and tone == "casual" and old in ("está", "tiene", "necesita", "quiere", "puede", "podría"):
                # Restrict ambiguous third-person verbs to direct questions.
                if not re.search(r"(?:¿|usted\s+)" + old + r"\b", text, re.I):
                    continue
            def convert(match):
                return new[0].upper() + new[1:] if match[0][0].isupper() else new[0].lower() + new[1:]
            text = re.sub(r"\b" + re.escape(old) + r"\b", convert, text, flags=re.I)
    notes = []
    if english:
        notes.append("«You» sirve tanto para «tú» como para «usted». El registro depende del contexto.")
        if re.search(r"\bcould\b", text, re.I):
            notes.append("«Could» suaviza una petición.")
        if re.search(r"\w['’]\w", text):
            notes.append("Las contracciones acercan la frase a la conversación.")
    else:
        notes.append("«Usted» concuerda con la tercera persona. «Tú» usa la segunda.")
        if "¿" in text:
            notes.append("La pregunta directa lleva signos de apertura y cierre.")
        if re.search(r"\b(podría|podrías|gustaría)\b", text, re.I):
            notes.append("El condicional expresa cortesía.")
    return {"text": text, "grammar": " ".join(notes)}


def translate(text, direction, tone, progress):
    import ctranslate2
    if direction not in ("es_en", "en_es") or tone not in ("formal", "casual", "auto"):
        raise ValueError("Elige un idioma y un tono.")
    if not text.strip() or len(text) > 20000:
        raise ValueError("Introduce entre 1 y 20 000 caracteres.")
    root = model(direction + ".zip", progress)
    progress("Cargando el traductor…")
    encode, decode = tokenizer(root, direction)
    # Keep each model's published precision. Requantizing OPUS es_en 1.9 to int8
    # can produce unrelated subwords on CPUs without VNNI.
    engine = ctranslate2.Translator(str(root / "model"), device="cpu", compute_type="default", intra_threads=1)
    output = []
    blocks = [part for line in sentences(text) for part in textwrap.wrap(line, 360)]
    for index in range(0, len(blocks), 4):
        progress(f"Traduciendo · {min(len(blocks), index + 4)} de {len(blocks)}")
        batch = [encode(line) for line in blocks[index:index + 4]]
        results = engine.translate_batch(batch, beam_size=3, max_decoding_length=330, repetition_penalty=1.03)
        output.extend(decode(r.hypotheses[0]) for r in results)
    return register(" ".join(output), direction, tone)


def process(task):
    args = task.arguments
    text = args.get("text", "").strip()
    if task.operation == "translate":
        return translate(text, args.get("direction", "es_en"), args.get("tone", "auto"), task.progress)
    if task.operation == "write":
        return write(text, args.get("kind", "minutes"))
    if task.operation == "remember":
        from scanner import read_text, from_qimage
        task.progress("Leyendo la pantalla…")
        text = read_text(from_qimage(args["screen"]))
    return {**summarize(text), "text": text}
