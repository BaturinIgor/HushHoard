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
        out.append({'f': row(s['f']), 'b': [row(b) for b in s['b']], 'ice': s['i'], 'ch': s.get('ch', [0, 0, 0]), 'lock': s.get('l', 0)})
    return out

def margin(n):
    inch = (n - 1) % 20 + 1
    if n <= 10: return 5
    m = 3
    if inch <= 3 and n > 20: m += 2          # rest after a boss
    if inch == 20: m -= 1                    # boss is tight
    return m

if __name__ == '__main__':
  L = json.load(open(PATH))
  for l in L:
    n = l['n']; rng = random.Random(n * 31)
    peaks = sorted(p for p in (lb.run(shelves(l), rng, calm=3 if n % 20 == 0 else 2) for _ in range(10)) if p is not None)
    if not peaks: continue
    q = peaks[min(len(peaks) - 1, int(len(peaks) * (0.7 if n <= 40 else 0.5)))]
    l['noise'] = max(8, min(30, q + margin(n)))
  json.dump(L, open(PATH, "w"), separators=(",", ":"))
  print("calibrated", len(L))
