"""Build missing Arabicbek Bayna pronunciation MP3s using Edge Arabic neural TTS."""
import asyncio
import hashlib
import json
import pathlib
import unicodedata
import edge_tts

ROOT = pathlib.Path(__file__).resolve().parents[1]
VOICE = "ar-SA-HamedNeural"
LIMIT = 3

def read_js(path):
    return json.loads(path.read_text(encoding="utf-8").split("=", 1)[1].strip().removesuffix(";"))

def key(text):
    return " ".join(unicodedata.normalize("NFC", text).strip().split())

def whole(rows, col):
    return " ".join(row[col].strip() + ("" if row[col].strip()[-1] in ".!?؟" else ".") for row in rows)

def vocabulary_key(text):
    # Ignore vowel marks and decorative elongation when detecting repeated words.
    plain = "".join(ch for ch in unicodedata.normalize("NFD", text) if unicodedata.category(ch) != "Mn" and ch != "ـ")
    return " ".join(plain.split())

def validate_mandatory(lessons):
    thematic = {vocabulary_key(w[0]) for u in lessons for w in u["words"]}
    seen = set()
    for i, u in enumerate(lessons, 1):
        words = u.get("mustWords", [])
        if len(words) != 30:
            raise ValueError(f"Unit {i} must contain 30 mandatory words")
        for w in words:
            if len(w) != 3 or not all(isinstance(s, str) and s.strip() for s in w):
                raise ValueError(f"Invalid mandatory word in unit {i}")
            normalized = vocabulary_key(w[0])
            if normalized in seen or normalized in thematic:
                raise ValueError(f"Repeated mandatory word in unit {i}: {w[0]}")
            seen.add(normalized)
    print(f"Validated {len(seen)} unique mandatory words across {len(lessons)} units")

async def main():
    lessons = read_js(ROOT / "bayna-data.js")
    validate_mandatory(lessons)
    old = read_js(ROOT / "audio/index.js")
    manifest = ROOT / "audio/bayna-index.js"
    new = read_js(manifest)
    requested = set()
    for u in lessons:
        requested.update(map(key, [w[0] for w in u["words"] + u["mustWords"]] + [d[1] for d in u["dialog"]] + [r[0] for r in u["reading"]] + [whole(u["dialog"], 1), whole(u["reading"], 0)]))
    out = ROOT / "audio/bayna"
    out.mkdir(parents=True, exist_ok=True)
    semaphore = asyncio.Semaphore(LIMIT)
    async def build(text):
        if text in old and (ROOT / old[text]).is_file():
            return
        name = hashlib.sha256(text.encode()).hexdigest()[:24] + ".mp3"
        path = out / name
        rel = path.relative_to(ROOT).as_posix()
        if path.is_file() and path.stat().st_size > 512:
            new[text] = rel
            return
        async with semaphore:
            for attempt in range(3):
                temp = path.with_suffix(".tmp")
                try:
                    await edge_tts.Communicate(text, VOICE, rate="-15%").save(str(temp))
                    if temp.stat().st_size <= 512:
                        raise RuntimeError("Audio is empty or too short")
                    temp.replace(path)
                    new[text] = rel
                    return
                except Exception as exc:
                    temp.unlink(missing_ok=True)
                    if attempt == 2:
                        raise RuntimeError(f"Unable to synthesize {text!r}") from exc
                    await asyncio.sleep(2 ** attempt)
    failures = await asyncio.gather(*(build(text) for text in sorted(requested)), return_exceptions=True)
    errors = [x for x in failures if isinstance(x, Exception)]
    # Always write the real completed map. Never publish paths for absent files.
    new = {k:v for k,v in new.items() if k in requested and (ROOT / v).is_file() and (ROOT / v).stat().st_size > 512}
    manifest.write_text("window.BAYNA_AUDIO = " + json.dumps(new, ensure_ascii=False, sort_keys=True) + ";\n", encoding="utf-8")
    print(f"{len(requested)} requested; {len(new)} new; {len(errors)} failed.")
    if errors:
        for err in errors: print(err)
        raise SystemExit(1)

if __name__ == "__main__":
    asyncio.run(main())
