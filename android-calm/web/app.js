(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var N = window.Native || null;                 // the Android side: saves, sound
  var KEY = "calm_save_v1";

  // ---------- save
  function load() {
    var raw = null;
    try { raw = N ? N.load() : localStorage.getItem(KEY); } catch (e) {}
    try { var s = JSON.parse(raw); if (s && s.lvl >= 1) return s; } catch (e) {}
    return { lvl: 1, total: 0, music: true, sound: true, board: null };
  }
  var save = load();
  function persist() {
    var s = JSON.stringify(save);
    try { if (N) N.save(s); else localStorage.setItem(KEY, s); } catch (e) {}
  }
  function sfx(name) { if (N && save.sound) N.sfx(name); }
  function music() { if (N) N.music(!!save.music); }

  // ---------- state
  var B, geo, els = {}, history = [], sel = null, drag = null, hinting = null, idle = 0, won = false, mood = 0;

  function validBoard(b) {
    if (!b || b.n !== save.lvl || !b.shelves || b.shelves.length !== b.rows * 2) return false;
    var cnt = {}, any = false;
    b.shelves.forEach(function (s) { s.forEach(function (x) { if (x) { any = true; cnt[x.k] = (cnt[x.k] || 0) + 1; } }); });
    return any && Object.keys(cnt).every(function (k) { return cnt[k] === 3 && Core.chapter(b.n).items.indexOf(k) >= 0; });
  }
  function start(fresh) {
    B = !fresh && validBoard(save.board) ? save.board : Core.build(save.lvl);
    save.board = B; persist();
    history = []; won = false; select(null); clearHint(); setMood("sleep");
    $("grid").innerHTML = ""; els = {};
    $("bg").style.backgroundImage = "url(a/bg/" + Core.chapter(save.lvl).bg + ".jpg)";
    $("lvl").textContent = "Уровень " + save.lvl;
    layout(); guide(); touch();
  }

  // ---------- layout: everything fits the screen, 16 px margins
  function layout() {
    var W = innerWidth, H = innerHeight, colW = Math.min(W - 32, 560), rows = B.rows, gap = 4;
    var top = 66, bar = 78, guideH = save.lvl <= 2 ? 88 : 0, ratio = 216 / 420, kr = 386 / 960;
    var avail = H - top - bar - 20 - guideH;
    var sw = (colW - gap) / 2;
    while (sw > 60 && (sw * 2 + gap) * 0.62 * kr * 0.84 + rows * (sw * ratio + gap) > avail) sw -= 1;
    var sh = sw * ratio, gw = sw * 2 + gap;
    var kw = Math.min(gw, (avail - rows * (sh + gap)) / (kr * 0.84)), kh = kw * kr;
    var vgap = Math.min(14, gap + Math.max(0, avail - kh * 0.84 - rows * (sh + gap)) / (rows + 2));
    var free = Math.max(0, avail - kh * 0.84 - rows * (sh + vgap));
    var gy = top + free * 0.5 + kh * 0.84, gx = (W - gw) / 2;
    geo = { W: W, sw: sw, sh: sh, gx: gx, gy: gy, gap: gap, vgap: vgap, size: sw * 0.285, kx: (W - kw) / 2, ky: gy - kh * 0.86, kw: kw, kh: kh };
    var x0 = (W - colW) / 2;
    css($("lvl"), { left: x0, width: colW - 72 }); css($("bSet"), { left: x0 + colW - 64 });
    css($("keeper"), { left: geo.kx, top: geo.ky, width: kw, height: kh });
    [].forEach.call(document.querySelectorAll(".z"), function (z, i) { css(z, { left: geo.kx + kw * (0.1 + 0.02 * i), top: geo.ky + kh * 0.02, height: kh * 0.2 }); });
    css($("bar"), { left: x0, width: colW, top: H - bar - 10, height: bar });
    var below = gy + rows * (sh + vgap);
    css($("guide"), { left: x0, width: colW, height: 80, top: Math.max(below + 4, (below + H - bar - 10 - 80) / 2) });
    [].forEach.call($("grid").querySelectorAll(".shelf"), function (e) { e.remove(); });
    B.shelves.forEach(function (s, i) {
      var r = rect(i), d = document.createElement("div"); d.className = "shelf"; d.id = "s" + i;
      css(d, { left: r.x, top: r.y, width: sw, height: sh });
      $("grid").insertBefore(d, $("grid").firstChild);
    });
    $("grid").insertBefore(glow, $("grid").querySelector(".item"));   // light falls behind the treasures
    render(); if (hinting) showHint();
  }
  var glow = $("glow");
  function css(e, o) { for (var k in o) e.style[k] = o[k] + "px"; }
  function rect(i) { return { x: geo.gx + (i % 2) * (geo.sw + geo.gap), y: geo.gy + Math.floor(i / 2) * (geo.sh + geo.vgap) }; }
  function spot(i, p) {
    var r = rect(i), z = geo.size;
    return { x: r.x + geo.sw * (0.07 + 0.86 * (p + 0.5) / 3) - z / 2, y: r.y + geo.sh * 0.84 - z };
  }
  function place(e, x, y, s) { e.style.transform = "translate3d(" + x + "px," + y + "px,0) scale(" + (s || 1) + ")"; }
  function shelfAt(x, y) {
    var c = Math.floor((x - geo.gx) / (geo.sw + geo.gap)), r = Math.floor((y - geo.gy + geo.vgap / 2) / (geo.sh + geo.vgap));
    if (c < 0 || c > 1 || r < 0 || r >= B.rows) return null;
    var i = r * 2 + c, p = Math.floor(((x - rect(i).x) / geo.sw - 0.07) / 0.86 * 3);
    return { i: i, p: Math.max(0, Math.min(2, p)) };
  }

  // ---------- drawing: one element per treasure, it only ever glides
  function render() {
    var seen = {};
    B.shelves.forEach(function (s, i) { s.forEach(function (x, p) {
      if (!x) return;
      seen[x.id] = 1;
      var e = els[x.id], q = spot(i, p);
      if (!e) {
        e = els[x.id] = document.createElement("div"); e.className = "item"; e.style.opacity = 0;
        var im = document.createElement("img"); im.src = "a/items/" + x.k + ".png"; im.alt = ""; e.appendChild(im);
        $("grid").appendChild(e); place(e, q.x, q.y); e.getBoundingClientRect(); e.style.opacity = 1;
      }
      e.style.width = e.style.height = geo.size + "px";
      if (!(drag && drag.id === x.id && drag.moved)) place(e, q.x, q.y);
    }); });
    Object.keys(els).forEach(function (id) { if (!seen[id]) { els[id].remove(); delete els[id]; } });
    $("bUndo").classList.toggle("off", !history.length);
  }
  function select(s) {
    if (sel && els[sel.id]) els[sel.id].classList.remove("sel");
    sel = s;
    if (s && els[s.id]) els[s.id].classList.add("sel");
    if (B && geo) B.shelves.forEach(function (x, i) { var d = $("s" + i); if (d) d.classList.toggle("ok", !!s && i !== s.i && Core.holes(x) > 0); });
  }
  function setMood(m) {
    clearTimeout(mood);
    [].forEach.call($("keeper").children, function (e) { e.classList.toggle("on", e.dataset.k === m); });
    $("stage").classList.toggle("awake", m !== "sleep" && m !== "content");
  }
  function moodFor(m, ms) { setMood(m); mood = setTimeout(function () { setMood("sleep"); }, ms); }

  // ---------- moves
  function doMove(from, p, to, q) {
    var before = JSON.stringify(B.shelves), r = Core.move(B, from, p, to, q);
    if (!r) return false;
    history.push(before); select(null); clearHint();
    if (r.taken) {
      save.total += 3;
      var last = r.taken[r.q], at = spot(to, r.q);
      if (els[last.id]) place(els[last.id], at.x, at.y);
      var fl = r.taken.map(function (x) { var e = els[x.id]; delete els[x.id]; return e; });
      setTimeout(function () { collect(fl, to); }, 300);
      sfx("drop");
    } else sfx("drop");
    render();
    if (!Core.left(B)) win(); else persist();
    if (!won) guide(!!r.taken);
    return true;
  }
  function collect(fl, shelf) {
    var r = rect(shelf), g = document.createElement("img"); g.src = "a/glow_cell.png"; g.className = "flash";
    css(g, { left: r.x - 6, top: r.y - 6, width: geo.sw + 12, height: geo.sh + 12 }); $("grid").appendChild(g);
    setTimeout(function () { g.remove(); }, 800);
    sfx("match"); if (!won) moodFor("content", 2200);
    fl.forEach(function (e, i) {
      if (!e) return;
      e.classList.add("fly");
      setTimeout(function () { place(e, geo.kx + geo.kw * 0.38 + (i - 1) * 22, geo.ky + geo.kh * 0.4, 0.55); e.style.opacity = 0; }, 90 * i);
      setTimeout(function () { e.remove(); }, 1100 + 90 * i);
    });
  }
  function undo() {
    if (won || !history.length) return;
    var a = Core.left(B); B.shelves = JSON.parse(history.pop());
    save.total -= Core.left(B) - a;
    select(null); clearHint(); render(); persist(); sfx("undo"); guide();
  }

  // ---------- hints
  function clearHint() { hinting = null; $("stage").classList.remove("hinting"); }
  function showHint() {
    var h = hinting, z = geo.size, onShelf = !!(sel && sel.i === h.from && sel.p === h.p), r, x, y;
    if (onShelf) { r = rect(h.to); css(glow, { left: r.x - 8, top: r.y - 8, width: geo.sw + 16, height: geo.sh + 16 });
      var q = spot(h.to, Core.nearest(B.shelves[h.to], 1)); x = q.x + z * 0.55; y = q.y + z * 0.5; }
    else { r = spot(h.from, h.p); css(glow, { left: r.x - z * 0.3, top: r.y - z * 0.3, width: z * 1.6, height: z * 1.6 }); x = r.x + z * 0.6; y = r.y + z * 0.55; }
    css($("hand"), { left: Math.min(x, geo.W - 80), top: y });
    $("stage").classList.add("hinting");
  }
  function giveHint() {
    if (won) return;
    var h = Core.hint(B); if (!h) return;
    if (sel && !(sel.i === h.from && sel.p === h.p)) select(null);
    hinting = h; showHint();
  }
  function guide(took) {
    var g = $("guide"), t = "";
    if (save.lvl <= 2 && !won) {
      if (save.lvl === 1 && (!sel || hinting)) giveHint();
      if (sel) t = "Теперь нажмите на полку, куда его поставить";
      else if (took) t = "Отлично! Три одинаковых достались дракону";
      else if (save.lvl === 1) t = "Нажмите на сокровище, на которое показывает рука";
      else t = "Соберите на полке три одинаковых сокровища";
    }
    if (t) g.textContent = t;
    g.classList.toggle("on", !!t);
  }
  function touch() {                              // after a quiet while one good treasure sways a little
    clearTimeout(idle);
    idle = setTimeout(function () {
      var h = !won && !hinting && !sel && !popOpen() && Core.hint(B), x = h && B.shelves[h.from][h.p], e = x && els[x.id];
      if (e) { e.classList.add("nudge"); setTimeout(function () { e.classList.remove("nudge"); }, 3100); }
      touch();
    }, 20000);
  }

  // ---------- popups
  function popOpen() { return $("pop").classList.contains("on"); }
  function show(html) { $("card").innerHTML = html; $("pop").classList.add("on"); }
  function hide() { $("pop").classList.remove("on"); }
  function plural(n) {
    var a = n % 10, b = n % 100;
    return a === 1 && b !== 11 ? "сокровище" : a >= 2 && a <= 4 && (b < 12 || b > 14) ? "сокровища" : "сокровищ";
  }
  function win() {
    won = true; save.lvl++; save.board = null; persist(); guide(); clearTimeout(idle);
    setTimeout(function () { setMood("cheer_1"); sfx("fanfare"); }, 900);
    setTimeout(function () { if (won) setMood("cheer_2"); }, 1700);
    var stage = Math.min(8, 1 + Math.floor((save.lvl - 2) / 4));
    setTimeout(function () {
      show('<h2>Клад собран!</h2><div class="hoard"><img class="rays" src="a/victory_rays.png" alt=""><img src="a/hoard_' + stage + '.png" alt=""></div>' +
        '<p>У дракона уже ' + save.total + ' ' + plural(save.total) + '</p><button class="gold" data-a="next"><span>Дальше</span></button>');
    }, 2700);
  }
  function settings() {
    show('<h2>Настройки</h2>' +
      '<button class="wood" data-a="music"><span>Музыка: ' + (save.music ? "включена" : "выключена") + '</span></button>' +
      '<button class="wood" data-a="sound"><span>Звуки: ' + (save.sound ? "включены" : "выключены") + '</span></button>' +
      '<button class="wood" data-a="again"><span>Уровень заново</span></button>' +
      '<button class="wood" data-a="about"><span>Об игре</span></button>' +
      '<button class="gold" data-a="close"><span>Играть</span></button>');
  }
  function about() {
    show('<h2>Об игре</h2><p class="small">Музыка: «Indie Meditations», Yanni Ziangos (YannZ), CC BY 4.0</p>' +
      '<p class="small">Звуки: «Won!», spuispuin, CC BY 4.0; «Level Up!», bart, CC BY 3.0; Kenney, CC0. Обработаны для игры</p>' +
      '<p class="small">Шрифт Nunito, лицензия OFL</p><button class="gold" data-a="settings"><span>Назад</span></button>');
  }
  $("card").addEventListener("click", function (e) {
    var b = e.target.closest ? e.target.closest("button") : null; if (!b || !popOpen()) return;
    var a = b.dataset.a; sfx("pick");
    if (a === "next") { hide(); start(true); }
    else if (a === "close") { hide(); touch(); }
    else if (a === "again") { save.total -= Core.left(Core.build(save.lvl)) - Core.left(B); hide(); start(true); }
    else if (a === "about") about();
    else if (a === "settings") settings();
    else if (a === "music") { save.music = !save.music; persist(); music(); settings(); }
    else if (a === "sound") { save.sound = !save.sound; persist(); settings(); }
  });
  $("bSet").addEventListener("click", function () { if (!won) { sfx("pick"); settings(); } });
  $("bUndo").addEventListener("click", undo);
  $("bHint").addEventListener("click", function () { if (!won) { sfx("sparkle"); giveHint(); } });

  // ---------- touch: tap a treasure and then a shelf, or simply drag it
  $("stage").addEventListener("pointerdown", function (e) {
    if (won || popOpen() || drag) return;
    touch();
    var t = e.target; if (t.closest && t.closest("button")) return;
    var y = e.clientY, k = geo;
    if (e.clientX > k.kx && e.clientX < k.kx + k.kw && y > k.ky && y < k.gy - 4) { moodFor("yawn", 1600); sfx("sparkle"); return; }
    var hit = shelfAt(e.clientX, y); if (!hit) { select(null); if (hinting) showHint(); guide(); return; }
    var x = B.shelves[hit.i][hit.p];
    if (sel && hit.i !== sel.i && Core.holes(B.shelves[hit.i])) { doMove(sel.i, sel.p, hit.i, hit.p); return; }
    if (!x) { select(null); if (hinting) showHint(); guide(); return; }
    var q = spot(hit.i, hit.p);
    drag = { pid: e.pointerId, id: x.id, i: hit.i, p: hit.p, x0: e.clientX, y0: y, dx: q.x - e.clientX, dy: q.y - y, moved: false, was: !!(sel && sel.id === x.id) };
    select({ id: x.id, i: hit.i, p: hit.p }); sfx("pick");
    if (hinting) { if (hinting.from === hit.i && hinting.p === hit.p) showHint(); else clearHint(); }
    guide();
  });
  addEventListener("pointermove", function (e) {
    if (!drag || e.pointerId !== drag.pid) return;
    var el = els[drag.id]; if (!el) { drag = null; return; }
    if (!drag.moved && Math.abs(e.clientX - drag.x0) + Math.abs(e.clientY - drag.y0) > 16) { drag.moved = true; el.classList.add("drag"); }
    if (drag.moved) place(el, e.clientX + drag.dx, e.clientY + drag.dy);
  });
  function drop(e, cancelled) {
    if (!drag || e.pointerId !== drag.pid) return;
    var d = drag, el = els[d.id]; drag = null;
    if (el) el.classList.remove("drag");
    if (!d.moved) { if (d.was) { select(null); if (hinting) showHint(); guide(); } return; }
    var hit = cancelled ? null : shelfAt(e.clientX + d.dx + geo.size / 2, e.clientY + d.dy + geo.size / 2);
    if (!(hit && doMove(d.i, d.p, hit.i, hit.p))) { select(null); if (hinting) showHint(); render(); guide(); }
  }
  addEventListener("pointerup", function (e) { drop(e, false); });
  addEventListener("pointercancel", function (e) { drop(e, true); });
  addEventListener("contextmenu", function (e) { e.preventDefault(); });
  addEventListener("resize", function () { if (B) layout(); });

  /** Android back button: closes a popup; false = nothing to close. */
  window.onBack = function () {
    if (!popOpen()) return false;
    if (!won) { hide(); touch(); return true; }
    return false;
  };
  window.Game = { board: function () { return B; }, spot: spot, geo: function () { return geo; }, save: function () { return save; } };
  music(); start(false);
})();
