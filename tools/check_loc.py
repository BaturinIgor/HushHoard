#!/usr/bin/env python3
"""Localization lint (runs in CI before the build): every language has every key, and format
placeholders match English in type; a different order is allowed only in positional form (%1$d).
A wrong order with plain %d/%@ crashes String(format:) (lesson from Huemend)."""
import re, json, glob, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(root, "HushHoard/Core/Loc.swift")).read()
en = {m.group(1): (m.group(2), m.group(3)) for m in re.finditer(r'"([a-z0-9_]+)":\s*\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)', src)}
ph = lambda t: re.findall(r'%(?:\d+\$)?[@dfs]', t.replace('%%', ''))
kind = lambda p: p[-1]
def check(code, key, text, ref):
    a, b = ph(text), ph(ref)
    if a == b: return None
    if all('$' in x for x in a) and len(a) == len(b):
        order = sorted(a, key=lambda x: int(x[1:x.index('$')]))
        if [kind(x) for x in order] == [kind(x) for x in b]: return None
    return f"{code}: {key}: {a} vs en {b}"
bad = []
for k, (ru, e) in en.items():
    r = check('ru', k, ru, e)
    if r: bad.append(r)
for f in sorted(glob.glob(os.path.join(root, "HushHoard/Resources/Loc/*.json"))):
    code = os.path.basename(f)[:-5]; d = json.load(open(f))
    bad += [f"{code}: missing {k}" for k in en if k not in d]
    for k, v in d.items():
        if k in en:
            r = check(code, k, v, en[k][1])
            if r: bad.append(r)
print(f"loc lint: {len(en)} keys, {len(bad)} problems")
for b in bad: print("  " + b)
sys.exit(1 if bad else 0)
