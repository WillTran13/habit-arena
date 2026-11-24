#!/usr/bin/env python3
"""How loud the break themes sound, compared with each other (docs/BREAK_THEMES.md).

Plain RMS counts every frequency the same, but at the quiet level of break music the ear hears
little below about 100 Hz, and a laptop's speakers play almost none of it. A theme whose energy
sits in a low swell measures as loud as the others and sounds quieter. This script reads the
steady minute of each theme that arena-sounds writes (steady-<theme>.wav: 5:30 to 6:30) and
reports, per theme:

  * the plain RMS level (dB),
  * the A-weighted level (dB(A)-style: the ear's weighting at low levels, IEC 61672), and its
    distance from the themes' mean: the themes are levelled by it,
  * the integrated loudness (LUFS, ITU-R BS.1770-4, the measure streaming services level songs
    by: Apple Music plays them at -16 LUFS, Spotify at -14) and its distance from the mean,
  * the share of energy below 100 Hz, 100-250 Hz, 250 Hz-1 kHz, 1-4 kHz and above.

The two measures disagree where a theme's energy sits (LUFS counts 100 to 250 Hz fully, A-weighting
much less): on November 24, 2026 the deep measured 2.8 LU over the mean and the snow 2.8 LU under,
with all ten within 0.4 dB A-weighted. Zwicker's model (ISO 532-1) ranked them a third way, within
2 phon. No measure settles it; the ear does.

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


def k_weight_response(f, rate):
    """BS.1770's K-weighting at frequencies f (Hz) for this sample rate: a +4 dB high shelf
    (1.5 kHz, Q 0.707) and a high pass (38 Hz, Q 0.5), each a biquad derived for the rate (as
    pyloudnorm does; at 48 kHz they are the standard's coefficients)."""
    f = np.asarray(f, dtype=np.float64)
    z = np.exp(-2j * np.pi * f / rate)

    def biquad(b, a):
        return (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)

    g, q, fc = 4.0, 1 / np.sqrt(2), 1500.0
    amp = 10 ** (g / 40)
    w0 = 2 * np.pi * fc / rate
    al, c, sa = np.sin(w0) / (2 * q), np.cos(w0), np.sqrt(amp)
    shelf = biquad([amp * ((amp + 1) + (amp - 1) * c + 2 * sa * al), -2 * amp * ((amp - 1) + (amp + 1) * c),
                    amp * ((amp + 1) + (amp - 1) * c - 2 * sa * al)],
                   [(amp + 1) - (amp - 1) * c + 2 * sa * al, 2 * ((amp - 1) - (amp + 1) * c),
                    (amp + 1) - (amp - 1) * c - 2 * sa * al])
    q, fc = 0.5, 38.0
    w0 = 2 * np.pi * fc / rate
    al, c = np.sin(w0) / (2 * q), np.cos(w0)
    high_pass = biquad([(1 + c) / 2, -(1 + c), (1 + c) / 2], [1 + al, -2 * c, 1 - al])
    return shelf * high_pass


def lufs(x, rate):
    """Integrated loudness in LUFS (ITU-R BS.1770-4) of a (frames, channels) signal, left and
    right weighted 1: K-weighted, in 400 ms blocks every 100 ms, gated at -70 LUFS and then at
    10 LU under the level of the blocks kept. The filter is applied in the frequency domain; on
    the steady minutes it gives pyloudnorm's numbers to 0.001 LU."""
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x[:, None]
    n = x.shape[0]
    block, step = int(round(0.4 * rate)), int(round(0.1 * rate))
    if n < block:
        return float("-inf")
    h = k_weight_response(np.fft.rfftfreq(n, 1 / rate), rate)
    y = np.stack([np.fft.irfft(np.fft.rfft(x[:, c]) * h, n) for c in range(x.shape[1])], axis=1)
    sq = np.cumsum(np.pad(y * y, ((1, 0), (0, 0))), axis=0)
    starts = np.arange(0, n - block + 1, step)
    power = ((sq[starts + block] - sq[starts]) / block).sum(axis=1)
    loud = -0.691 + 10 * np.log10(np.maximum(power, 1e-20))
    keep = loud > -70
    if not keep.any():
        return float("-inf")
    gate = -0.691 + 10 * np.log10(power[keep].mean()) - 10
    keep &= loud > gate
    return float(-0.691 + 10 * np.log10(power[keep].mean()))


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
        rms, a, shares = levels(x, rate)
        rows.append((theme, rms, a, lufs(x, rate), shares))
    if not rows:
        print("no steady-<theme>.wav here: run ./build.sh ambience first")
        sys.exit(1)
    mean_a = sum(r[2] for r in rows) / len(rows)
    mean_l = sum(r[3] for r in rows) / len(rows)
    print("theme\trms_db\ta_db\tvs_mean\tlufs\tvs_mean\t" + "\t".join(f"{lo}-{hi}Hz" for lo, hi in BANDS))
    for theme, rms, a, loud, shares in rows:
        print(f"{theme}\t{rms:.1f}\t{a:.1f}\t{a - mean_a:+.1f}\t{loud:.1f}\t{loud - mean_l:+.1f}\t"
              + "\t".join(f"{s * 100:.0f}%" for s in shares))
    print(f"mean\t\t{mean_a:.1f}\t\t{mean_l:.1f}")
    # The nature under the music (the same minute, rendered apart), A-weighted and in LUFS.
    pairs = [(t, p) for t, p in sorted(parts.items()) if "music" in p and "nature" in p]
    if pairs:
        print("\ntheme\tmusic_a_db\tnature_a_db\tnature_under_db\tnature_under_lu")
        for theme, p in pairs:
            mx, mr = read_wav(os.path.join(folder, p["music"]))
            nx, nr = read_wav(os.path.join(folder, p["nature"]))
            music, nature = levels(mx, mr)[1], levels(nx, nr)[1]
            print(f"{theme}\t{music:.1f}\t{nature:.1f}\t{music - nature:.1f}\t{lufs(mx, mr) - lufs(nx, nr):.1f}")


if __name__ == "__main__":
    main()
