/* OPL-206, second round. Where the ink over a translation goes after an answer. The owner chose way 3; way 2 stays for a character out of sight, way 1 only for the comparison.
   Each one is a function of time only: (what was measured once, seconds) -> shapes. Flutter repeats them with one CustomPainter and one controller. Lengths in points. */
const Leave = (() => {
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v)), part = (t, a, b) => clamp((t - a) / (b - a), 0, 1), soft = t => t * t * (3 - 2 * t), out = t => 1 - (1 - t) ** 3, bell = (d, w) => Math.exp(-((d / w) ** 2)), f1 = v => v.toFixed(1);
  // a closed line through the middles of the sides, like all the other ink
  const smooth = pts => { const n = pts.length, m = i => { const p = pts[i % n], q = pts[(i + 1) % n]; return f1((p[0] + q[0]) / 2) + ' ' + f1((p[1] + q[1]) / 2); }; let d = 'M' + m(0); for (let i = 1; i <= n; i++) { const p = pts[i % n]; d += `Q${f1(p[0])} ${f1(p[1])} ${m(i)}`; } return d + 'Z'; };
  // the upper and the lower edge of the puddle at a given x
  const edges = pts => x => { let a = Infinity, b = -Infinity; for (let i = 0; i < pts.length; i++) { const p = pts[i], q = pts[(i + 1) % pts.length]; if ((p[0] <= x) === (q[0] <= x)) continue; const y = p[1] + (q[1] - p[1]) * (x - p[0]) / (q[0] - p[0]); a = Math.min(a, y); b = Math.max(b, y); } return [a, b]; };
  const reach = pts => [Math.min(...pts.map(p => p[0])) + .5, Math.max(...pts.map(p => p[0])) - .5];
  // a drop with a tail against its way. (bx, by): where the tail points, length 1
  const drop = (x, y, r, tail, bx, by, a) => { const nx = Math.cos(a), ny = Math.sin(a), k = Math.max(0, nx * bx + ny * by) ** 3 * tail; return [x + nx * r + bx * k, y + ny * r + by * k]; };
  // a soft bead, no two alike: the upper and the lower side go in low waves
  const pill = (x, y, w, h, no) => { const m = Math.max(2, Math.round(w / 11)), a = [], b = [], in_ = Math.min(w / 2, h * .28), wave = i => 1.3 * Math.sin(no * 2.1 + i * 1.9); for (let i = 0; i <= m; i++) { const px = lerp(x + in_, x + w - in_, i / m); a.push([px, y - .5 + wave(i)]); b.unshift([px, y + h + .5 + wave(i + 3)]); } return smooth([[x - 1, y + h * .5], ...a, [x + w + 1, y + h * .5], ...b]); };
  const ring = (n, f) => smooth(Array.from({length:n}, (_, i) => f(i / n * Math.PI * 2)));
  const at = (svg, r) => { const P = svg.parentElement.getBoundingClientRect(), z = P.width / svg.parentElement.offsetWidth || 1, x = (r.left - P.left) / z, w = r.width / z; return {l:svg.box.rtl ? P.width / z - x - w : x, t:(r.top - P.top) / z, w, h:r.height / z}; }; // a box on the screen in the points of the drawing

  /* 1. The letters drink the ink. Text is over the ink from the first frame; the puddle parts into words, each word takes its share, stays blue for a moment and dries */
  const letters = {s:.94,
    start(svg, pts) { const span = svg.parentElement.firstElementChild; svg.plain = span.textContent; span.innerHTML = svg.plain.split(/(\s+)/).map(w => w.trim() ? '<i class="w206"></i>' : w).join(''); const ws = svg.plain.split(/\s+/).filter(Boolean), els = [...span.querySelectorAll('.w206')]; els.forEach((e, i) => e.textContent = ws[i]);
      svg.parentElement.classList.add('drink'); return {pts, words:els.map((e, i) => ({e, late:.2 * i / Math.max(1, els.length - 1), no:i, rs:[...e.getClientRects()].filter(r => r.width > 1).map(r => at(svg, r))}))}; },
    draw(o, t) { let hole = ''; for (const w of o.words) { const s = t - w.late, k = part(s, 0, .24), left = 1 - soft(part(s, .23, .37)), dry = soft(part(s, .5, .74)), blue = soft(part(s, .2, .32)); let d1 = '';
        w.e.style.color = dry ? `color-mix(in srgb,var(--wet),var(--ink2) ${f1(dry * 100)}%)` : `color-mix(in srgb,var(--ink),var(--wet) ${f1(blue * 100)}%)`;
        for (const r of w.rs) { const d = lerp(15, -1, out(k)) - r.h * .2 * soft(part(s, .16, .34)), wd = r.w + 2 * Math.max(d, -r.w / 2 + 1), h = r.h + 2 * d; const x = r.l + (r.w - wd) / 2, y = r.t + (r.h - h) / 2; d1 += pill(x, y, wd, h, w.no); } if (left) hole += `<path d="${d1}" fill="#fff" opacity="${left.toFixed(2)}"/>`; }
      return {d:smooth(o.pts), tint:soft(part(t, 0, .1)), hole:hole || '<g/>'}; },
    end(svg) { const p = svg.parentElement; p.firstElementChild.textContent = svg.plain; p.classList.remove('drink'); }};

  /* 2. The ink runs down over the edge of the card. The upper line opens first; the last ink hangs in drips, they fall behind the answers into the panel */
  const over = {s:1,
    start(svg, pts) { const [L, R] = reach(pts), y = edges(pts), card = at(svg, svg.closest('.bub').getBoundingClientRect()), res = svg.closest('.scroll').querySelector('.res'), low = res ? at(svg, res.getBoundingClientRect()).t + 40 : 700, n = clamp(Math.round((R - L) / 84), 2, 5), w = (R - L) / n;
      const lip = x => { const c = 30, a = Math.min(x - card.l, card.l + card.w - x), k = c - clamp(a, 0, c); return card.t + card.h - (c - Math.sqrt(c * c - k * k)); }, drips = Array.from({length:n}, (_, i) => ({x:L + w * (i + [.42, .7, .34, .62, .5][i]), go:.25 + [.02, .13, 0, .09, .05][i], r:[8.5, 5.5, 9.5, 6.5, 7.5][i], hang:[19, 12, 21, 15, 17][i], wide:[10, 7, 11.5, 8, 9][i]}));
      const xs = []; for (let x = L; x < R; x += 3) xs.push(x); xs.push(R); return {low, drips, w, cols:xs.map(x => { const [a, b] = y(x); return {x, a, b, e:lip(x), end:Math.sqrt(1 - (1 - clamp(Math.min(x - L, R - x) / 16, 0, 1)) ** 2)}; })}; },
    draw(o, t) { let d = '', run = []; const flush = () => { if (run.length > 1) d += smooth([...run.map(c => [c[0], c[1]]), ...run.slice().reverse().map(c => [c[0], c[2]])]); run = []; }, grow = out(part(t, 0, .17));
      const k = soft(part(t, .1, .24)); // low waves turn into round drips: the shoulders go first
      for (const c of o.cols) { const lag = Math.max(...o.drips.map(p => { const u = Math.abs(c.x - p.x); return lerp(p.wide / 11.5 * (.5 + .5 * Math.cos(Math.PI * Math.min(1, u / o.w / .6))), Math.sqrt(Math.max(0, 1 - (u / lerp(o.w * .5, p.wide * 1.15, k)) ** 2)), k); })), fall = part(t, .01 + .05 * lag, .25 + .14 * lag) ** 1.5; let hang = 0; for (const p of o.drips) hang += p.hang * (t < p.go ? part(t, .06, p.go) ** 2 : 1 - soft(part(t, p.go, p.go + .12))) * Math.exp(-((Math.abs(c.x - p.x) / p.wide) ** 2.6));
        const a = lerp(c.a, c.e + 3 + hang * .7, fall), b = lerp(c.b, lerp(c.b, c.e + 2, c.end), grow) + hang; b - a > .4 ? run.push([c.x, a, b]) : flush(); } flush();
      for (const p of o.drips) { const s = t - p.go; if (s < 0) continue; const e = o.cols.reduce((m, c) => Math.abs(c.x - p.x) < Math.abs(m.x - p.x) ? c : m).e, y = e + 2 + p.hang - p.r + 90 * s + 1150 * s * s; if (y < o.low) d += ring(18, a => drop(p.x, y, p.r * (.7 + .3 * part(s, 0, .06)), Math.min(16, 4 + 40 * s), 0, -1, a)); }
      return {d:d || 'M0 0'}; }};

  /* 3. The character drinks the ink. The puddle parts into drops in several places at once; they fly to the blot, and it takes each one with a gulp */
  const GO = .5, NEXT = .04, TURN = {2:[0, 1], 3:[0, 2, 1], 4:[0, 2, 1, 3], 5:[0, 3, 1, 4, 2], 6:[0, 3, 1, 5, 2, 4]}, drink = {s:GO + NEXT * 5, over:1,
    start(svg, pts) { const [L, R] = reach(pts), y = edges(pts), slot = svg.closest('.phone').querySelector('.res .char[data-who=blot]'), n = clamp(Math.round((R - L) / 56), 2, 6), w = (R - L) / n, H = 12;
      return {svg, slot, lumps:Array.from({length:n}, (_, i) => { const a = Math.max(L, L + w * i - 4), b = Math.min(R, L + w * (i + 1) + 4), top = [], low = []; for (let j = 0; j < H; j++) { const x = lerp(a, b, j / (H - 1)), e = y(x); top.push([x, e[0]]); low.unshift([x, e[1]]); } const all = [...top, ...low]; for (const p of all) { const m = (e => (e[0] + e[1]) / 2)(y(p[0])), c = d => Math.sqrt(1 - (1 - clamp(d / 15, 0, 1)) ** 2); p.push(m, c(p[0] - a), c(b - p[0])); } return {pts:all, x:(a + b) / 2, y:all.reduce((s, p) => s + p[1], 0) / all.length, r:[10, 11.5, 9.5, 11, 10, 11][i], late:TURN[n][i] * NEXT, side:[-14, 10, -6, 16, -10, 6][i]}; })}; },
    draw(o, t) { const c = at(o.svg, o.slot.getBoundingClientRect()), X = c.l + c.w / 2, Y = c.t + c.h * .52; let d = '', far = 0;
      for (const l of o.lumps) { const s = clamp((t - l.late) / GO, 0, 1); if (s >= 1) { if (!l.got) { l.got = 1; if (o.live) Ink.gulp(o.slot, l.x - X, l.y - Y, l.r); } continue; }
        const q = part(s, .1, 1) ** 1.9, m = soft(part(s, 0, .46)), mx = l.x + l.side + (X - l.x) * .2, my = lerp(l.y, Y, .55), u = 1 - q, x = u * u * l.x + 2 * u * q * mx + q * q * X, y = u * u * l.y + 2 * u * q * my + q * q * Y;
        let bx = -(2 * u * (mx - l.x) + 2 * q * (X - mx)), by = -(2 * u * (my - l.y) + 2 * q * (Y - my)); const v = Math.hypot(bx, by) || 1; bx /= v; by /= v; const tail = 22 * m * Math.sin(Math.PI * clamp(q * 1.1, 0, 1)), r = l.r * (1 - .35 * part(q, .8, 1)), n = l.pts.length;
        const li = o.lumps.indexOf(l), free = near => near ? soft(part(t, Math.min(near.late, l.late), Math.min(near.late, l.late) + .1)) : 0, lw = free(o.lumps[li - 1]), rw = free(o.lumps[li + 1]); // a side gets round as soon as the neighbour lets it go
        d += smooth(l.pts.map((p, j) => { const g = drop(x, y, r, tail, bx, by, Math.PI + (j + .5) / n * Math.PI * 2), px = p[0] + (x - l.x), py = p[2] + (p[1] - p[2]) * lerp(1, p[3], lw) * lerp(1, p[4], rw) + (y - l.y); return [lerp(px, g[0], m), lerp(py, g[1], m)]; })); far = Math.max(far, q); }
      return {d:d || 'M0 0', tint:far}; }};
  // the character may be out of sight (very large text): then the ink takes the way that needs no character
  const seen = svg => { const s = svg.closest('.phone').querySelector('.res .char[data-who=blot]'); if (!s) return; const r = s.getBoundingClientRect(), p = svg.closest('.phone').getBoundingClientRect(); return r.width > 1 && r.top < p.bottom - r.height / 2 && r.top > p.top; };
  return {of:(v, svg) => v === 1 ? letters : v === 3 && seen(svg) ? drink : over};
})();
