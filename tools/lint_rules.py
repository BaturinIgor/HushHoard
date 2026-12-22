#!/usr/bin/env python3
"""Repo rules that were broken more than once, checked on every CI run.

Usage: python3 tools/lint_rules.py   (exit 1 when a rule is broken)
"""
import glob
import json
import re
import sys

SWIFT = [p for p in glob.glob("HushHoard/**/*.swift", recursive=True) if "/Tests/" not in p]

# (pattern, files where it is allowed, what the rule is)
RULES = [
    (r"UI(Impact|Notification|Selection)FeedbackGenerator", {"HushHoard/UI/Theme.swift"},
     "haptics go through Haptic in UI/Theme.swift"),
    (r"repeatForever", {"HushHoard/UI/Theme.swift", "HushHoard/UI/Juice.swift"},
     "endless animations only through Loop (Theme) or the idle layer (Juice), so they stop when idle"),
    (r"\.alert\(|\.confirmationDialog\(|NavigationStack|NavigationView|\bList\s*[({]|\bMenu\s*[({]|ScrollView",
     set(), "no system alerts, menus, lists, navigation or scroll screens"),
    (r"Image\(systemName", set(), "no SF Symbols, art comes from Resources/Art"),
    (r"\.transition\([^)]*(\.move\(|\.slide|\.push\()", set(),
     "no sliding transitions: fade for screens and popups (a small pop with scale + fade is fine)"),
    (r"TimelineView", set(), "no TimelineView (it kept the CPU busy and stuck screenshots)"),
]

BANNED_WORDS = {"de": ["Dreier", "Schwanz"]}

problems = []
for path in SWIFT:
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        code = line.split("//")[0]
        for pat, allowed, why in RULES:
            if path not in allowed and re.search(pat, code):
                problems.append(f"{path}:{n}: {why}")

# No local Swift compiler: an unclosed brace costs a whole CI queue (Dec 22, Round11Tests).
for path in sorted(glob.glob("HushHoard/**/*.swift", recursive=True)):
    text = open(path, encoding="utf-8").read()
    if text.count("{") != text.count("}") or text.count("(") != text.count(")"):
        problems.append(f"{path}: braces or parentheses do not balance")

for path in sorted(glob.glob("HushHoard/Resources/Loc/*.json")):
    lang = path.split("/")[-1][:-5]
    for key, text in json.load(open(path, encoding="utf-8")).items():
        if "…" in text or "..." in text:
            problems.append(f"{path}: {key}: no ellipsis in texts")
        for word in BANNED_WORDS.get(lang, []):
            if word in text:
                problems.append(f"{path}: {key}: word '{word}' is not used")

for n, line in enumerate(open("HushHoard/Core/Loc.swift", encoding="utf-8"), 1):
    if re.search(r'"[^"]*(…|\.\.\.)[^"]*"', line):
        problems.append(f"HushHoard/Core/Loc.swift:{n}: no ellipsis in texts")

for p in problems:
    print(p)
print(f"rule lint: {len(SWIFT)} Swift files, {len(problems)} problems")
sys.exit(1 if problems else 0)
