#!/usr/bin/env python3
"""Checks the break pieces' written themes (docs/BREAK_SCORES.md) as they stand in
apple/HabitArenaKit/Sources/ArenaSound/Ambience/Compositions.swift: every phrase fills whole cycles
of its section's progression, and no note held a beat or more rubs against a chord it sounds over
(a semitone from a chord tone without being one; shorter passing notes may). Prints each phrase's
length and range. Exit code 1 if anything is wrong.

    python3 tools/break_themes.py [path/to/Compositions.swift]
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT = ROOT / "apple/HabitArenaKit/Sources/ArenaSound/Ambience/Compositions.swift"
LETTERS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name):
    m = re.fullmatch(r"([A-G])([#b]?)(-?\d+)", name)
    if not m:
        raise ValueError(f"not a note: {name}")
    pc = LETTERS[m.group(1)] + (1 if m.group(2) == "#" else -1 if m.group(2) == "b" else 0)
    return 12 * (int(m.group(3)) + 1) + pc


def parse(text):
    """A phrase as Phrase(_:) reads it: [(beat, beats, midi)], total beats."""
    at, notes = 0.0, []
    for tok in re.split(r"[ |]+", text.strip()):
        if not tok:
            continue
        name, length = tok.split(":")
        length = float(length)
        name = name.lstrip("~")
        if name != "-":
            notes.append((at, length, midi(name)))
        at += length
    return notes, at


def bracketed(src, start):
    """The text of the bracketed literal that opens at src[start] ('['), and where it ends."""
    depth = 0
    for i in range(start, len(src)):
        if src[i] == "[":
            depth += 1
        elif src[i] == "]":
            depth -= 1
            if depth == 0:
                return src[start:i + 1], i + 1
    raise ValueError("unbalanced brackets")


def top_level(literal):
    """The top-level items of an array literal, as text."""
    inner = literal.strip()[1:-1]
    items, depth, cur, quoted = [], 0, "", False
    for ch in inner:
        if ch == '"':
            quoted = not quoted
        if not quoted and ch in "[(":
            depth += 1
        elif not quoted and ch in "])":
            depth -= 1
        if ch == "," and depth == 0 and not quoted:
            items.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        items.append(cur.strip())
    return items


def strip_comments(src):
    return re.sub(r"//[^\n]*", "", src)


def phrases(body, name, lets):
    m = re.search(rf"\b{name} = \[", body)
    if not m:
        return []
    literal, _ = bracketed(body, m.end() - 1)
    out = []
    for section in top_level(literal):
        if section in lets:
            section = lets[section]
        out.append(re.findall(r'Phrase\("([^"]*)"\)', section))
    return out


def pieces(src):
    src = strip_comments(src)
    starts = [(m.start(), m.group(1)) for m in re.finditer(r"final class (\w+): Composer", src)]
    for k, (at, name) in enumerate(starts):
        end = starts[k + 1][0] if k + 1 < len(starts) else len(src)
        body = src[at:end]
        bpc = float(re.search(r"beatsPerChord = ([\d.]+)", body).group(1))
        m = re.search(r"progressions = \[", body)
        literal, _ = bracketed(body, m.end() - 1)
        prog = [[(float(r), [float(x) for x in t.split(",")])
                 for r, t in re.findall(r"Chord\(root: ([\d.]+), tones: \[([^\]]*)\]\)", sec)]
                for sec in top_level(literal)]
        lets = {}
        for lm in re.finditer(r"let (\w+) = \[", body):
            lit, _ = bracketed(body, lm.end() - 1)
            if "Phrase(" in lit:
                lets[lm.group(1)] = lit
        plan = []
        pm = re.search(r"plan = \[", body)
        if pm:
            lit, _ = bracketed(body, pm.end() - 1)
            plan = re.findall(r'"([^"]*)"', lit)
        yield name, bpc, prog, phrases(body, "leadPhrases", lets), phrases(body, "violinPhrases", lets), plan


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT
    problems = 0
    count = 0
    form = [0, 1, 0, 2, 1, 0]
    for name, bpc, prog, lead, violin, plan in pieces(path.read_text()):
        # The plan: every cue names a phrase the section has ("P", "D" and "B" the lead's; "V" and
        # "B" the violin's, or the lead's where the violin has none of its own).
        for p, row in enumerate(plan):
            sec = form[p]
            leads = lead[sec] if sec < len(lead) else []
            bows = (violin[sec] if sec < len(violin) else []) or leads
            for c, token in enumerate(row.split()):
                for cue in ([] if token == "-" else token.split("+")):
                    ok = cue == "M" and bool(leads or (lead[0] if lead else [])) or cue == "I" and bool(leads) or (
                        re.fullmatch(r"[PDBV]\d+", cue) is not None
                        and (cue[0] == "V" or int(cue[1:]) < len(leads))
                        and (cue[0] not in "VB" or int(cue[1:]) < len(bows)))
                    if not ok:
                        print(f"  PROBLEM {name} plan, part {p} cycle {c}: {cue} names no phrase")
                        problems += 1
        for role, table in (("lead", lead), ("violin", violin)):
            for sec, texts in enumerate(table):
                if sec >= len(prog):
                    print(f"  PROBLEM {name} {role}: phrases for a section with no progression")
                    problems += 1
                    continue
                chords = prog[sec]
                cycle = bpc * len(chords)
                for k, text in enumerate(texts):
                    count += 1
                    notes, beats = parse(text)
                    tag = f"{name} {role} {'ABC'[sec]}{k}"
                    lo, hi = min(n[2] for n in notes), max(n[2] for n in notes)
                    print(f"{tag}: {beats:g} beats, {len(notes)} notes, MIDI {lo}..{hi}")
                    if beats <= 0 or abs(beats / cycle - round(beats / cycle)) > 1e-9:
                        print(f"  PROBLEM {tag}: {beats:g} beats is not a whole number of cycles of {cycle:g}")
                        problems += 1
                    for at, length, m in notes:
                        if at % 0.5 > 1e-9:
                            print(f"  PROBLEM {tag}: the note at beat {at:g} is off the grid of half beats")
                            problems += 1
                        if length < 1:
                            continue
                        b = at
                        while b < at + length - 1e-9:
                            ci = int(b // bpc) % len(chords)
                            root, tones = chords[ci]
                            classes = {int(root + t) % 12 for t in tones}
                            pc = m % 12
                            if pc not in classes and ((pc + 1) % 12 in classes or (pc + 11) % 12 in classes):
                                print(f"  PROBLEM {tag}: MIDI {m} at beat {at:g} rubs against chord {ci} (root {root:g})")
                                problems += 1
                            b = (int(b // bpc) + 1) * bpc
    print(f"{count} phrases, {problems} problems")
    sys.exit(1 if problems or count == 0 else 0)


if __name__ == "__main__":
    main()
