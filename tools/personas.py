#!/usr/bin/env python3
"""Player-persona bots: different skill and habits play the real levels.json with the real economy
(win coins, stars, rescues, continues, boosters, daily gift, streaks, shop) to find walls, coin
droughts and the moments a purchase is wanted. Igor (Dec 21): bots of several levels for balance.

  python3 tools/personas.py [last_level] [out.json]

Model, not truth: skill = how often a move is a blunder and how fuzzy the choice is (the careful
level bot is "good"). Live events are folded into one coins-per-day figure (LIVE_*)."""
import json, os, random, sys, statistics as st
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import levelbot as lb
from calibrate_noise import shelves as to_shelves, PATH

# economy (mirror of Core/Player.swift, Services/RC.swift, store_catalog.json)
PRICE = {'undo': 60, 'shuffle': 90, 'lullaby': 120}
CONTINUE = [250, 500, 900]
HOARD_FROM, HOARD_MAX = 20, 24
LULL_PER_ATTEMPT = 2     # RC lullaby_per_attempt
def hoard_cost(rank): return 400 + 150 * rank     # Hall.hoardCost: 550 … 4000, 54 600 in all
FREE_UNTIL = 40
DAILY = [(50, {}), (0, {'undo': 1}), (100, {}), (0, {'shuffle': 1}), (150, {}), (0, {'lullaby': 1}), (300, {'undo': 1, 'shuffle': 1, 'lullaby': 1})]
HALL_STARS = 8 * (3 + 5 + 7)
LIVE_MANY, LIVE_FEW = 300, 90      # coins a day from supplies + race + expedition + weekly event (from level 14), rough
SEC_PER_MOVE = 1.6

