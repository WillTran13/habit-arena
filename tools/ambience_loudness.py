#!/usr/bin/env python3
"""How loud the break themes sound, compared with each other (docs/BREAK_THEMES.md).

Plain RMS counts every frequency the same, but at the quiet level of break music the ear hears
little below about 100 Hz, and a laptop's speakers play almost none of it. A theme whose energy
sits in a low swell measures as loud as the others and sounds quieter. This script reads the
steady minute of each theme that arena-sounds writes (steady-<theme>.wav: 5:30 to 6:30) and
reports, per theme:

  * the plain RMS level (dB),
  * the A-weighted level (dB(A)-style: the ear's weighting at low levels, IEC 61672),
  * its distance from the themes' mean A-weighted level (what to move each theme's music by),
  * the share of energy below 100 Hz, 100-250 Hz, 250 Hz-1 kHz, 1-4 kHz and above.

Usage: python3 tools/ambience_loudness.py DIR
"""
import os
import sys
import wave

import numpy as np

BANDS = [(20, 100), (100, 250), (250, 1000), (1000, 4000), (4000, 16000)]


def read_wav(path):
    """The samples as floats in -1 ... 1, shape (frames, channels), and the sample rate."""
    with wave.open(path, "rb") as w:
        n, ch, width, rate = w.getnframes(), w.getnchannels(), w.getsampwidth(), w.getframerate()
        raw = w.readframes(n)
    if width == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768
    elif width == 4:
        x = np.frombuffer(raw, dtype="<f4").astype(np.float64)
    else:
        raise ValueError(f"{path}: {width}-byte samples")
    return x.reshape(-1, ch), rate


def a_weight_db(f):
    """The A-weighting curve in dB at frequencies f (Hz): 0 dB at 1 kHz."""
    f = np.maximum(np.asarray(f, dtype=np.float64), 1e-3)
    f2 = f * f
    ra = (12194.0 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2))
    return 20 * np.log10(np.maximum(ra, 1e-12)) + 2.0


def levels(x, rate):
    """Plain RMS (dB), A-weighted RMS (dB) and the band shares of a (frames, channels) signal."""
    rms = 10 * np.log10(max(1e-20, float((x ** 2).mean())))
    n = x.shape[0]
    f = np.fft.rfftfreq(n, 1 / rate)
    gain = 10 ** (a_weight_db(f) / 10)
    weighted, spectrum = 0.0, np.zeros_like(f)
    for ch in range(x.shape[1]):
        power = np.abs(np.fft.rfft(x[:, ch])) ** 2
        spectrum += power
        weighted += float((power * gain).sum())
    # Parseval for a one-sided spectrum: mean square = 2 * sum |X|^2 / n^2 (near enough here).
    a = 10 * np.log10(max(1e-20, 2 * weighted / (n * n) / x.shape[1]))
    total = spectrum[f >= 20].sum() or 1.0
    shares = [float(spectrum[(f >= lo) & (f < hi)].sum() / total) for lo, hi in BANDS]
    return rms, a, shares


def split_files(names):
    """The steady minutes in a folder: the whole themes (steady-<theme>.wav), and the music and
    nature apart (steady-music-<theme>.wav, steady-nature-<theme>.wav) as {theme: {part: name}}."""
    themes, parts = [], {}
    for name in sorted(names):
        if not (name.startswith("steady-") and name.endswith(".wav")):
            continue
        stem = name[len("steady-"):-4]
        kind, _, theme = stem.partition("-")
        if kind in ("music", "nature") and theme:
            parts.setdefault(theme, {})[kind] = name
        else:
            themes.append((stem, name))
    return themes, parts


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    folder = sys.argv[1]
    themes, parts = split_files(os.listdir(folder))
    rows = []
    for theme, name in themes:
        x, rate = read_wav(os.path.join(folder, name))
        rows.append((theme, *levels(x, rate)))
    if not rows:
        print("no steady-<theme>.wav here: run ./build.sh ambience first")
        sys.exit(1)
    mean_a = sum(r[2] for r in rows) / len(rows)
    print("theme\trms_db\ta_db\tvs_mean\t" + "\t".join(f"{lo}-{hi}Hz" for lo, hi in BANDS))
    for theme, rms, a, shares in rows:
        print(f"{theme}\t{rms:.1f}\t{a:.1f}\t{a - mean_a:+.1f}\t" + "\t".join(f"{s * 100:.0f}%" for s in shares))
    # The nature under the music, as the ear weighs them (the same minute, rendered apart).
    pairs = [(t, p) for t, p in sorted(parts.items()) if "music" in p and "nature" in p]
    if pairs:
        print("\ntheme\tmusic_a_db\tnature_a_db\tnature_under_db")
        for theme, p in pairs:
            music = levels(*read_wav(os.path.join(folder, p["music"])))[1]
            nature = levels(*read_wav(os.path.join(folder, p["nature"])))[1]
            print(f"{theme}\t{music:.1f}\t{nature:.1f}\t{music - nature:.1f}")


if __name__ == "__main__":
    main()
