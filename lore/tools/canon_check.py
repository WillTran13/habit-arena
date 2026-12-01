"""Check that a polished season (lore/seasons/<key>.md) keeps every canon sentence of its sealed season.

Read-only: it never writes. It lists canon sentences not found word for word (a reworded line shows up
here, so review each one), and whispers or verse lines that changed.
Usage: python3 lore/tools/canon_check.py content/sealed/<key>.seal lore/seasons/<key>.md [--near]
--near also prints, under each changed sentence, the closest sentence in the polished chapter and how alike
they are (0 to 1), so a reviewer can tell a reworded fact from a lost one.
"""
import base64, difflib, gzip, json, re, sys

def unseal(path):
    raw = open(path).read()
    head, _, body = raw.partition('\n')
    if not head.startswith('HABIT-ARENA SEALED'):
        body = raw
    return json.loads(gzip.decompress(base64.b64decode(''.join(body.split()))).decode())

def norm(t):
    # Drop quote marks and markdown emphasis so 'x' and "x" compare equal.
    t = re.sub(r"[\"'‘’“”*_]", "", t)
    return re.sub(r"\s+", " ", t).strip().lower()

def sentences(t):
    return [s for s in re.split(r'(?<=[.!?])\s+', t.strip()) if s]

near = '--near' in sys.argv
args = [a for a in sys.argv[1:] if not a.startswith('--')]
canon = unseal(args[0])
md = open(args[1]).read()
chapters = re.findall(r"\n### Chapter (\d)\.[^\n]*\n(.*?)(?=\n### )", md, re.S)
missing = 0
for (n, text), c in zip(chapters, canon['chapters']):
    body = norm(text)
    polished = [norm(p) for p in sentences(text)]
    for s in sentences(c['text']):
        if norm(s) not in body:
            missing += 1
            print(f"  ch{n} changed: {s}")
            if near and polished:
                best = max(polished, key=lambda p: difflib.SequenceMatcher(None, norm(s), p).ratio())
                print(f"      nearest ({difflib.SequenceMatcher(None, norm(s), best).ratio():.2f}): {best}")
wsec = md.split("### Whispers", 1)[1].split("\n### ", 1)[0]
whispers = re.findall(r"^\d+\. (?:\*\*\(changed\)\*\* )?(.+)$", wsec, re.M)
for i, (cw, pw) in enumerate(zip(canon['whispers'], whispers), 1):
    if norm(cw) != norm(pw):
        print(f"  W{i} changed: {cw}  ->  {pw}")
for part, key in (("### Epilogue", 'epilogue'), ("### Invocation", 'invocation')):
    if part in md:
        sec = norm(" ".join(re.findall(r"^> (.*)$", md.split(part, 1)[1].split("\n### ", 1)[0], re.M)))
        for line in canon[key]['lines']:
            if norm(line) not in sec:
                print(f"  {key} line changed: {line}")
print(f"{args[1].split('/')[-1]}: {len(chapters)} chapters, {len(whispers)} whispers, {missing} canon chapter sentences not found verbatim")
