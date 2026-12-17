#!/usr/bin/env python3
"""Pre-generate Hush Hoard levels into HushHoard/Resources/levels.json.
Same rules as Core/Sort.swift. Every level is played by a careful bot; the noise limit is the bot's
loudest moment plus a margin, so every level can be won. Usage: python3 tools/gen_levels.py [count]"""
import json, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from levelbot import shape, build, run, has_tail

CH = 20
def main(count):
    path0 = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HushHoard", "Resources", "levels.json")
    FROM = int(os.environ.get("FROM", "1"))   # keep levels below FROM from the current file
    out = json.load(open(path0))[:FROM - 1] if FROM > 1 else []
    for n in range(FROM, count + 1):
        sh = shape(n); best = None
        calm = 3 if n % CH == 0 else 2
        for att in range(40):
            rng = random.Random(n * 7919 + att * 104729)
            b = build(sh, rng, n)
            if b is None: continue
            # Fair board: the careful bot must clear it in at least 7 of 8 tries (no noise limit),
            # so a loss is about noise, never a board that jams.
            br = random.Random(n * 13 + att)
            peaks = sorted(p for p in (run(b, br, calm=calm, tail=has_tail(n)) for _ in range(8)) if p is not None)
            if len(peaks) < 7: continue
            p = peaks[len(peaks) // 2]
            cand = (b, p)
            if best is None or abs(p - 10) < abs(best[1] - 10): best = cand
            if n <= 10 or 5 <= p <= 14: break
        assert best, f"level {n}: no winnable layout"
        b, p = best
        r, c = sh[0], sh[1]
        def shelf(s):
            d = {"f": [x[1] if x else -1 for x in s['f']], "b": [[x[1] if x else -1 for x in l] for l in s['b']], "i": s['ice']}
            if any(s['ch']): d["ch"] = s['ch']
            if s['lock']: d["l"] = 1
            if s['hid']: d["h"] = 1
            if s.get('w'): d["w"] = 1
            if s.get('g'): d["g"] = 1
            if s.get('bm'): d["bm"] = s['bm']
            return d
        out.append({"n": n, "r": r, "c": c, "noise": max(8, p + sh[5]), "s": [shelf(s) for s in b]})
        if n % 50 == 0: print(n, file=sys.stderr)
    path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HushHoard", "Resources", "levels.json")
    json.dump(out, open(path, "w"), separators=(",", ":"))
    print("wrote", len(out), "levels")
main(int(sys.argv[1]) if len(sys.argv) > 1 else 600)
