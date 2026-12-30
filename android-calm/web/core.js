// Rules of the calm version. No UI here: the same file is played by tools/check_levels.js.
// A board can never lock up: every treasure is visible, and at least three places are always free,
// so any treasure can be brought to any shelf.
(function (root) {
  "use strict";
  var CHAPTERS = [
    ["cave", "tr_cat_statue tr_chest_small tr_crown tr_goblet tr_helmet tr_jeweled_egg tr_key_gold tr_pocket_watch tr_ring tr_shield tr_necklace tr_tiara"],
    ["pirate", "pi_00 pi_01 pi_02 pi_03 pi_04 pi_05 pi_07 pi_08 pi_11 pi_12 pi_15"],
    ["ice", "ic_00 ic_01 ic_02 ic_03 ic_04 ic_06 ic_07 ic_08 ic_09 ic_10 ic_11 ic_13"],
    ["sky", "sk_01 sk_02 sk_03 sk_05 sk_06 sk_08 sk_09 sk_10 sk_11 sk_12 sk_13 sk_15"],
    ["ship", "sh_00 sh_01 sh_02 sh_03 sh_04 sh_06 sh_07 sh_08 sh_09 sh_11 sh_14 sh_15"],
    ["tomb", "eg_00 eg_01 eg_02 eg_04 eg_05 eg_06 eg_07 eg_08 eg_11 eg_12 eg_14"],
    ["forge", "lg_amulet lg_ancient_coin lg_egg_blue lg_egg_red lg_egg_gold lg_golden_harp lg_magic_lamp lg_moon_pearl lg_star_crystal lg_wizard_ring lg_rune_stone lg_kings_seal"],
    ["haunted", "ha_00 ha_02 ha_03 ha_04 ha_05 ha_06 ha_07 ha_09 ha_14 ha_15"]
  ].map(function (c) { return { bg: c[0], items: c[1].split(" ") }; });
  var PER_CHAPTER = 10;

  function rng(seed) {                         // mulberry32: the same level is the same on every phone
    var a = (seed * 2654435761) >>> 0;
    return function () {
      a = (a + 0x6D2B79F5) >>> 0;
      var t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  function shuffle(a, r) {
    for (var i = a.length - 1; i > 0; i--) { var j = Math.floor(r() * (i + 1)), t = a[i]; a[i] = a[j]; a[j] = t; }
    return a;
  }
  function chapter(n) { return CHAPTERS[Math.floor((n - 1) / PER_CHAPTER) % CHAPTERS.length]; }
  /** [rows, sets of three] */
  function shape(n) {
    if (n === 1) return [2, 2];
    if (n === 2) return [2, 3];
    if (n <= 5) return [3, 4];
    if (n <= 10) return [3, 5];
    if (n % 5 === 1) return [3, 5];            // a short rest
    if (n > 30 && n % 5 === 0) return [4, 7];  // a bit fuller
    return [4, 6];
  }
  function triple(s) { return !!(s[0] && s[1] && s[2] && s[0].k === s[1].k && s[1].k === s[2].k); }

  function build(n) {
    var ch = chapter(n), sh = shape(n), cells = sh[0] * 2;
    for (var salt = 0; ; salt++) {
      var r = rng(n * 1000 + salt), kinds = shuffle(ch.items.slice(), r).slice(0, sh[1]), bag = [], id = 1;
      kinds.forEach(function (k) { for (var i = 0; i < 3; i++) bag.push({ id: id++, k: k }); });
      while (bag.length < cells * 3) bag.push(null);
      shuffle(bag, r);
      var shelves = [];
      for (var c = 0; c < cells; c++) shelves.push(bag.slice(c * 3, c * 3 + 3));
      if (!shelves.some(triple)) return { n: n, rows: sh[0], shelves: shelves };
    }
  }
  function holes(s) { return s.filter(function (x) { return !x; }).length; }
  function left(b) { return b.shelves.reduce(function (a, s) { return a + 3 - holes(s); }, 0); }
  /** The free place nearest to p, or -1. */
  function nearest(s, p) {
    var best = -1;
    for (var q = 0; q < 3; q++) if (!s[q] && (best < 0 || Math.abs(q - p) < Math.abs(best - p))) best = q;
    return best;
  }
  /** Moves a treasure; returns null when impossible, else {taken: [three items] or null}. */
  function move(b, from, p, to, q) {
    var A = b.shelves[from], B = b.shelves[to];
    if (!A || !B || from === to || !A[p]) return null;
    q = nearest(B, q == null ? 0 : q);
    if (q < 0) return null;
    B[q] = A[p]; A[p] = null;
    if (!triple(B)) return { q: q, taken: null };
    var t = B.slice(); b.shelves[to] = [null, null, null];
    return { q: q, taken: t };
  }
  /** A move that always brings the nearest triple one step closer, so following hints finishes any board. */
  function hint(b) {
    var S = b.shelves, best = null, seen = {};
    S.forEach(function (s) { s.forEach(function (x) { if (x) seen[x.k] = 1; }); });
    Object.keys(seen).forEach(function (k) {
      S.forEach(function (s, t) {
        var c = s.filter(function (x) { return x && x.k === k; }).length;
        var d = 3 - c + (3 - holes(s) - c);
        if (!best || d < best.d) best = { d: d, k: k, t: t };
      });
    });
    if (!best) return null;
    var T = S[best.t], i, p;
    if (holes(T)) {
      for (i = 0; i < S.length; i++) if (i !== best.t) for (p = 0; p < 3; p++)
        if (S[i][p] && S[i][p].k === best.k) return { from: i, p: p, to: best.t };
    }
    for (p = 0; p < 3; p++) if (T[p] && T[p].k !== best.k) break;
    var pick = -1, score = -1;
    for (i = 0; i < S.length; i++) if (i !== best.t && holes(S[i])) {
      var same = S[i].filter(function (x) { return x && x.k === T[p].k; }).length;
      var sc = same * 10 + holes(S[i]);
      if (sc > score) { score = sc; pick = i; }
    }
    return { from: best.t, p: p, to: pick };
  }
  root.Core = { CHAPTERS: CHAPTERS, PER_CHAPTER: PER_CHAPTER, chapter: chapter, shape: shape, build: build,
                move: move, hint: hint, holes: holes, left: left, nearest: nearest, triple: triple };
})(typeof window !== "undefined" ? window : module.exports);
