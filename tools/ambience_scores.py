#!/usr/bin/env python3
"""Draws and checks the break pieces' scores (docs/BREAK_THEMES.md).

The arena-sounds tool writes each theme's first 20 minutes (seed 7) as score-<theme>.tsv:
every note (time, voice, MIDI note, velocity, length) and every chord change (voice "chord",
with the part of the form and the chord's notes). This script reads them and

  * draws each score as a piano roll (score-<theme>.png): the chords in grey, the notes in the
    colour of their voice, the parts of the form marked along the top;
  * counts, per theme and voice: notes a minute, and "rubs": notes that start a semitone from a
    chord tone without being one (a minor second against the harmony), and notes still ringing
    into a chord they rub against;
  * measures how much the melodies repeat themselves: the share of four-note interval patterns
    that come back (a melody walked at random scores near 0; one built on motifs, well above).

Usage: python3 tools/ambience_scores.py DIR [--png]
"""
import csv
import os
import sys
from collections import Counter, defaultdict

SECTIONS = {0: "A", 1: "B", 2: "C"}
FORM = [0, 1, 0, 2, 1, 0]
# Voices that hold the harmony itself (always chord tones): not counted for rubs.
HARMONY = {"pad", "strings", "organ", "sub"}


def read(path):
    notes, chords = [], []
    with open(path, newline="") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            at, midi, length = float(row["at"]), float(row["midi"]), float(row["length"])
            if row["voice"] == "chord":
                tones = [int(x) for x in row["tones"].split()] if row["tones"] else []
                chords.append({"at": at, "length": length, "part": int(row["part"]), "tones": tones,
                               "classes": {t % 12 for t in tones}})
            else:
                notes.append({"at": at, "voice": row["voice"], "midi": midi, "vel": float(row["velocity"]), "length": length})
    return notes, chords


def chord_at(chords, t):
    best = None
    for c in chords:
        if c["at"] <= t + 1e-6:
            best = c
        else:
            break
    return best


def rubs(pc, classes):
    return pc not in classes and (((pc + 1) % 12) in classes or ((pc + 11) % 12) in classes)


def check(notes, chords):
    per_voice = defaultdict(lambda: {"n": 0, "rub": 0, "ring_rub": 0})
    for n in notes:
        v = per_voice[n["voice"]]
        v["n"] += 1
        if n["voice"] in HARMONY or n["voice"] == "whale":
            continue
        pc = round(n["midi"]) % 12
        c = chord_at(chords, n["at"])
        if c and rubs(pc, c["classes"]):
            v["rub"] += 1
        # still ringing (with a little decay allowance) into a later chord it rubs against
        end = n["at"] + n["length"] * 0.8
        for c2 in chords:
            if n["at"] + 0.05 < c2["at"] < end and rubs(pc, c2["classes"]):
                v["ring_rub"] += 1
                break
    return per_voice


def repetition(midis, k=4):
    """Share of k-note interval patterns that occur more than once."""
    iv = [round(b - a) for a, b in zip(midis, midis[1:])]
    grams = [tuple(iv[i:i + k - 1]) for i in range(len(iv) - k + 2)]
    if not grams:
        return 0.0
    c = Counter(grams)
    return sum(1 for g in grams if c[g] > 1) / len(grams)


def draw(name, notes, chords, out):
    """Two panels: the whole 20 minutes, and the first five (the usual break) up close."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    palette = ["#d1495b", "#00798c", "#edae49", "#30638e", "#66a182", "#8d5a97", "#e07a5f", "#3d405b", "#81b29a", "#f2cc8f"]
    voices = sorted({n["voice"] for n in notes})
    colours = {v: palette[i % len(palette)] for i, v in enumerate(voices)}
    fig, axes = plt.subplots(2, 1, figsize=(22, 12), dpi=80)
    for ax, (t0, t1, tick) in zip(axes, [(0, 1200, 60), (0, 300, 15)]):
        for c in chords:
            if c["at"] > t1:
                break
            for t in c["tones"]:
                ax.add_patch(plt.Rectangle((c["at"], t - 0.45), c["length"], 0.9, color="#ececec", lw=0))
        for n in notes:
            if n["at"] > t1:
                continue
            harmony = n["voice"] in HARMONY
            h = 0.35 if harmony else 0.8
            ax.add_patch(plt.Rectangle((n["at"], n["midi"] - h / 2), max(0.25, n["length"]), h, color=colours[n["voice"]],
                                       alpha=0.25 if harmony else 0.45 + 0.55 * min(1, n["vel"] * 2), lw=0))
        seen = set()
        for c in chords:
            if c["part"] not in seen and c["at"] <= t1:
                seen.add(c["part"])
                ax.axvline(c["at"], color="black", lw=1)
                ax.text(c["at"] + (t1 - t0) / 300, 101, f'{SECTIONS[FORM[c["part"] % len(FORM)]]} ({c["part"]})', fontsize=11)
        for b in [240 + 300 * k for k in range(4)]:
            ax.axvspan(b, b + 46, color="#5aa0ff", alpha=0.08)
        ax.set_xlim(t0, t1)
        ax.set_ylim(24, 104)
        ax.set_xticks(range(t0, t1 + 1, tick))
        ax.set_xticklabels([f"{x // 60}:{x % 60:02d}" for x in range(t0, t1 + 1, tick)])
        ax.set_ylabel("MIDI note")
    axes[0].set_title(f"{name}: 20 minutes (top) and the first five (bottom), seed 7")
    axes[0].legend(handles=[plt.Rectangle((0, 0), 1, 1, color=colours[v]) for v in voices], labels=voices, loc="lower right", fontsize=10, ncol=len(voices))
    fig.tight_layout()
    fig.savefig(out)
    plt.close(fig)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    folder = sys.argv[1]
    png = "--png" in sys.argv
    print("theme\tvoice\tnotes\tper_min\trubs\tring_rubs\trepeat4")
    for f in sorted(os.listdir(folder)):
        if not (f.startswith("score-") and f.endswith(".tsv")):
            continue
        name = f[len("score-"):-len(".tsv")]
        notes, chords = read(os.path.join(folder, f))
        stats = check(notes, chords)
        for voice, v in sorted(stats.items()):
            line = [n["midi"] for n in notes if n["voice"] == voice]
            print(f'{name}\t{voice}\t{v["n"]}\t{v["n"] / 20:.1f}\t{v["rub"]}\t{v["ring_rub"]}\t{repetition(line):.2f}')
        if png:
            draw(name, notes, chords, os.path.join(folder, f"score-{name}.png"))


if __name__ == "__main__":
    main()
