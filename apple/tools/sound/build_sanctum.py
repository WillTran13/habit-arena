#!/usr/bin/env python3
"""The Weeping Sanctum's recorded music (docs/SANCTUM_SOUND.md): from the takes Will made with
Gemini (Lyria 3 Pro) to what the app plays.

  build_sanctum.py RAW_DIR OUT_DIR

RAW_DIR holds main-*.mp3, variant-*.mp3 (the music) and prayer-*.mp3 (the prayer), as
downloaded. For each take it:
  1. cuts the silence at the start and the fade-out at the end (the models add a fade even
     when asked not to): the piece keeps only the part at its own steady level;
  2. sets its level (RMS over the kept part) to the part's target, with the peak under -3 dBFS;
  3. estimates its key (chroma against the major and minor profiles), to check it is in D;
  4. writes it as AAC (.m4a) at its own sample rate, and lists it in sounds.json.
The app joins the pieces itself, with a crossfade (SanctumSound.swift, FilePiece).
Needs ffmpeg and numpy.
"""
import glob, json, os, subprocess, sys
import numpy as np

PARTS = {
    # part: (file patterns, target RMS dBFS, crossfade seconds, fade in at a fresh start)
    "music": (["main-*.mp3", "variant-*.mp3"], -27.0, 6.0, 3.0),
    "prayer": (["prayer-*.mp3"], -24.0, 3.0, 1.2),
}
NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
MAJOR = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])   # Krumhansl-Kessler
MINOR = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def decode(path):
    rate = int(subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                                        "stream=sample_rate", "-of", "csv=p=0", path]).decode().strip())
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-"])
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy(), rate


def db(x):
    return 20 * np.log10(max(1e-12, float(x)))


def steady_span(x, rate, win=0.5):
    """The span at the take's own level: from where it first comes within 12 dB of its median
    level, to where it last is within 3 dB of it (before the fade-out)."""
    n = int(win * rate)
    m = x.mean(axis=1)
    levels = np.array([db(np.sqrt(np.mean(m[i:i + n] ** 2))) for i in range(0, len(m) - n, n)])
    med = np.median(levels)
    start = next(i for i, v in enumerate(levels) if v > med - 12)
    end = len(levels) - 1 - next(i for i, v in enumerate(levels[::-1]) if v > med - 3)
    return start * n, (end + 1) * n


def key_of(x, rate):
    m = x.mean(axis=1)
    seg = m[: rate * 60] if len(m) > rate * 60 else m
    chroma = np.zeros(12)
    n = 8192
    win = np.hanning(n)
    for i in range(0, len(seg) - n, n // 2):
        spec = np.abs(np.fft.rfft(seg[i:i + n] * win))
        freqs = np.fft.rfftfreq(n, 1 / rate)
        ok = (freqs > 60) & (freqs < 2000)
        midi = 69 + 12 * np.log2(freqs[ok] / 440)
        np.add.at(chroma, np.round(midi).astype(int) % 12, spec[ok] ** 2)
    chroma /= chroma.sum()
    best = max(((np.corrcoef(np.roll(prof, k), chroma)[0, 1], f"{NAMES[k]} {mode}")
                for prof, mode in ((MAJOR, "major"), (MINOR, "minor")) for k in range(12)))
    return best[1], round(float(best[0]), 2)


def main(raw_dir, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    manifest = {"parts": {}}
    for part, (patterns, target, xfade, fade_in) in PARTS.items():
        pieces = []
        files = sorted(f for p in patterns for f in glob.glob(os.path.join(raw_dir, p)))
        for path in files:
            x, rate = decode(path)
            a, b = steady_span(x, rate)
            body = x[a:b]
            rms = np.sqrt(np.mean(body ** 2))
            gain = 10 ** ((target - db(rms)) / 20)
            peak = np.abs(body).max() * gain
            if peak > 10 ** (-3 / 20):
                gain *= 10 ** (-3 / 20) / peak
            body = body * gain
            # 20 ms ramps at the cut edges: no click even before the crossfade covers them.
            r = int(0.02 * rate)
            ramp = np.linspace(0, 1, r)[:, None]
            body[:r] *= ramp
            body[-r:] *= ramp[::-1]
            name = os.path.splitext(os.path.basename(path))[0]
            out = os.path.join(out_dir, f"{part}-{name}.m4a" if not name.startswith(part) else f"{name}.m4a")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "2", "-i", "-",
                            "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out],
                           input=body.astype(np.float32).tobytes(), check=True)
            key, fit = key_of(body, rate)
            pieces.append({"file": os.path.basename(out), "seconds": round(len(body) / rate, 2), "rate": rate,
                           "from": round(a / rate, 2), "to": round(b / rate, 2), "gain_db": round(db(gain), 1),
                           "peak_db": round(db(np.abs(body).max()), 1), "key": key, "key_fit": fit})
            print(f"{part:7s} {os.path.basename(path):16s} kept {a / rate:6.2f} to {b / rate:6.2f} s  gain {db(gain):+5.1f} dB  "
                  f"peak {db(np.abs(body).max()):5.1f} dB  key {key} ({fit})")
        manifest["parts"][part] = {"crossfade": xfade, "fade_in": fade_in, "pieces": pieces}
    # The prayer's order (Will, November 30, 2026): his favorite take first, then the other, in turn.
    manifest["parts"]["prayer"]["order"] = "in turn"
    manifest["parts"]["music"]["order"] = "shuffled"
    with open(os.path.join(out_dir, "sounds.json"), "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
