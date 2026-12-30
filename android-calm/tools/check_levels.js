// Plays the first 1000 levels three ways: by hints only, and after long random (bad) play, then by hints.
const { Core } = require("../web/core.js");
const copy = b => JSON.parse(JSON.stringify(b));
let max = 0, sum = 0, worstMess = 0;
function byHints(b, n) {
  let m = 0;
  while (Core.left(b)) {
    const h = Core.hint(b);
    if (!h || !Core.move(b, h.from, h.p, h.to)) throw Error("no way on level " + n);
    if (++m > 200) throw Error("hints loop on level " + n);
  }
  return m;
}
const N = 1000;
for (let n = 1; n <= N; n++) {
  const b = Core.build(n), sets = Core.shape(n)[1], cnt = {};
  b.shelves.forEach(s => s.forEach(x => { if (x) cnt[x.k] = (cnt[x.k] || 0) + 1; }));
  if (Object.keys(cnt).length !== sets || Object.values(cnt).some(c => c !== 3)) throw Error("bad board " + n);
  if (b.shelves.length * 3 - sets * 3 < 3) throw Error("too few free places " + n);
  const m = byHints(copy(b), n); max = Math.max(max, m); sum += m;
  for (let t = 0; t < 20; t++) {
    const c = copy(b);
    for (let i = 0; i < 60 && Core.left(c); i++) {
      const S = c.shelves.length, before = Core.left(c);
      Core.move(c, Math.floor(Math.random() * S), Math.floor(Math.random() * 3), Math.floor(Math.random() * S), Math.floor(Math.random() * 3));
      const after = Core.left(c); if (after !== before && after !== before - 3) throw Error("lost items " + n);
    }
    worstMess = Math.max(worstMess, byHints(c, n));
  }
}
console.log(`OK: ${N} levels, by hints avg ${(sum / N).toFixed(1)} moves, max ${max}; after 20 random spoilings each, still finished in at most ${worstMess} moves`);
