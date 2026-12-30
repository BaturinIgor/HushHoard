"""Plays level 1 with real touches: the board comes from the save, the geometry is the same formula as app.js layout()."""
import html, json, re, subprocess, time
P = "com.dawnwell.hushhoard.calm"
sh = lambda c: subprocess.run(["adb", "shell", c], capture_output=True, text=True, timeout=60).stdout
def board():
    x = sh(f"su 0 cat /data/data/{P}/shared_prefs/calm.xml")
    return json.loads(html.unescape(re.search(r'name="save">(.*?)</string>', x, re.S).group(1)))
ui = ""
for _ in range(5):
    sh("uiautomator dump /sdcard/u.xml"); ui = sh("cat /sdcard/u.xml")
    m = re.search(r'class="android.webkit.WebView"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', ui)
    if m: break
    time.sleep(2)
if m: x0, y0, x1, y1 = map(int, m.groups())
else:
    # the page is always animated, so uiautomator may never see it idle: take the insets instead
    w, h = map(int, re.findall(r"(\d+)x(\d+)", sh("wm size"))[-1]); d = sh("dumpsys window")
    f = re.findall(r"mStable=\[(\d+),(\d+)\]\[(\d+),(\d+)\]", d) or re.findall(r"mStableInsets=\[(\d+),(\d+)\]\[(\d+),(\d+)\]", d)
    if "mStable=" in d and f: x0, y0, x1, y1 = map(int, f[0])
    else:
        bars = [int(v) for v in re.findall(r"type=(?:statusBars|ITYPE_STATUS_BAR)[^\n]*?frame=\[\d+,\d+\]\[\d+,(\d+)\]", d)]
        nav = [int(v) for v in re.findall(r"type=(?:navigationBars|ITYPE_NAVIGATION_BAR)[^\n]*?frame=\[\d+,(\d+)\]", d)]
        x0, y0, x1, y1 = 0, max(bars or [0]), w, min([n for n in nav if n > h / 2] or [h])
dp = int(re.findall(r"density: (\d+)", sh("wm density"))[-1]) / 160
W, H = (x1 - x0) / dp, (y1 - y0) / dp
print("page", x0, y0, x1, y1, "dp", W, H)
rows, gap, kr, ratio = 2, 4, 386 / 960, 216 / 420
col = min(W - 32, 560); avail = H - 66 - 78 - 20 - 88; sw = (col - gap) / 2; s = sw * ratio; gw = sw * 2 + gap
kw = min(gw, (avail - rows * (s + gap)) / (kr * .84)); kh = kw * kr
v = min(14, gap + max(0, avail - kh * .84 - rows * (s + gap)) / (rows + 2)); free = max(0, avail - kh * .84 - rows * (s + v))
gy = 66 + free * .5 + kh * .84; gx = (W - gw) / 2
def tap(i, p):
    x = gx + (i % 2) * (sw + gap) + sw * (.07 + .86 * (p + .5) / 3); y = gy + i // 2 * (s + v) + s * .6
    sh(f"input tap {round(x0 + x * dp)} {round(y0 + y * dp)}"); time.sleep(.7)
for _ in range(12):
    st = board()
    if st["lvl"] == 2: print("level 1 done"); break
    S = st["board"]["shelves"]; best = None
    for k in {x["k"] for q in S for x in q if x}:
        for t, q in enumerate(S):
            c = sum(1 for x in q if x and x["k"] == k); o = sum(1 for x in q if x) - c
            if o == 0 and (best is None or c > best[0]): best = (c, k, t)
    _, k, t = best
    i, p = next((i, p) for i, q in enumerate(S) if i != t for p, x in enumerate(q) if x and x["k"] == k)
    tap(i, p); tap(t, S[t].index(None))
else: raise SystemExit("level 1 not finished")
