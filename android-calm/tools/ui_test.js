// Plays the real page by touch on several phone sizes: by hints, by dragging, undo, settings, restart. Screenshots to $1.
const { chromium } = require("playwright"), path = require("path"), fs = require("fs");
const out = process.argv[2] || "/tmp/shots"; fs.mkdirSync(out, { recursive: true });
const url = "file://" + path.resolve(__dirname, "../web/index.html");
const SIZES = [["small", 320, 520], ["old", 360, 568], ["mid", 360, 690], ["tall", 412, 843], ["tablet", 800, 1180]];
(async () => {
  const br = await chromium.launch();
  await Promise.all(SIZES.map(async ([name, w, h]) => {
    const cx = await br.newContext({ viewport: { width: w, height: h }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
    const p = await cx.newPage(), errs = [];
    p.on("pageerror", e => errs.push(e.message)); p.on("requestfailed", r => errs.push("missing " + r.url()));
    const shot = n => p.screenshot({ path: `${out}/${name}_${n}.png` });
    const wait = ms => p.waitForTimeout(ms);
    const center = (i, q) => p.evaluate(([i, q]) => { const s = Game.spot(i, q), z = Game.geo().size; return [s.x + z / 2, s.y + z / 2]; }, [i, q]);
    const left = () => p.evaluate(() => Core.left(Game.board()));
    const ok = (c, m) => { if (!c) throw Error(name + ": " + m); };
    const fits = async m => { const bad = await p.evaluate(() => [...document.querySelectorAll("#lvl,#bSet,#bUndo,#bHint,.shelf,.item,#guide.on,#pop.on #card,#pop.on button")].filter(e => {
        const r = e.getBoundingClientRect(); return r.left < 15 || r.right > innerWidth - 15 || r.top < 0 || r.bottom > innerHeight || (e.scrollWidth > e.clientWidth + 1 && e.tagName === "BUTTON"); }).map(e => e.id || e.className)); ok(!bad.length, m + " out of bounds: " + bad); };
    await p.goto(url); await wait(700); await shot("1_start"); await fits("start");
    // level 1 by touching where the hand points
    const step = async () => { const m = await p.evaluate(() => Core.hint(Game.board()));
      await p.touchscreen.tap(...await center(m.from, m.p)); await wait(60);
      const q = await p.evaluate(i => Core.nearest(Game.board().shelves[i], 1), m.to); await p.touchscreen.tap(...await center(m.to, q)); await wait(60); };
    await p.touchscreen.tap(...await center(...await p.evaluate(() => { const m = Core.hint(Game.board()); return [m.from, m.p]; }))); await wait(400); await shot("2_guide2"); await fits("guide");
    await p.touchscreen.tap(...await center(...await p.evaluate(() => { const m = Core.hint(Game.board()); return [m.from, m.p]; })));
    while (await left()) await step();
    await wait(3300); await shot("3_win"); await fits("win");
    ok(await p.evaluate(() => Game.save().lvl === 2 && Game.save().total === 6), "level 1 result");
    // jump to a full 4-shelf level
    await p.evaluate(() => { const s = Game.save(); s.lvl = 35; s.total = 540; s.board = null; localStorage.setItem("calm_save_v1", JSON.stringify(s)); });
    await p.reload(); await wait(700); await shot("4_level35"); await fits("level 35");
    console.log(name, "treasure size", Math.round(await p.evaluate(() => Game.geo().size)), "dp");
    // undo restores the board exactly, also after a triple
    const b0 = await p.evaluate(() => JSON.stringify(Game.board().shelves)); let n = 0, l0 = await left();
    while (await left() === l0) { await step(); n++; }
    await wait(400); await shot("5_match");
    for (let i = 0; i < n; i++) { await p.tap("#bUndo"); await wait(40); }
    ok(b0 === await p.evaluate(() => JSON.stringify(Game.board().shelves)), "undo"); ok(await p.evaluate(() => Game.save().total) === 540, "undo total");
    await wait(1300); ok(await p.evaluate(() => document.querySelectorAll(".item").length) === l0, "ghost or lost treasures after undo");
    // drag with a mouse-like pointer
    const m = await p.evaluate(() => Core.hint(Game.board())), a = await center(m.from, m.p), q = await p.evaluate(i => Core.nearest(Game.board().shelves[i], 1), m.to), z = await center(m.to, q);
    await p.mouse.move(...a); await p.mouse.down(); await p.mouse.move((a[0] + z[0]) / 2, (a[1] + z[1]) / 2, { steps: 5 }); await wait(250); await shot("6_drag"); await p.mouse.move(...z, { steps: 5 }); await p.mouse.up(); await wait(400);
    ok(b0 !== await p.evaluate(() => JSON.stringify(Game.board().shelves)), "drag did not move");
    // state survives being closed
    const b1 = await p.evaluate(() => JSON.stringify(Game.board().shelves)); await p.reload(); await wait(500);
    ok(b1 === await p.evaluate(() => JSON.stringify(Game.board().shelves)), "board lost after restart");
    await p.tap("#bHint"); await wait(500); await shot("7_hint");
    await p.tap("#bSet"); await wait(500); await shot("8_settings"); await fits("settings");
    await p.tap("[data-a=about]"); await wait(300); await shot("9_about"); await fits("about");
    ok(await p.evaluate(() => onBack()) === true && await p.evaluate(() => onBack()) === false, "back button"); await wait(500);
    // random poking never breaks anything, then five levels by hints
    for (let i = 0; i < 120; i++) await p.touchscreen.tap(20 + Math.random() * (w - 40), h * 0.2 + Math.random() * h * 0.6);
    await wait(500); if (await p.evaluate(() => onBack())) await wait(500);
    for (let k = 0; k < 5; k++) {
      while (await left()) await step();
      await p.waitForSelector("#pop.on [data-a=next]"); await wait(450); if (k === 0) await shot("10_win"); await p.tap("[data-a=next]"); await wait(450);
      ok(await p.evaluate(() => document.querySelectorAll(".item").length) === await left(), "drawn treasures differ from the board");
    }
    ok(await p.evaluate(() => Game.save().lvl) === 40, "levels do not advance");
    await shot("11_level40"); await fits("level 40");
    ok(!errs.length, errs.join("; ")); console.log(name, "OK");
  }));
  await br.close();
})().catch(e => { console.error("FAILED", e.message); process.exit(1); });
