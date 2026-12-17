#!/usr/bin/env python3
"""Captioned App Store screenshots: raw 1320x2868 PNGs (CI screens mode `store`) on the Gemini store backdrop.
Usage: python3 tools/compose_store.py RAW_DIR BACKDROP.png OUT_DIR
Writes OUT_DIR/<en-US|ru>/APP_IPHONE_67/0N_name.png in store order (asc.py shots_push layout)."""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "HushHoard", "Resources", "Fonts", "YesevaOne-Regular.ttf")
W, H = 1320, 2868
ORDER = [  # (raw screen, EN caption, RU caption): the hook first
    ("boss", "Shh! Don't wake\nthe dragon", "Тсс! Не разбуди\nдракона"),
    ("lose", "Too loud?\nHe wakes up!", "Шумно?\nОн проснётся!"),
    ("level", "Sort treasure\nby threes", "Собирай клад\nпо три"),
    ("mech", "Ice, chains\nand padlocks", "Лёд, цепи\nи замки"),
    ("expedition", "Quest for the\ngolden egg", "Поход за\nзолотым яйцом"),
    ("hall", "Restore the\ntreasure hall", "Восстанови\nзал сокровищ"),
]
import json
CAPTIONS = json.load(open(os.path.join(ROOT, "l10n", "store_captions.json")))   # lang -> 6 captions in ORDER
LANGS = {"en": "en-US", "ru": "ru", "de": "de-DE", "fr": "fr-FR", "es": ["es-ES", "es-MX"], "pt-BR": "pt-BR", "it": "it",
         "nl": "nl-NL", "pl": "pl", "tr": "tr", "sv": "sv", "uk": "uk", "ja": "ja", "ko": "ko", "zh-Hans": "zh-Hans",
         "zh-Hant": "zh-Hant", "th": "th", "id": "id", "vi": "vi", "da": "da", "nb": "no", "fi": "fi"}
# Yeseva One has no CJK/Thai: Noto Sans CJK / Thai Black from FONTS_DIR (download: notofonts on GitHub).
FONTS_DIR = os.environ.get("FONTS_DIR", "/tmp/fonts")
SCRIPT_FONT = {"ja": "ja.otf", "ko": "ko.otf", "zh-Hans": "sc.otf", "zh-Hant": "tc.otf", "th": "th.ttf"}

def compose(raw, back, text, lang="en"):
    c = back.copy()
    d = ImageDraw.Draw(c)
    path = os.path.join(FONTS_DIR, SCRIPT_FONT[lang]) if lang in SCRIPT_FONT else FONT
    size = 128
    while size > 70:   # every line fits with 70 px side margins
        f = ImageFont.truetype(path, size)
        if max(d.textlength(l, font=f) for l in text.split("\n")) <= W - 140: break
        size -= 4
    y = 150 + (128 - size) // 2
    for line in text.split("\n"):
        w = d.textlength(line, font=f)
        for dx in range(-7, 8, 7):
            for dy in range(-7, 8, 7):
                d.text(((W - w) / 2 + dx, y + dy), line, font=f, fill=(43, 24, 16))
        d.text(((W - w) / 2, y), line, font=f, fill=(255, 228, 150))
        y += int(size * 1.22)
    s = raw.convert("RGB")
    k = 0.8; sw, sh = int(W * k), int(H * k)
    s = s.resize((sw, sh), Image.LANCZOS)
    m = Image.new("L", (sw, sh), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, sw, sh), 70, fill=255)
    x0, y0 = (W - sw) // 2, H - sh - 90
    sh_ = Image.new("L", (sw + 120, sh + 120), 0); ImageDraw.Draw(sh_).rounded_rectangle((60, 60, sw + 60, sh + 60), 70, fill=170)
    c.paste((0, 0, 0), (x0 - 60, y0 - 40), sh_.filter(ImageFilter.GaussianBlur(28)))
    frame = Image.new("L", (sw + 24, sh + 24), 0); ImageDraw.Draw(frame).rounded_rectangle((0, 0, sw + 23, sh + 23), 80, fill=255)
    c.paste((236, 190, 96), (x0 - 12, y0 - 12), frame)
    c.paste(s, (x0, y0), m)
    return c

def main(raw_dir, backdrop, out):
    b = Image.open(backdrop).convert("RGB")
    r = max(W / b.width, H / b.height)
    b = b.resize((int(b.width * r + 1), int(b.height * r + 1)), Image.NEAREST)   # pixel art stays crisp
    b = b.crop(((b.width - W) // 2, (b.height - H) // 2, (b.width - W) // 2 + W, (b.height - H) // 2 + H))
    n = 0
    for lang, locs in LANGS.items():
        for loc in (locs if isinstance(locs, list) else [locs]):
            d = os.path.join(out, loc, "APP_IPHONE_67"); os.makedirs(d, exist_ok=True)
            for i, (name, _, _) in enumerate(ORDER):
                p = os.path.join(raw_dir, f"{name}__{lang}__store.png")
                if not os.path.exists(p): print("missing", p); continue
                compose(Image.open(p), b, CAPTIONS[lang][i], lang).save(os.path.join(d, f"{i + 1:02d}_{name}.png"))
                n += 1
    print("wrote", n)

if __name__ == "__main__":
    main(*sys.argv[1:4])
