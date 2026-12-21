"""Build same-origin pronunciation clips from the Arabic strings in index.html."""
import hashlib
import json
import pathlib
import re
import subprocess
import tempfile
import unicodedata
import urllib.request
import wave

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "audio"
AR = r"\u0600-\u06ff\u0750-\u077f\u08a0-\u08ff"
RUN = re.compile(r"[" + AR + r"]+(?:\s+[" + AR + r"]+)*")
def normalize(s):
    return " ".join(unicodedata.normalize("NFC", s).split())
def meaningful(s):
    return any(unicodedata.category(c).startswith("L") for c in s)
source = (ROOT / "index.html").read_text()
texts = set()
for match in RUN.finditer(source):
    phrase = normalize(match.group())
    if meaningful(phrase):
        texts.add(phrase)
        texts.update(w for w in phrase.split() if meaningful(w))
# Full Arabic-only JS string literals, including escaped newlines and punctuation.
for literal in re.findall(r'"(?:[^"\\]|\\.)*"', source):
    try:
        value = normalize(json.loads(literal))
    except ValueError:
        continue
    if RUN.search(value) and meaningful(value) and not re.search(r"[A-Za-z]", value):
        texts.add(value)
aliases = {}
for char, name in re.findall(r'\["([' + AR + r']+)", "([' + AR + r']+)", ', source):
    if len(char) == 1:
        aliases[normalize(char)] = normalize(name)
# Keep exact original phrase keys; use named letters for isolated unvocalized letters.
aliases.update({
    "ـَ": "فَتْحَةٌ", "ـِ": "كَسْرَةٌ", "ـُ": "ضَمَّةٌ", "ـْ": "سُكُونٌ",
    "ـّ": "شَدَّةٌ", "ـً": "بًا", "ـٍ": "بٍ", "ـٌ": "بٌ", "ـً ـٍ ـٌ": "تَنْوِينٌ",
    "ـة": "تَاءٌ مَرْبُوطَةٌ", "ـي": "يَاءٌ", "هـ": "هَاءٌ",
})
targets = sorted({aliases.get(s, s) for s in texts})
if __name__ == "__main__":
    from piper_tts import PiperVoice
    OUT.mkdir(exist_ok=True)
    base = "https://huggingface.co/rhasspy/piper-voices/resolve/main/ar/ar_JO/clartts/medium/"
    model = "ar_JO-clartts-medium.onnx"
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        for name in (model, model+".json", "MODEL_CARD"):
            urllib.request.urlretrieve(base+name, tmp/name)
        voice = PiperVoice.load(str(tmp/model))
        generated = {}
        for i, s in enumerate(targets):
            name = hashlib.sha256(s.encode()).hexdigest()[:24]+".mp3"
            if (OUT/name).is_file() and (OUT/name).stat().st_size >= 400:
                generated[s] = "audio/"+name
                continue
            with wave.open(str(tmp/"clip.wav"), "wb") as wav:
                voice.synthesize_wav(s, wav)
            subprocess.run(["ffmpeg","-nostdin","-v","error","-y","-i",str(tmp/"clip.wav"),"-codec:a","libmp3lame","-b:a","48k",str(OUT/name)],check=True)
            if (OUT/name).stat().st_size < 400:
                raise RuntimeError("Empty audio: "+s)
            generated[s] = "audio/"+name
            if i % 25 == 0:
                print(f"{i+1}/{len(targets)}", flush=True)
        mapping = {s:generated[aliases.get(s,s)] for s in sorted(texts)}
        (OUT/"index.js").write_text("window.ARABICBEK_AUDIO = "+json.dumps(mapping,ensure_ascii=False,separators=(",",":"))+";\n")
        (OUT/"MODEL_CARD.txt").write_text((tmp/"MODEL_CARD").read_text())
        (OUT/"NOTICE.txt").write_text("Synthetic Arabic pronunciation: Piper ar_JO-clartts-medium; ClArTTS corpus (CC BY 4.0). See MODEL_CARD.txt and https://huggingface.co/rhasspy/piper-voices/tree/main/ar/ar_JO/clartts/medium .\n")
        print(f"Generated {len(generated)} clips; {len(mapping)} lookup keys.")
