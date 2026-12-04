#!/usr/bin/env python3
"""Pre-render every kana, example word and vocab reading with a high-quality macOS voice.

Output: Shiori/Resources/Speech/s0001.m4a … plus speech.json ({text: file}). Speaker.swift plays
these instead of on-device TTS, so pronunciation is clear even on devices with only the compact voice.

Needs a Japanese voice downloaded on the Mac (System Settings → Accessibility → Spoken Content →
System Voice → Manage Voices → Japanese). Rerun after changing kana.json or vocab_n5.json:

    python3 tools/make_speech_audio.py            # only renders missing clips
    python3 tools/make_speech_audio.py --fresh    # re-record everything
"""
import json, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Shiori" / "Resources"
OUT = RES / "Speech"
VOICES = ["Kyoko (Premium)", "Kyoko (Enhanced)"]
RATE = "150"  # words per minute; the app scales playback with its speed slider


def hira_to_kata(s):
    return "".join(chr(ord(c) + 0x60) if 0x3041 <= ord(c) <= 0x3096 else c for c in s)


def texts():
    """Every string the app passes to Speaker.speak (mirrors KanaItem/VocabWord.speechText)."""
    out = ["あいうえお"]
    kana = json.load(open(RES / "kana.json"))
    for s in kana["sounds"]:
        h, k = s.get("hira"), s["kata"]
        if h:
            # single hiragana is spoken as its katakana (TTS reads は/へ alone as particles); を stays
            out.append(k["kana"] if len(h["kana"]) == 1 and h["kana"] != "を" else h["kana"])
            out += [w["w"] for w in h["words"]]
        out.append(k["kana"])
        out += [w["w"] for w in k["words"]]
    vocab = json.load(open(RES / "vocab_n5.json"))
    for _, reading, *_ in vocab["words"]:
        out.append(hira_to_kata(reading) if len(reading) == 1 else reading)
    seen, uniq = set(), []
    for t in out:
        if t and t not in seen:
            seen.add(t)
            uniq.append(t)
    return uniq


def pick_voice():
    listing = subprocess.run(["say", "-v", "?"], capture_output=True, text=True).stdout
    for v in VOICES:
        if any(line.startswith(v + " ") for line in listing.splitlines()):
            return v
    sys.exit("No Kyoko (Enhanced/Premium) voice installed on this Mac.")


def render(job):
    voice, text, dest = job
    if dest.exists() and dest.stat().st_size > 0:
        return  # resume: already rendered
    for attempt in range(3):
        with tempfile.TemporaryDirectory() as tmp:
            aiff = os.path.join(tmp, "a.aiff")
            try:
                # `say` occasionally hangs, especially with many running at once
                subprocess.run(["say", "-v", voice, "-r", RATE, "-o", aiff, text], check=True, timeout=30)
            except subprocess.TimeoutExpired:
                continue
            subprocess.run(["afconvert", aiff, "-o", str(dest), "-f", "m4af", "-d", "aac",
                            "-b", "32000", "-c", "1"], check=True)
            return
    sys.exit(f"say kept hanging on {text!r}")


def main():
    voice = pick_voice()
    all_texts = texts()
    fresh = "--fresh" in sys.argv  # re-record everything (e.g. after changing the voice)
    manifest = {t: f"s{i:04d}" for i, t in enumerate(all_texts, 1)}
    old = OUT / "speech.json"
    if old.exists() and json.loads(old.read_text()) != manifest:
        fresh = True  # numbering changed, existing files no longer match their text
    OUT.mkdir(exist_ok=True)
    for f in OUT.glob("*.m4a"):
        if fresh or f.stem not in manifest.values():
            f.unlink()
    jobs = [(voice, t, OUT / f"{name}.m4a") for t, name in manifest.items()]
    with ThreadPoolExecutor(max_workers=3) as pool:
        for n, _ in enumerate(pool.map(render, jobs), 1):
            if n % 200 == 0:
                print(f"{n}/{len(jobs)}")
    (OUT / "speech.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=0))
    print(f"{len(jobs)} clips with {voice} → {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
