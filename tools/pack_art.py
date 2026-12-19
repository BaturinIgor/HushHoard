#!/usr/bin/env python3
"""Copy Igor's cut Gemini sprites into HushHoard/Resources/Art at game sizes.
Usage: python3 tools/pack_art.py HOARD_SPRITES CONVEYOR_SPRITES
Art is never drawn here: only resized (and backgrounds saved as JPEG)."""
import sys, os, glob
from PIL import Image
H, C = sys.argv[1], sys.argv[2]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HushHoard", "Resources", "Art")
os.makedirs(OUT, exist_ok=True)

def put(src, name, maxside=None, jpg=False):
    im = Image.open(src)
    if maxside and max(im.size) > maxside:
        im.thumbnail((maxside, maxside), Image.LANCZOS)
    if jpg:
        im.convert("RGB").save(os.path.join(OUT, name + ".jpg"), quality=86)
    else:
        im = im.convert("RGBA"); bb = im.getbbox()
        if bb: im = im.crop(bb)
        # 256-colour palette: pixel art loses nothing visible, files shrink ~4x (25 MB -> 8 MB)
        im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).save(
            os.path.join(OUT, name + ".png"), optimize=True)

sets = {"eg": "items_egypt", "pi": "items_pirate", "ic": "items_ice", "sk": "items_sky", "sh": "items_ship", "ha": "items_haunted"}
for k, d in sets.items():
    for f in sorted(glob.glob(f"{H}/{d}/item_*.png")):
        put(f, f"{k}_{os.path.basename(f)[5:7]}", 176)
for k, d in {"tr": "items_treasure", "lg": "items_legendary"}.items():
    for f in sorted(glob.glob(f"{C}/{d}/*.png")):
        put(f, f"{k}_{os.path.basename(f)[:-4]}", 176)
for f in glob.glob(f"{H}/shelf_*.png"): put(f, os.path.basename(f)[:-4], 420)
for p in ["blocker_", "piece_", "booster_"]:
    for f in glob.glob(f"{H}/{p}*.png"): put(f, os.path.basename(f)[:-4], 240)
for f in glob.glob(f"{H}/keeper_*.png"): put(f, os.path.basename(f)[:-4], 960)
for f in glob.glob(f"{H}/meter_*.png") + glob.glob(f"{H}/glow_*.png"): put(f, os.path.basename(f)[:-4], 520)
for f in glob.glob(f"{H}/bg/*.png"): put(f, os.path.basename(f)[:-4], None, jpg=True)
for f in glob.glob(f"{H}/hall/*.png"): put(f, "hall_" + os.path.basename(f)[:-4], 420)
for n in ["victory_ribbon", "victory_rays", "vfx_poof_1", "vfx_poof_2", "vfx_poof_3"] + [f"ui_stars_{i}" for i in range(6)] + [f"defeat_{i}" for i in range(3)]:
    put(f"{H}/ui/{n}.png", n, 640)
for f in glob.glob(f"{H}/fx/spk_*.png"): put(f, os.path.basename(f)[:-4], 128)   # sparkle sheet: match pops, shine sweeps, reward trails
for i in range(1, 5): put(f"{C}/stations/st_hoard_{i}.png", f"hoard_{i}", 512)
for n in ["btn_green", "btn_gold", "btn_red", "btn_close", "btn_wood", "panel_parchment", "plate"]: put(f"{C}/ui_kit/{n}.png", n, 480)
for n in ["gold", "gem", "star", "heart"]: put(f"{C}/ui_icons/{n}.png", "ico_" + n, 128)
for n in ["undo", "shuffle", "settings", "shop", "album", "pause", "play"]: put(f"{C}/ui_actions/{n}.png", "act_" + n, 192)
put(f"{C}/ui_badges/badge_number.png", "badge", 96)
print(len(os.listdir(OUT)), "files")
# Part 9 animation frames (dopamine FX)
for f in glob.glob(f"{H}/fx/*.png"): put(f, "fx_" + os.path.basename(f)[:-4].replace("fx_", ""), 520)
for n in ["keeper_breath", "keeper_yawn", "keeper_cheer_1", "keeper_cheer_2"]: put(f"{H}/{n}.png", n, 960)
print(len(os.listdir(OUT)), "files after fx")
# Shop, daily reward, chapters, extra actions
for f in glob.glob(f"{H}/shop/*.png"): put(f, os.path.basename(f)[:-4], 360)
for i in range(8): put(f"{H}/ui/vault_doors_{i}.png", f"door_{i}", 300)
for n in ["chest_wood", "chest_wood_open", "chest_silver", "chest_silver_open", "chest_gold", "chest_gold_open"]:
    put(f"{C}/ui_chests/{n}.png", n, 300)
for n in ["map", "gift", "video"]: put(f"{C}/ui_actions/{n}.png", "act_" + n, 192)
for n in ["panel_frame", "panel_stone", "tab_active", "tab_inactive", "btn_round"]: put(f"{C}/ui_kit/{n}.png", n, 480)
for n in ["clock", "trophy", "chest_key"]: put(f"{C}/ui_icons/{n}.png", "ico_" + n, 128)
print(len(os.listdir(OUT)), "files after shop")
for i in range(3): put(f"{H}/ui/chapter_seals_{i}.png", f"seal_{i}", 200)
for n in ["common", "rare", "epic", "legendary"]: put(f"{C}/ui_card_frames/frame_{n}.png", "card_" + n, 220)
put(f"{H}/logo.png", "logo", 900)
for i in (0, 1, 2, 4): put(f"{H}/ui/map_nodes_{i}.png", f"node_{i}", 128)
for n, m in [('por_owl', 480), ('por_goblin', 480), ('por_mama', 480), ('dialog_panel', 800)]: put(f"{H}/ui/{n}.png", n, m)
# Expedition (prompts 96–103)
for f in glob.glob(f"{H}/maps/map_*.png"): put(f, os.path.basename(f)[:-4], 1400, jpg=True)
put(f"{H}/ui/node_big.png", "node_big", 200)
for n in ["map_locked", "map_current", "map_done"]: put(f"{H}/ui/{n}.png", n, 160)
for n, m in [("exp_token", 240), ("pearl_icon", 128), ("pearl_item", 176)]: put(f"{H}/ui/{n}.png", n, m)
for f in glob.glob(f"{H}/scenes/scene_*.png"): put(f, os.path.basename(f)[:-4], 900, jpg=True)
put(f"{H}/ui/por_fox.png", "por_fox", 480)
# Round 3 + expedition extras (77-82, 111, 113-115), cut into sprites/ui2
for f in glob.glob(f"{H}/ui2/*.png"):
    n = os.path.basename(f)[:-4]
    put(f, n, {"skin_explorer": 960, "goldpath_banner": 800, "lock_overlay": 300, "cloth_cover": 240, "booster_lullaby": 240, "banner_boss": 700, "banner_level": 700, "drape_shelf": 700, "plaque_boss": 600}.get(n, 960 if n.startswith("keeper_wake") else 96 if n.startswith("coin_spin") else 200))
# Event banners (prompts 89-94), 3:1
for f in glob.glob(f"{H}/banners/banner_*.png"): put(f, os.path.basename(f)[:-4], 1200, jpg=True)
