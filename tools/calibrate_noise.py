#!/usr/bin/env python3
"""Re-set each level's noise limit from many careful-bot runs: the 70th-percentile peak of won runs
(median for long levels) plus a small margin (sawtooth: rest levels after a boss get more). Usage: python3 tools/calibrate_noise.py"""
import json, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import levelbot as lb
PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HushHoard", "Resources", "levels.json")

def shelves(l):
    out = []; i = 0
    for s in l['s']:
        def row(r):
            nonlocal i
            o = []
            for k in r:
                if k == -1: o.append(None)
                else: i += 1; o.append((i, k))
            return o
        out.append({'f': row(s['f']), 'b': [row(b) for b in s['b']], 'ice': s['i'], 'ch': s.get('ch', [0, 0, 0]), 'lock': s.get('l', 0),
                    'w': s.get('w', 0), 'g': s.get('g', 0), 'bm': s.get('bm', 0)})
    return out

def target(n):
    """Share of careful-bot runs that must fit under the limit (sawtooth inside each 20-level chapter)."""
    inch = (n - 1) % 20 + 1
    if n <= 10: return 0.97
    if n <= 40: return 0.9 if inch != 20 else 0.75
    if inch <= 3: return 0.92        # rest after a boss
    if inch == 20: return 0.62       # boss
    if inch >= 16: return 0.72       # climb to the boss
    return 0.82

RUNS = 16

if __name__ == '__main__':
  L = json.load(open(PATH)); hard = []
  for l in L:
    n = l['n']; rng = random.Random(n * 31)
    res = [lb.run(shelves(l), rng, calm=3 if n % 20 == 0 else 2, tail=lb.has_tail(n)) for _ in range(RUNS)]
    peaks = sorted(p for p in res if p is not None)
    # Runs where the bot got stuck count as losses at any limit, so the share is over ALL runs.
    need = int(round(target(n) * RUNS))
    # Too hard for the target share: use the highest won peak, so every winnable run still fits.
    if len(peaks) < need: hard.append((n, len(peaks))); q = peaks[-1] if peaks else 20
    else: q = peaks[need - 1]
    l['noise'] = max(8, min(30, q + 1))
  json.dump(L, open(PATH, "w"), separators=(",", ":"))
  print("calibrated", len(L), "too hard (bot stuck too often):", len(hard), hard)
