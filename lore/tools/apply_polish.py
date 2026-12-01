"""Copy a polished season's story text into an opened season file, so nothing is retyped by hand.

Run it only after `python3 tools/content.py open <key>`. It changes only that open copy
(content/_open/<key>.json). Sealing it is still your own step: `python3 tools/content.py seal <key>`.

Usage:
  python3 lore/tools/apply_polish.py lore/seasons/<key>.md content/_open/<key>.json           (report only)
  python3 lore/tools/apply_polish.py lore/seasons/<key>.md content/_open/<key>.json --write   (write the open copy)

What it copies: the 6 chapter texts, the 17 whispers, the invocation lines and the epilogue lines.
Paragraphs stay paragraphs (a blank line between them, which the app's chapter sheet already splits on).
Markdown stars around written words (*a note*) are removed, because the app shows text as it is.

What it never copies: names, taglines, titles, mechanics, numbers, rewards and lore fields. If the
polished file proposes one of those (its section 1 table), the tool lists it, and you decide by hand.
"""
import json
import re
import sys


def parse(md):
    chapters = {}
    for n, title, text in re.findall(r"\n### Chapter (\d)\. ([^\n]*)\n(.*?)(?=\n### )", md, re.S):
        paras = [p.strip() for p in re.split(r"\n\s*\n", text.strip()) if p.strip()]
        paras = [re.sub(r"\s*\n\s*", " ", p) for p in paras]
        title = re.sub(r"\s*\(week \d+\).*$", "", title).strip()
        chapters[int(n)] = (title, "\n\n".join(plain(p) for p in paras))
    wsec = md.split("### Whispers", 1)[1].split("\n### ", 1)[0]
    whispers = [plain(w) for w in re.findall(r"^\d+\. (?:\*\*\(changed\)\*\* )?(.+)$", wsec, re.M)]

    def verse(head):
        if head not in md:
            return None
        sec = md.split(head, 1)[1].split("\n### ", 1)[0]
        return [plain(line[2:].rstrip()) for line in sec.split("\n") if line.startswith("> ")]

    return chapters, whispers, verse("### Invocation"), verse("### Epilogue")


def plain(text):
    return re.sub(r"\*+([^*]+?)\*+", r"\1", text).strip()


def proposals(md):
    sec = md.split("## 1.", 1)[1].split("\n## 2.", 1)[0] if "## 1." in md else ""
    rows = [r for r in sec.split("\n") if r.startswith("| ") and not r.startswith("|---")][1:]
    keep = ("tagline", "name", "crest", "flavor", "title", "reward", "gift")
    return [r for r in rows if any(k in r.split("|")[1].lower() for k in keep)]


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    if len(args) != 2:
        print(__doc__)
        return 2
    md = open(args[0], encoding="utf-8").read()
    try:
        data = json.load(open(args[1], encoding="utf-8"))
    except (OSError, ValueError):
        print(f"Cannot read {args[1]}. Open the season first: python3 tools/content.py open <key>")
        return 2
    chapters, whispers, invocation, epilogue = parse(md)
    problems, changes = [], []
    if len(chapters) != len(data["chapters"]):
        problems.append(f"the polished file has {len(chapters)} chapters, the season has {len(data['chapters'])}")
    for ch in data["chapters"]:
        title, text = chapters.get(ch["n"], (None, None))
        if text is None:
            continue
        if title != ch["title"]:
            problems.append(f"chapter {ch['n']}: title differs ('{title}' vs '{ch['title']}'); titles are not copied")
        if len(text.split()) < 60:
            problems.append(f"chapter {ch['n']}: only {len(text.split())} words")
        if text != ch["text"]:
            changes.append(f"chapter {ch['n']}: {len(ch['text'].split())} -> {len(text.split())} words")
            ch["text"] = text
    if len(whispers) != len(data["whispers"]):
        problems.append(f"the polished file has {len(whispers)} whispers, the season has {len(data['whispers'])}")
    else:
        for i, (old, new) in enumerate(zip(data["whispers"], whispers), 1):
            if old != new:
                changes.append(f"whisper {i} changes")
        data["whispers"] = whispers
    for key, lines in (("invocation", invocation), ("epilogue", epilogue)):
        if lines is None:
            continue
        if len(lines) < 4:
            problems.append(f"{key}: only {len(lines)} lines")
        elif lines != data[key]["lines"]:
            changes.append(f"{key}: {len(data[key]['lines'])} -> {len(lines)} lines")
            data[key]["lines"] = lines
    print(f"{args[0]} -> {args[1]}")
    for c in changes:
        print("  change:", c)
    for p in problems:
        print("  PROBLEM:", p)
    props = proposals(md)
    if props:
        print("  Not copied (decide by hand):")
        for r in props:
            print("   ", r[:160])
    if problems:
        print("Nothing written: fix the problems first.")
        return 1
    if "--write" in argv:
        with open(args[1], "w", encoding="utf-8") as f:
            f.write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        print(f"Written. Now seal it: python3 tools/content.py seal {data['key']}")
    else:
        print("Report only. Add --write to change the open copy.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
