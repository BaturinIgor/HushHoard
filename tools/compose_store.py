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
LANGS = {"en": "en-US", "ru": "ru"}

def compose(raw, back, text):
    c = back.copy()
    d = ImageDraw.Draw(c)
    f = ImageFont.truetype(FONT, 128)
    y = 150
    for line in text.split("\n"):
        w = d.textlength(line, font=f)
        for dx in range(-7, 8, 7):
            for dy in range(-7, 8, 7):
                d.text(((W - w) / 2 + dx, y + dy), line, font=f, fill=(43, 24, 16))
        d.text(((W - w) / 2, y), line, font=f, fill=(255, 228, 150))
        y += 156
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
    for lang, loc in LANGS.items():
        d = os.path.join(out, loc, "APP_IPHONE_67"); os.makedirs(d, exist_ok=True)
        for i, (name, en, ru) in enumerate(ORDER):
            p = os.path.join(raw_dir, f"{name}__{lang}__store.png")
            if not os.path.exists(p): print("missing", p); continue
            compose(Image.open(p), b, en if lang == "en" else ru).save(os.path.join(d, f"{i + 1:02d}_{name}.png"))
            n += 1
    print("wrote", n)

if __name__ == "__main__":
    main(*sys.argv[1:4])
