#!/usr/bin/env python3
"""Regenerate the given levels with a strict fairness gate: the careful bot must clear the board in
at least 22 of 24 tries with different seeds (no noise limit). Then run calibrate_noise.py.
Usage: python3 tools/regen_levels.py 94 138 154 ..."""
import json, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from levelbot import shape, build, run, has_tail
PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HushHoard", "Resources", "levels.json")
TRIES, NEED = 24, 22
SALT = int(os.environ.get("SALT", "0"))   # try other seeds when the default ones keep a jammy board

def regen(n):
    sh = shape(n); calm = 3 if n % 20 == 0 else 2; best = None
    for att in range(300):
        rng = random.Random(n * 7919 + att * 104729 + 17 + SALT * 1_000_003)
        b = build(sh, rng, n)
        if b is None: continue
        peaks = sorted(p for p in (run(b, random.Random(n * 131 + att * 7 + k), calm=calm, tail=has_tail(n)) for k in range(TRIES)) if p is not None)
        if len(peaks) < NEED: continue
        p = peaks[len(peaks) // 2]
        if best is None or abs(p - 10) < abs(best[1] - 10): best = (b, p)
        if 5 <= p <= 14: break
    return best, sh

def shelf(s):
    d = {"f": [x[1] if x else -1 for x in s['f']], "b": [[x[1] if x else -1 for x in l] for l in s['b']], "i": s['ice']}
    if any(s['ch']): d["ch"] = s['ch']
    if s['lock']: d["l"] = 1
    if s['hid']: d["h"] = 1
    if s.get('w'): d["w"] = 1
    if s.get('g'): d["g"] = 1
    if s.get('bm'): d["bm"] = s['bm']
    return d

if __name__ == '__main__':
    L = json.load(open(PATH)); done = []
    for n in map(int, sys.argv[1:]):
        best, sh = regen(n)
        if not best: print("no fair layout for", n); continue
        b, p = best
        L[n - 1] = {"n": n, "r": sh[0], "c": sh[1], "noise": max(8, p + sh[5]), "s": [shelf(s) for s in b]}
        done.append(n)
    json.dump(L, open(PATH, "w"), separators=(",", ":"))
    print("regenerated", len(done), done)
