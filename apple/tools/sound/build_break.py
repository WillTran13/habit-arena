#!/usr/bin/env python3
"""A break theme's recorded music (docs/SOUND_REVAMP_PLAN.md, section 5): from Will's takes
(made with Gemini, Lyria 3 Pro) to what the app plays.

  build_break.py THEME RAW_DIR OUT_DIR

RAW_DIR holds THEME-body-*.mp3 (the music, in any number) and THEME-close-1.mp3 (the closing),
and takes.json: the theme's key and, for a take the model made in another key, the semitones that
bring it home ("shift"), for example

  {"home": 65, "chimes": [89, 91, 93, 96, 98], "target_rms": -25.7,
   "takes": {"petals-body-1.mp3": {"shift": -4}, "petals-close-1.mp3": {"shift": 1, "from": 78}}}

For each take it:
  1. shifts the pitch if asked (rubberband: the tempo stays);
  2. a body: cuts the silence at the start and the fade-out at the end, keeping the part at its
     own level; the closing: cuts only silence (its ending is the point);
  3. sets the level: the bodies to the target RMS, the closing by its first 20 seconds, so its
     ending keeps its own quiet;
  4. checks the key (it must come out the same for every take);
  5. writes AAC at 32 kHz (the break sound's own rate, so it mixes with the coded nature as is)
     and OUT_DIR/sounds.json.
Needs ffmpeg (with rubberband) and numpy.
"""
import glob, json, os, subprocess, sys
import numpy as np

RATE = 32000
NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
MAJOR = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
MINOR = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def decode(path, shift=0):
    af = [f"aresample={RATE}"]
    if shift:
        af.insert(0, f"rubberband=pitch={2 ** (shift / 12):.6f}:pitchq=quality:formant=preserved")
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-af", ",".join(af), "-f", "f32le", "-ac", "2", "-"])
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


def db(x):
    return 20 * np.log10(max(1e-12, float(x)))


def levels(x, win=0.5):
    n = int(win * RATE)
    m = x.mean(axis=1)
    return n, np.array([db(np.sqrt(np.mean(m[i:i + n] ** 2))) for i in range(0, len(m) - n, n)])


def body_span(x):
    n, lv = levels(x)
    med = np.median(lv)
    start = next(i for i, v in enumerate(lv) if v > med - 12)
    end = len(lv) - 1 - next(i for i, v in enumerate(lv[::-1]) if v > med - 3)
    return start * n, (end + 1) * n


def closing_span(x):
    n, lv = levels(x)
    start = next(i for i, v in enumerate(lv) if v > -50)
    end = len(lv) - 1 - next(i for i, v in enumerate(lv[::-1]) if v > -60)
    return start * n, (end + 1) * n


def key_of(x):
    m = x.mean(axis=1)
    n = 16384
    win = np.hanning(n)
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    ok = (freqs > 80) & (freqs < 1500)
    pcs = np.round(69 + 12 * np.log2(freqs[ok] / 440)).astype(int) % 12
    c = np.zeros(12)
    for i in range(0, len(m) - n, n // 2):
        np.add.at(c, pcs, np.abs(np.fft.rfft(m[i:i + n] * win))[ok] ** 2)
    c /= c.sum()
    fit, key = max(((np.corrcoef(np.roll(p, k), c)[0, 1], f"{NAMES[k]} {mode}")
                    for p, mode in ((MAJOR, "major"), (MINOR, "minor")) for k in range(12)))
    return key, round(float(fit), 2)


def main(theme, raw_dir, out_dir):
    spec = json.load(open(os.path.join(raw_dir, "takes.json")))
    target = spec.get("target_rms", -27.5)
    takes = spec.get("takes", {})
    os.makedirs(out_dir, exist_ok=True)
    bodies, closing = [], None
    for path in sorted(glob.glob(os.path.join(raw_dir, f"{theme}-body-*.mp3"))) + sorted(glob.glob(os.path.join(raw_dir, f"{theme}-close-*.mp3")))[:1]:
        name = os.path.basename(path)
        shift = takes.get(name, {}).get("shift", 0)
        if takes.get(name, {}).get("skip"):
            print(f"{name}: skipped")
            continue
        is_close = "-close-" in name
        x = decode(path, shift)
        a, b = closing_span(x) if is_close else body_span(x)
        # "from": begin this take later (seconds into the take as made), for a closing whose first
        # part swells louder than the bodies: only its wind-down is used.
        if takes.get(name, {}).get("from"):
            a = max(a, int(takes[name]["from"] * RATE))
        part = x[a:b]
        ref = part[: 20 * RATE] if is_close else part
        gain = 10 ** ((target - db(np.sqrt(np.mean(ref ** 2)))) / 20)
        peak = np.abs(part).max() * gain
        if peak > 10 ** (-3 / 20):
            gain *= 10 ** (-3 / 20) / peak
        part = part * gain
        r = int(0.02 * RATE)
        ramp = np.linspace(0, 1, r)[:, None]
        part[:r] *= ramp
        part[-r:] *= ramp[::-1]
        out_name = "close.m4a" if is_close else name.replace(f"{theme}-", "").replace(".mp3", ".m4a")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                        "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", os.path.join(out_dir, out_name)],
                       input=part.astype(np.float32).tobytes(), check=True)
        key, fit = key_of(part)
        item = {"file": out_name, "seconds": round(len(part) / RATE, 2), "shift": shift, "from": round(a / RATE, 2),
                "to": round(b / RATE, 2), "gain_db": round(db(gain), 1), "peak_db": round(db(np.abs(part).max()), 1),
                "key": key, "key_fit": fit}
        print(f"{name:22s} shift {shift:+d}  kept {a / RATE:6.1f} to {b / RATE:6.1f} s  gain {db(gain):+5.1f} dB  key {key} ({fit})")
        if is_close:
            closing = item
        else:
            bodies.append(item)
    # A key and its relative minor share their notes (F major, D minor): compare the major one.
    def major(k):
        n, mode = k.split()
        return NAMES[(NAMES.index(n) + (3 if mode == "minor" else 0)) % 12]
    keys = {major(p["key"]) for p in bodies + ([closing] if closing else [])}
    if len(keys) > 1:
        print(f"WARNING: the takes measure in keys with different notes: {sorted(keys)}")
    manifest = {"theme": theme, "rate": RATE, "crossfade": spec.get("crossfade", 6.0), "home": spec["home"],
                "chimes": spec.get("chimes"), "bodies": bodies, "closing": closing}
    with open(os.path.join(out_dir, "sounds.json"), "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main(*sys.argv[1:4])