def win_coins(n, stars): return (15 + min(25, n // 4) + 5 * stars) * (2 if n % 20 == 0 else 1)
def streak_reward(k):
    if k == 3: return 60, {}
    if k == 5: return 100, {'undo': 1}
    if k == 10: return 200, {'shuffle': 1, 'lullaby': 1}
    if k > 10 and k % 5 == 0: return 150, {'undo': 1}
    return 0, {}
def free_rescue(n): return n <= FREE_UNTIL or ((n - 1) % 20 >= 15 and n % 20 != 0)

SKILL = {  # blunder = share of random moves; fuzz = noise added to move scores; memory = avoids repeating positions
    'novice': dict(blunder=0.16, fuzz=30, memory=False),
    'casual': dict(blunder=0.07, fuzz=14, memory=False),
    'good':   dict(blunder=0.02, fuzz=4, memory=True),
    'expert': dict(blunder=0.0, fuzz=0, memory=True, tries=2),   # looks ahead: best of 2 plans
}
PERSONAS = {
    # name: skill, attempts a day, watches ads, spends coins on continues/boosters, real-money budget $
    'novice_free_few':   dict(skill='novice', per_day=8,  ads=False, spend=True,  usd=0),
    'novice_ads':        dict(skill='novice', per_day=15, ads=True,  spend=True,  usd=0),
    'casual_ads':        dict(skill='casual', per_day=20, ads=True,  spend=True,  usd=0),
    'casual_small_payer':dict(skill='casual', per_day=20, ads=True,  spend=True,  usd=6),
    'casual_whale':      dict(skill='casual', per_day=40, ads=False, spend=True,  usd=10000),
    'novice_never_spends':dict(skill='novice', per_day=12, ads=False, spend=False, usd=0),
    'casual_never_spends':dict(skill='casual', per_day=20, ads=False, spend=False, usd=0),
    'good_ads_many':     dict(skill='good',   per_day=40, ads=True,  spend=True,  usd=0),
    'good_saver_noads':  dict(skill='good',   per_day=25, ads=False, spend=False, usd=0),
    'expert_free':       dict(skill='expert', per_day=40, ads=False, spend=False, usd=0),
}

def take_triple(s):
    """Free helper: carries one whole kind-triple away (fronts first)."""
    spots = {}
    for i, t in enumerate(s.sh):
        for k in range(3):
            if t['f'][k]: spots.setdefault(t['f'][k][1], []).append((i, None, k))
        for l in range(len(t['b'])):
            for k in range(3):
                if t['b'][l][k]: spots.setdefault(t['b'][l][k][1], []).append((i, l, k))
    kinds = [k for k, v in spots.items() if len(v) >= 3 and k >= 0]
    if not kinds: return False
    kind = max(kinds, key=lambda k: sum(1 for x in spots[k] if x[1] is None))
    for i, l, k in spots[kind][:3]:
        if l is None: s.sh[i]['f'][k] = None; s.sh[i]['ch'][k] = 0
        else: s.sh[i]['b'][l][k] = None
    for t in s.sh: t['b'] = [l for l in t['b'] if any(l)]
    for i in range(len(s.sh)): s.step(i)
    return True

def shuffle(s, rng):
    pool = []
    for t in s.sh:
        if lb.pick_blocked(t): continue
        pool += [t['f'][k] for k in range(3) if t['f'][k] and not t['ch'][k]]
        for l in t['b']: pool += [x for x in l if x]
    for _ in range(40):
        rng.shuffle(pool); p = list(pool); snap = [(list(t['f']), [list(l) for l in t['b']]) for t in s.sh]
        for t in s.sh:
            if lb.pick_blocked(t): continue
            for k in range(3):
                if t['f'][k] and not t['ch'][k]: t['f'][k] = p.pop()
            for l in t['b']:
                for k in range(3):
                    if l[k]: l[k] = p.pop()
        if not any(lb.is_triple(r) for t in s.sh for r in [t['f']] + t['b']): return
        for t, (f, b) in zip(s.sh, snap): t['f'], t['b'] = f, b

def settle(s):
    if s.items() == 0 or lb.only_rainbows(s.sh): s.state = 'won'
    elif s.noise >= s.max: s.state = 'woke'
    elif not lb.moves(s): s.state = 'stuck'
    else: s.state = 'p'

PITY = tuple(int(x) for x in os.environ.get('PITY', '2,2,6').split(','))   # from, step, max (RC pity_from / pity_step / pity_max)
def pity(attempt_no):
    """Extra noise room on this attempt at one level: +2 on the third try, +4 on the fourth, +6 from the fifth."""
    return min(PITY[2], PITY[1] * max(0, attempt_no - PITY[0]))

def attempt(l, P, W, rng, ad_used, extra=0):
    """One attempt at a level. W = wallet (mutated). Returns dict(result, moves, peak, pay_moment, ...)."""
    n = l['n']; sk = SKILL[P['skill']]
    s = lb.S(to_shelves(l), l['noise'] + extra, 3 if n % 20 == 0 else 2, lb.has_tail(n))
    lulls = 0
    seen = set(); peak = 0; rescued = False; continues = 0; ev = dict(free=0, ad=0, paid=0, lull=0, shuf=0, short=0, usd=0.0)
    def buy(b):
        if W['b'].get(b, 0) > 0: W['b'][b] -= 1; return True
        if P['spend'] and W['coins'] >= PRICE[b] + (300 if P['skill'] != 'novice' else 0):   # keeps a small reserve
            W['coins'] -= PRICE[b]; W['spent'] += PRICE[b]; return True
        return False
    for _ in range(600):
        if s.state == 'p':
            ms = lb.moves(s)
            if not ms: s.state = 'stuck'; continue
            scored = sorted(ms, key=lambda m: -(lb.score(s, m, rng) + rng.random() * sk['fuzz']))
            best = scored[0]
            triple_now = lb.score(s, best, random.Random(0)) >= 100
            # one move from waking and no triple at hand: lullaby (halves the noise)
            if s.noise >= s.max - 1 and not triple_now and lulls < LULL_PER_ATTEMPT and buy('lullaby'):
                s.noise //= 2; ev['lull'] += 1; lulls += 1
            if rng.random() < sk['blunder']: best = rng.choice(ms)
            elif sk['memory']:
                for m in scored[:6]:
                    snap = ([dict(f=list(x['f']), b=[list(q) for q in x['b']], ice=x['ice'], ch=list(x['ch']), lock=x['lock'], w=x['w'], g=x['g'], bm=x['bm']) for x in s.sh], s.noise, s.state, s.mv)
                    s.move(*m); kk = lb.key(s)
                    if kk not in seen: seen.add(kk); best = None; break
                    s.sh, s.noise, s.state, s.mv = snap
            if best: s.move(*best)
            peak = max(peak, s.noise)
            continue
        if s.state == 'won': break
        woke = s.state == 'woke'
        if not woke and buy('shuffle'):
            shuffle(s, rng); ev['shuf'] += 1; settle(s)
            if s.state != 'stuck': continue
        def rescue():
            if woke: s.noise = s.max // 3
            elif not take_triple(s): shuffle(s, rng)
            settle(s)
            if s.state == 'stuck': take_triple(s) or shuffle(s, rng); settle(s)
        if not rescued and free_rescue(n): rescued = True; ev['free'] += 1; rescue(); continue
        if P['ads'] and n not in ad_used: ad_used.add(n); ev['ad'] += 1; rescue(); continue
        price = CONTINUE[min(2, continues)]
        progress = 1 - s.items() / max(1, l['items'])
        wants = P['spend'] and continues < (3 if P['usd'] > 100 else 1) and progress >= 0.5   # worth saving the run
        if wants and W['coins'] < price:
            ev['short'] += 1
            if W['usd'] + 0.99 <= P['usd']:
                if not W['starter']: W['starter'] = True; W['usd'] += 0.99; ev['usd'] += 0.99; W['coins'] += 1000; [W['b'].__setitem__(b, W['b'].get(b, 0) + 3) for b in PRICE]
                elif W['usd'] + 1.99 <= P['usd']: W['usd'] += 1.99; ev['usd'] += 1.99; W['coins'] += 1500; W['b']['lullaby'] = W['b'].get('lullaby', 0) + 2
        if wants and W['coins'] >= price:
            W['coins'] -= price; W['spent'] += price; continues += 1; ev['paid'] += 1; rescue(); continue
        break
    return dict(won=s.state == 'won', moves=s.mv, peak=max(peak, s.noise if s.state == 'woke' else 0), noise=l['noise'], left=s.items(), **ev)   # stars use the level's own limit

def simulate(args):
    name, last, seed = args
    P = PERSONAS[name]; rng = random.Random(seed)
    L = json.load(open(PATH))
    if os.environ.get('NOISE_OVERRIDE'):   # try another noise curve without touching levels.json
        ov = json.load(open(os.environ['NOISE_OVERRIDE']))
        for l in L: l['noise'] = ov.get(str(l['n']), l['noise'])
    for l in L: l['items'] = sum(sum(1 for k in r if k != -1) for s in l['s'] for r in [s['f']] + s['b'])
    W = dict(coins=0, b={'undo': 3, 'shuffle': 2, 'lullaby': 1}, spent=0, usd=0.0, starter=False, hoard=0, hoard_spent=0, hoard_at=None)
    day = 1; today = 0; streak = 0; stars = 0; daily = 0; rows = []; hall_at = None; ad_used = set()
    def new_day():
        nonlocal day, today, daily
        day += 1; today = 0
        c, b = DAILY[daily % 7]; daily += 1; W['coins'] += c
        for k, v in b.items(): W['b'][k] = W['b'].get(k, 0) + v
        if lvl >= 14: W['coins'] += LIVE_MANY if P['per_day'] >= 30 else LIVE_FEW
    lvl = 1
    c, b = DAILY[0]; daily = 1; W['coins'] += c
    for l in L[:last]:
        lvl = l['n']; tries = 0; mv = 0; ev = dict(free=0, ad=0, paid=0, lull=0, shuf=0, short=0, usd=0.0); c0 = W['coins']
        while True:
            if today >= P['per_day']: new_day()
            today += 1; tries += 1
            best = None
            for _ in range(SKILL[P['skill']].get('tries', 1)):
                w2 = json.loads(json.dumps(W)); r = attempt(l, P, w2, rng, set(ad_used), pity(tries))
                if best is None or (r['won'], -r['peak']) > (best[0]['won'], -best[0]['peak']): best = (r, w2)
            r, w2 = best; W.update(w2)
            if r['ad']: ad_used.add(lvl)
            mv += r['moves']
            for k in ev: ev[k] += r[k]
            if r['won'] or tries >= 60: break
            streak //= 2
        f = r['peak'] / max(1, r['noise']); s3 = 3 if f <= 0.5 else 2 if f <= 0.75 else 1
        coins = win_coins(lvl, s3)
        if P['ads'] and (lvl % 20 == 0 or W['coins'] < 400): coins *= 2
        streak += 1; sc, sb = streak_reward(streak)
        W['coins'] += coins + sc
        for k, v in sb.items(): W['b'][k] = W['b'].get(k, 0) + v
        # Dragon's hoard (Hall.hoardCost): the coin sink from level 20. A player buys a rank only with a
        # reserve left for one paid continue; every 6th rank gives one of each booster.
        while lvl >= HOARD_FROM and W['hoard'] < HOARD_MAX and W['coins'] >= hoard_cost(W['hoard'] + 1) + CONTINUE[0] + 300:
            W['hoard'] += 1; W['coins'] -= hoard_cost(W['hoard']); W['hoard_spent'] += hoard_cost(W['hoard'])
            if W['hoard'] % 6 == 0:
                for k in PRICE: W['b'][k] = W['b'].get(k, 0) + 1
            if W['hoard'] == HOARD_MAX: W['hoard_at'] = (lvl, day)
        stars += s3
        if hall_at is None and stars >= HALL_STARS: hall_at = (lvl, day)
        rows.append(dict(n=lvl, tries=tries, first=tries == 1 and not (ev['free'] or ev['ad'] or ev['paid']), clean=tries == 1, moves=mv, stars=s3, day=day, tense=f > 0.75 or tries > 1 or ev['free'] + ev['ad'] + ev['paid'] + ev['lull'] > 0,
                         coins=W['coins'], earned=W['coins'] - c0, **ev, wall=tries >= 60))
    return name, dict(rows=rows, hall_at=hall_at, usd=round(W['usd'], 2), days=day, spent=W['spent'], boosters=W['b'], hoard=W['hoard'], hoard_spent=W['hoard_spent'], hoard_at=W['hoard_at'])

BANDS = [(1, 20), (21, 40), (41, 60), (61, 80), (81, 120), (121, 160), (161, 300), (301, 450), (451, 600)]
def report(res, last):
    out = []
    for name, d in res.items():
        P = PERSONAS[name]; rows = d['rows']
        out.append(f"\n### {name}  (skill {P['skill']}, {P['per_day']} attempts/day, ads {'yes' if P['ads'] else 'no'}, spends coins {'yes' if P['spend'] else 'no'}, budget ${P['usd']})")
        out.append(f"reached level {rows[-1]['n']} on day {d['days']}; hall finished at level/day {d['hall_at']}; real money ${d['usd']}; coins spent {d['spent']}; left {rows[-1]['coins']}; hoard rank {d['hoard']}/24 ({d['hoard_spent']} coins), full at level/day {d['hoard_at']}")
        out.append("| levels | clean 1st try % | avg tries | worst tries | min/level | free resc | ad resc | paid cont | lullabies | coins short | coins at end | day | 3★ % | tense % |")
        out.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
        for a, b in BANDS:
            r = [x for x in rows if a <= x['n'] <= b]
            if not r: continue
            out.append(f"| {a}–{b} | {100 * sum(x['first'] for x in r) // len(r)} | {st.mean(x['tries'] for x in r):.1f} | {max(x['tries'] for x in r)} | {st.mean(x['moves'] for x in r) * SEC_PER_MOVE / 60:.1f} | {sum(x['free'] for x in r)} | {sum(x['ad'] for x in r)} | {sum(x['paid'] for x in r)} | {sum(x['lull'] for x in r)} | {sum(x['short'] for x in r)} | {r[-1]['coins']} | {r[-1]['day']} | {100 * sum(x['stars'] == 3 for x in r) // len(r)} | {100 * sum(x['tense'] for x in r) // len(r)} |")
        hard = sorted(rows, key=lambda x: -x['tries'])[:8]
        out.append("hardest: " + ", ".join(f"L{x['n']}×{x['tries']}" for x in hard if x['tries'] >= 4))
    return "\n".join(out)

if __name__ == '__main__':
    last = int(sys.argv[1]) if len(sys.argv) > 1 else 600
    out = sys.argv[2] if len(sys.argv) > 2 else None
    names = [x for x in (sys.argv[3].split(',') if len(sys.argv) > 3 else PERSONAS)]
    with Pool(min(len(names), os.cpu_count() or 2)) as p: res = dict(p.map(simulate, [(n, last, 7) for n in names]))
    txt = report(res, last); print(txt)
    if out:
        json.dump(res, open(out, 'w'), separators=(",", ":")); open(out.replace('.json', '.md'), 'w').write(txt)
