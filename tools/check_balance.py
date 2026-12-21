#!/usr/bin/env python3
"""Balance gate: the careful bot replays every level with a seed the calibration never saw.
Fails when the noise limits drift from their targets (many levels far below the target win share,
or a level the bot almost never wins). Usage: python3 tools/check_balance.py [runs=40] [seed=11]
Runs in CI before unit tests in the modes `test` and `testflight` (about 3 minutes)."""
import json, random, sys, time
sys.dont_write_bytecode = True
from multiprocessing import Pool
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import levelbot as lb
from calibrate_noise import shelves as to_shelves, PATH, target

RUNS = int(sys.argv[1]) if len(sys.argv) > 1 else 40
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 11
MAX_FAR_BELOW = 10      # levels allowed more than 20 points below their target
MIN_WIN = 0.35          # no level may be won less often than this by the careful bot
# Known hard layouts (bot gets stuck on the board itself, not on the limit). They need new boards;
# until then they are listed here so the gate still catches every NEW bad level.
KNOWN_HARD = set()

def one(l):
    n = l['n']; rng = random.Random(n * 1000 + SEED)
    wins = stuck = 0
    for _ in range(RUNS):
        p = lb.run(to_shelves(l), rng, calm=3 if n % 20 == 0 else 2, tail=lb.has_tail(n))
        if p is None: stuck += 1
        elif p < l['noise']: wins += 1
    return n, l['noise'], wins / RUNS, stuck

if __name__ == '__main__':
    t = time.time()
    L = json.load(open(PATH))
    with Pool() as p: res = p.map(one, L, chunksize=8)
    far = sorted([(n, round(w, 2), target(n), lim, s) for n, lim, w, s in res if w < target(n) - 0.20], key=lambda x: x[1] - x[2])
    low = [(n, round(w, 2), lim, s) for n, lim, w, s in res if w < MIN_WIN and n not in KNOWN_HARD]
    for a, b in [(1, 6), (7, 20), (21, 40), (41, 80), (81, 160), (161, 300), (301, 450), (451, 600)]:
        xs = [w for n, lim, w, s in res if a <= n <= b]; ts = [target(n) for n, *_ in res if a <= n <= b]
        print(f'levels {a}-{b}: bot wins {100 * sum(xs) / len(xs):.1f}%, target {100 * sum(ts) / len(ts):.1f}%')
    print('more than 10 / 15 / 20 points below target:', *[sum(1 for n, lim, w, s in res if w < target(n) - g) for g in (0.10, 0.15, 0.20)])
    print('more than 15 points above target:', sum(1 for n, lim, w, s in res if w > target(n) + 0.15))
    print('far below (level, win share, target, limit, stuck runs):', far)
    print('levels where the bot is stuck in a quarter of the runs or more:', [(n, s) for n, lim, w, s in res if s * 4 >= RUNS])
    print(f'{time.time() - t:.0f} s')
    bad = []
    if len(far) > MAX_FAR_BELOW: bad.append(f'{len(far)} levels are more than 20 points below their target (allowed {MAX_FAR_BELOW}): re-run tools/calibrate_noise.py')
    if low: bad.append(f'levels the careful bot wins less than {int(MIN_WIN * 100)}% of the time: {low}')
    if bad:
        print('BALANCE CHECK FAILED:\n- ' + '\n- '.join(bad)); sys.exit(1)
    print('balance check passed')
