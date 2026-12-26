// Ink inside the controls: tubes, rings, drops that run between two places, colour that spills from the finger.
// The same springs and the same step as in ink.js, painted on one small canvas per control. Flutter: CustomPainter and one Ticker.
// Rules: a control moves only while it waits, changes or is touched. At rest its shape is exactly the old one. The action never waits for the ink.
const Flow = (() => {
  const STEP = 1 / 240, TAU = Math.PI * 2, clamp = (v, a, b) => Math.min(b, Math.max(a, v)), bell = (d, w) => Math.exp(-((d / w) ** 2));
  /* ---------- numbers for development ---------- */
  // Waiting tube. h: height, pt. fill: how full. period: there and back, seconds. push: how strongly the tube is tilted to each side in turn.
  // drag: friction of the ink, higher is thicker. film: how much harder it is to leave the wall, this makes the thin tail. smooth: how much neighbours pull each other along, pt2/s, no ripples
  const WAIT = {calm:{h:12, fill:.42, period:4.4, push:3.4, drag:3.8, film:.09, smooth:1500}, thick:{h:20, fill:.42, period:3.4, push:3.6, drag:3.5, film:.09, smooth:2500}, wide:{h:28, fill:.4, period:2.8, push:4, drag:3.2, film:.09, smooth:3500}};
  // the shape of the waiting ink: under `from` of the height there is only a film, from `full` on it touches the top
  const LUMP = {from:.26, full:1.1};
  // front: the edge of a filling tube. reach: how far it stretches, share of its speed. swell: the portion of new ink that runs through the tube, pt; pace: pt per second. most: the farthest the edge stretches, share of the height
  const FILL = {front:{k:70, c:12}, reach:.1, nose:{k:240, c:15}, swell:3, wide:16, pace:420, most:.5};
  const RING = {turn:1.15, fall:.5, head:1.28, tail:.3}; // turn: seconds. fall: how much faster it runs down than up. head, tail: half of the thickness, share of the old line
  const DROP = {lead:{k:460, c:36}, trail:{k:210, c:25}, neck:.55}; // the front edge runs ahead, the back one catches up; neck: how much thinner the tail is while it is stretched
  const SPILL = {k:46, c:12}, SHEET = {rise:{k:230, c:28}, edge:{k:260, c:15}, share:.004, most:6, from:.12};
  const spring = (o, x, v, to, s, dt) => { o[v] += (s.k * (to - o[x]) - s.c * o[v]) * dt; o[x] += o[v] * dt; };

  const canvas = (host, w, h, pad, first) => {
    const c = document.createElement('canvas'), d = Math.min(devicePixelRatio || 1, 3); c.className = 'flow'; c.setAttribute('aria-hidden', 'true'); c.width = Math.round((w + pad * 2) * d); c.height = Math.round((h + pad * 2) * d);
    c.style.cssText = `width:${w + pad * 2}px;height:${h + pad * 2}px;left:${-pad}px;top:${-pad}px`; first ? host.prepend(c) : host.append(c);
    const x = c.getContext('2d'); return {c, x, clear() { x.setTransform(1, 0, 0, 1, 0, 0); x.clearRect(0, 0, c.width, c.height); x.setTransform(d, 0, 0, d, pad * d, pad * d); }};
  };
  const poly = (x, pts) => { x.beginPath(); pts.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); x.closePath(); };
  const color = (el, n) => getComputedStyle(el).getPropertyValue('--' + n).trim();
  const cap = (x, w, r) => { const d = Math.min(x, w - x); return d >= r ? 0 : r - Math.sqrt(Math.max(0, r * r - (r - d) ** 2)); }; // how far the round end of a tube cuts in at x

  /* ---------- the waiting tube: a row of columns, ink runs between them, nothing is lost ---------- */
  class Slosh {
    constructor(el) {
      const o = this.o = WAIT[el.dataset.wait]; this.el = el; el.style.height = o.h + 'px'; this.w = el.offsetWidth; const n = this.n = clamp(Math.round(this.w / 7), 24, 72); this.dx = this.w / n; this.cv = canvas(el, this.w, o.h, 0);
      this.h = new Float64Array(n).fill(o.h * o.fill); this.u = new Float64Array(n + 1); this.q = new Float64Array(n + 1); this.t = 0; this.live = 1; this.recolor();
    }
    recolor() { this.ink = color(this.el, 'link'); this.gloss = color(this.el, 'gloss'); }
    step(dt) {
      const {h, u, q, n, dx, o, w} = this, H = o.h, mean = H * o.fill, wave = 2 * w / o.period, g = wave * wave / mean; this.t += dt;
      const a = (o.push * Math.sin(this.t / o.period * TAU) + (Flow.tilt ? 1.6 * Ink.aim : 0)) * g * 2 * mean / w, p = i => h[i] + 6 * Math.max(0, h[i] - H * .97);
      let left = p(0); for (let i = 1; i < n; i++) { const right = p(i), low = Math.max(.6, Math.min(h[i - 1], h[i])), k = u[i]; this.q[i] = k + (a - g * (right - left) / dx - o.drag * (1 + o.film * (mean / low) ** 2) * k - k * (k > 0 ? k - u[i - 1] : u[i + 1] - k) / dx + o.smooth * (u[i + 1] + u[i - 1] - 2 * k) / dx / dx) * dt; left = right; }
      for (let i = 1; i < n; i++) u[i] = clamp(q[i], -dx / dt * .4, dx / dt * .4);
      for (let i = 1; i < n; i++) q[i] = u[i] * h[u[i] > 0 ? i - 1 : i]; q[0] = q[n] = 0;
      for (let i = 0; i < n; i++) h[i] -= (q[i + 1] - q[i]) / dx * dt;
    }
    // Reduce Motion: a lump in the middle, so it does not look like a part that is done
    settle() { for (let i = 0; i < this.n; i++) this.h[i] = this.o.h * (.12 + .8 * bell((i + .5) / this.n - .5, .3) ** 2); }
    paint() {
      const {w, o, h, n, dx, cv} = this, H = o.h, r = H / 2, x = cv.x, top = [], low = [], film = Math.max(1.2, H * .07), g = i => h[clamp(i, 0, n - 1)];
      const at = s => { const f = s / dx - .5, i = Math.floor(f), t = f - i, u = 1 - t; return (u * u * u * g(i - 1) + (3 * t * t * t - 6 * t * t + 4) * g(i) + (3 * u * u * u - 6 * u * u + 4) * g(i + 1) + t * t * t * g(i + 2)) / 6; };
      // the ink holds together: thin places are only a film, thick ones a lump with a round edge
      const body = s => { const k = clamp((at(s) / H - LUMP.from) / (LUMP.full - LUMP.from), 0, 1), d = (H + 1) * Math.sqrt(1 - (1 - k) ** 2); return Math.log(Math.exp(film) + Math.exp(d)); };
      let mass = 0, mid = 0, wide = 0; for (let i = 0; i < n; i++) { const m = Math.max(0, h[i] / H - LUMP.from); mass += m; mid += m * i; } mid /= mass || 1; for (let i = 0; i < n; i++) wide += Math.max(0, h[i] / H - LUMP.from) * (i - mid) ** 2; wide = Math.sqrt(wide / (mass || 1));
      for (let s = 0; s <= w; s += s < r || s > w - r - 1 ? .5 : 1) { const c = cap(s, w, r); top.push([s, clamp(H - body(s), c, H - c)]); low.unshift([s, H - c]); }
      cv.clear(); poly(x, top.concat(low)); x.fillStyle = this.ink; x.fill();
      // one short light at the upper left of the lump, as on a blot
      const from = clamp((mid + .5 - wide * 1.05) * dx, r * 1.1, w - r - 30), long = clamp(wide * dx * .35, 10, 30), deep = clamp((Math.min(body(from), body(from + long)) / H - .5) / .3, 0, 1); if (!deep) return;
      x.globalAlpha = deep; x.strokeStyle = this.gloss; x.lineWidth = H * .15; x.lineCap = 'round'; const y = Math.max(0, ...[0, .5, 1].map(k => H - body(from + long * k))) + H * .24; x.beginPath(); x.moveTo(from, y); x.lineTo(from + long, y); x.stroke(); x.globalAlpha = 1;
    }
    get busy() { return true; }
  }

  /* ---------- a tube that fills: a portion of ink runs along it, then the front moves on ---------- */
  // the front between the top at a and the bottom at b, nose at f; returns [x, y] from the top to the bottom
  const front = (a, b, f, y, H, inset) => { const l = []; for (let i = 0; i <= 14; i++) { const t = i / 14 * Math.PI / 2; l.push([a + (f - a) * Math.sin(t), y - (y - inset) * Math.cos(t)]); } for (let i = 13; i >= 0; i--) { const t = i / 14 * Math.PI / 2; l.push([b + (f - b) * Math.sin(t), y + (H - inset - y) * Math.cos(t)]); } return l; };
  class Fill {
    constructor(el, was) {
      this.el = el; this.i = el.querySelector('i'); this.pale = el.querySelector('.now'); this.w = el.offsetWidth; this.H = el.offsetHeight; this.cv = canvas(el, this.w, this.H, 5); this.key = 'tube' + (el.closest('[data-dl]') ? 1 : '');
      const to = this.goal(); this.f = was && was.of === el.getAttribute('aria-valuemax') ? was.f : to; this.v = was ? was.v : 0; this.nose = this.nv = 0; this.t = 0; this.to = this.f; this.s = null; this.recolor();
    }
    recolor() { this.ink = color(this.el, 'link'); this.track = color(this.el, 'track'); this.gloss = color(this.el, 'gloss'); }
    goal() { return clamp(parseFloat(this.i.style.width) / 100 * this.w, this.H, this.w); }
    keep() { return {f:this.f, v:this.v, of:this.el.getAttribute('aria-valuemax')}; }
    get asks() { return this.pale && this.pale.classList.contains('on'); }
    step(dt) {
      this.t += dt; const to = this.goal();
      if (to > this.to + .5 && this.s == null) this.s = -20; else if (to < this.to - .5) this.to = to; // less than before: no portion of ink, the front just goes back
      if (this.s != null) { this.s += FILL.pace * dt; if (this.s > this.f - 14) this.to = to; if (this.s > this.f + 24) this.s = null; }
      spring(this, 'f', 'v', this.to, FILL.front, dt); spring(this, 'nose', 'nv', clamp(this.v * FILL.reach, -3, this.H * FILL.most) + (this.asks ? this.H * FILL.most * (.5 - .5 * Math.cos(this.t / 2.2 * TAU)) : 0), FILL.nose, dt);
    }
    paint() {
      const {w, H, cv, s} = this, r = H / 2, x = cv.x, f = clamp(this.f, H, w), full = clamp((w - f) / r, 0, 1), big = q => s == null ? 0 : FILL.swell * bell(q - s, FILL.wide) * clamp((f + 6 - s) / 20, 0, 1);
      const tube = (to, paint) => { const a = [], b = []; for (let q = 0; q <= to; q += q < r || q > to - r - 1 ? .5 : 2) { const c = cap(q, to, r), g = big(q); a.push([q, c - g]); b.unshift([q, H - c + g]); } poly(x, a.concat(b)); x.fillStyle = paint; x.fill(); };
      cv.clear(); tube(w, this.track);
      if (this.pale) { const to = clamp((parseFloat(this.i.style.width) + parseFloat(this.pale.style.width)) / 100 * w, f, w); x.globalAlpha = .38; tube(to, this.ink); x.globalAlpha = 1; }
      const n = clamp(this.nose, -r * .5, H * .7) * full, a = Math.max(r, f - r - Math.max(0, n) * .6), b = Math.max(r, f - r + n * .4), up = [], down = [];
      for (let q = 0; q < a; q += q < r ? .5 : 2) { const c = cap(q, 9e9, r), g = big(q); up.push([q, c - g]); } for (let q = 0; q < b; q += q < r ? .5 : 2) { const c = cap(q, 9e9, r), g = big(q); down.unshift([q, H - c + g]); }
      poly(x, up.concat(front(a, b, Math.min(w, f + n), H * .5, H, -big(f - r)), down)); x.fillStyle = this.ink; x.fill();
      if (a > r + 6) { x.strokeStyle = this.gloss; x.lineWidth = H * .13; x.lineCap = 'round'; x.beginPath(); x.moveTo(r, H * .3); x.lineTo(a - 2, H * .3); x.stroke(); }
    }
    get busy() { return this.asks || this.s != null || Math.abs(this.f - this.goal()) > .1 || Math.abs(this.v) > .5 || Math.abs(this.nose) > .1 || Math.abs(this.nv) > .5; }
  }

  /* ---------- waiting ring: a heavy drop runs round, quick on the way down, slow on the way up ---------- */
  class Ring {
    constructor(el) { this.el = el; const small = el.matches('.spin i'), b = getComputedStyle(el, small ? null : '::before'), size = this.size = parseFloat(b.width); this.line = parseFloat(b.borderTopWidth) || 3; this.a = 0; el.classList.add('wet'); const p = 4; this.cv = canvas(el, size, size, p); const c = this.cv.c.style; if (!small) { c.left = `calc(50% - ${size / 2 + p}px)`; c.top = `calc(50% - ${size / 2 + p}px)`; } else c.left = c.top = -p + 'px'; this.recolor(); }
    recolor() { this.ink = getComputedStyle(this.el).color; }
    pace(a) { return 1 + RING.fall * Math.sin(a); } // a is clockwise from the top
    step(dt) { this.a = (this.a + TAU / RING.turn * Math.sqrt(1 - RING.fall ** 2) * this.pace(this.a) * dt) % TAU; }
    paint() {
      const {cv, size, line, a} = this, x = cv.x, R = size / 2 - line / 2, m = size / 2, quick = (this.pace(a - .5) - 1) / RING.fall, len = 2.9 + .9 * quick, out = [], inn = []; cv.clear();
      x.globalAlpha = .24; x.strokeStyle = this.ink; x.lineWidth = line; x.beginPath(); x.arc(m, m, R, 0, TAU); x.stroke(); x.globalAlpha = 1;
      const n = 40, head = line * RING.head * (1 - .14 * quick), tail = line * RING.tail; for (let i = 0; i <= n; i++) { const k = i / n, t = a - len * k - Math.PI / 2, w = (tail + (head - tail) * (1 - k) ** 2.2) * Math.min(1, Math.sqrt((1 - k) * 12)); out.push([m + (R + w) * Math.cos(t), m + (R + w) * Math.sin(t)]); inn.unshift([m + (R - w) * Math.cos(t), m + (R - w) * Math.sin(t)]); }
      x.fillStyle = this.ink; poly(x, out.concat(inn)); x.fill(); x.beginPath(); x.arc(m + R * Math.cos(a - Math.PI / 2), m + R * Math.sin(a - Math.PI / 2), head, 0, TAU); x.fill();
    }
    get busy() { return true; }
  }

  /* ---------- a drop that runs from place to place ---------- */
  const dropPath = (x, l, r, mid, H, rad, rest, right) => {
    const len = Math.max(4, r - l), s = len / rest - 1, neck = s > 0 ? DROP.neck * Math.min(1, s) : 0, fat = s < 0 ? 1 - s * .4 : 1, k = Math.min(rad, len / 2, H / 2), up = [], low = [];
    for (let i = 0; i <= 60; i++) { const u = .5 - .5 * Math.cos(i / 60 * Math.PI), q = len * u, h = (H / 2 - cap(q, len, k)) * fat * (1 - neck * (right ? 1 - u : u) ** 1.3); up.push([l + q, mid - h]); low.unshift([l + q, mid + h]); }
    poly(x, up.concat(low)); x.fill();
  };
  class Drop {
    constructor(host, key, spot, paint, was) { this.el = host; this.key = key; this.spot = spot; this.tint = paint; this.cv = canvas(host, host.offsetWidth, host.offsetHeight, 6, 1); host.classList.add('wet'); const t = this.aim(); Object.assign(this, was || {l:t.l, r:t.r, vl:0, vr:0}); this.far = this.r + this.l < t.l + t.r; this.recolor(); }
    recolor() { this.ink = this.tint(); }
    aim() { return this.t = this.spot(); }
    keep() { const {l, r, vl, vr} = this; return {l, r, vl, vr}; }
    step(dt) { const {t} = this; spring(this, 'l', 'vl', t.l, this.far ? DROP.trail : DROP.lead, dt); spring(this, 'r', 'vr', t.r, this.far ? DROP.lead : DROP.trail, dt); }
    paint() { const {cv, t} = this; cv.clear(); cv.x.fillStyle = this.ink; dropPath(cv.x, this.l, this.r, t.y, t.h, t.rad, t.r - t.l, this.far); }
    settle() { this.l = this.t.l; this.r = this.t.r; this.vl = this.vr = 0; }
    get busy() { return Math.abs(this.l - this.t.l) + Math.abs(this.r - this.t.r) > .1 || Math.abs(this.vl) + Math.abs(this.vr) > 1; }
  }
  const spotOf = (host, sel, rad) => () => { const a = host.getBoundingClientRect(), b = host.querySelector(sel).getBoundingClientRect(); return {l:b.left - a.left, r:b.right - a.left, y:b.top - a.top + b.height / 2, h:b.height, rad:Math.min(rad, b.height / 2)}; };

  /* ---------- the switch: the knob is a drop, ink follows it into the tube and drains back ---------- */
  class Switch {
    constructor(el) { this.el = el; this.row = el.closest('[aria-checked]'); el.classList.add('wet'); this.cv = canvas(el, 51, 31, 2); this.sync(); this.settle(); this.recolor(); }
    recolor() { [this.line, this.link, this.on] = ['line','link','on-link'].map(n => color(this.el, n)); }
    sync() { const on = this.row.getAttribute('aria-checked') === 'true'; if (on === this.is) return; this.is = on; this.t = on ? {l:22, r:49} : {l:5.5, r:25.5}; }
    settle() { this.l = this.t.l; this.r = this.t.r; this.vl = this.vr = 0; }
    step(dt) { const {t, is} = this; spring(this, 'l', 'vl', t.l, is ? DROP.trail : DROP.lead, dt); spring(this, 'r', 'vr', t.r, is ? DROP.lead : DROP.trail, dt); }
    paint() {
      const {cv} = this, x = cv.x, k = clamp(((this.l + this.r) / 2 - 15.5) / 20, 0, 1), ink = (this.r + 3 + 6 * k) * clamp(k * 5, 0, 1), size = 20 + 7 * k; cv.clear();
      x.lineWidth = 2; x.beginPath(); x.roundRect(1, 1, 49, 29, 14.5); x.strokeStyle = this.line; x.stroke();
      // the front of the ink is round and always a little ahead of the knob
      if (ink > 1) { x.save(); x.beginPath(); x.roundRect(0, 0, 51, 31, 15.5); x.clip(); x.fillStyle = this.link; x.beginPath(); x.roundRect(-40, 0, 40 + ink, 31, [0, 15.5, 15.5, 0]); x.fill(); x.restore(); }
      x.fillStyle = k > .2 ? this.on : this.line; dropPath(x, this.l, this.r, 15.5, size, size / 2, size, this.is);
    }
    get busy() { return Math.abs(this.l - this.t.l) + Math.abs(this.r - this.t.r) > .1 || Math.abs(this.vl) + Math.abs(this.vr) > 1; }
  }

  /* ---------- colour of an answer or of a choice spreads from the finger ---------- */
  class Spill {
    constructor(el, at) {
      this.el = el; const b = el.getBoundingClientRect(), w = el.clientWidth, h = el.clientHeight, inside = at && at.x > b.left && at.x < b.right && at.y > b.top && at.y < b.bottom; this.x = inside ? at.x - b.left : w / 2; this.y = inside ? at.y - b.top : h / 2;
      this.w = w; this.h = h; this.far = Math.max(...[[0,0],[w,0],[0,h],[w,h]].map(([a, c]) => Math.hypot(a - this.x, c - this.y))); this.r = new Float64Array(28).fill(6); this.v = new Float64Array(28); this.cv = canvas(el, w, h, 0, 1); el.classList.add('spill'); this.recolor();
    }
    recolor() { this.ink = color(this.el, this.el.matches('.opt') ? 'link-soft' : 'rb'); }
    step(dt) { const n = 28; for (let i = 0; i < n; i++) { const a = i / n * TAU, to = this.far * (1.5 + .22 * Math.sin(2 * a + 1) + .16 * Math.sin(3 * a + this.x)), near = this.r[(i + 1) % n] + this.r[(i + n - 1) % n] - 2 * this.r[i]; this.v[i] += (SPILL.k * (to - this.r[i]) - SPILL.c * this.v[i] + 60 * near) * dt; } for (let i = 0; i < n; i++) this.r[i] += this.v[i] * dt; }
    paint() { const {cv, r} = this, x = cv.x, n = 28; cv.clear(); const p = [...r].map((q, i) => [this.x + q * Math.sin(i / n * TAU), this.y - q * Math.cos(i / n * TAU)]); x.beginPath(); p.forEach((a, i) => { const b = p[(i + 1) % n]; if (!i) x.moveTo((p[n-1][0] + a[0]) / 2, (p[n-1][1] + a[1]) / 2); x.quadraticCurveTo(a[0], a[1], (a[0] + b[0]) / 2, (a[1] + b[1]) / 2); }); x.fillStyle = this.ink; x.fill(); if (!this.busy) this.end(); }
    end() { this.cv.c.remove(); this.el.classList.remove('spill'); this.gone = 1; }
    settle() { this.end(); }
    get busy() { return Math.min(...this.r) < this.far * 1.06; }
  }

  /* ---------- the panel from below: it stops, the ink at its upper edge goes on a little ---------- */
  class Rise {
    constructor(sheet) { this.el = sheet; this.y = this.h0 = sheet.offsetHeight; this.v = 0; this.b = this.bv = 0; const w = this.w = sheet.offsetWidth, h = document.createElement('div'); h.className = 'brim'; sheet.before(h); this.host = h; this.cv = canvas(h, w, 14, 0); this.cv.c.style.top = '-13px'; this.recolor(); this.paint(); }
    recolor() { this.ink = color(this.el, 'sheet'); }
    step(dt) { const v = this.v; spring(this, 'y', 'v', 0, SHEET.rise, dt); const a = this.y < this.h0 * SHEET.from ? clamp((this.v - v) / dt, 0, 9000) : 0; this.bv += (SHEET.edge.k * (a * SHEET.share - this.b) - SHEET.edge.c * this.bv) * dt; this.b += this.bv * dt; }
    paint() {
      const {cv, w} = this, x = cv.x, r = 26, b = clamp(this.b, 0, SHEET.most), l = []; this.el.style.transform = this.host.style.transform = this.busy ? `translateY(${Math.max(0, this.y).toFixed(2)}px)` : ''; this.el.style.setProperty('--b', b.toFixed(2) + 'px'); cv.clear(); if (b < .2) return;
      for (let q = r * .8; q <= w - r * .8; q += 3) l.push([q, 13 - b * Math.sin((q - r * .8) / (w - r * 1.6) * Math.PI) ** 1.5]); l.push([w - r * .8, 14], [r * .8, 14]); poly(x, l); x.fillStyle = this.ink; x.fill();
    }
    settle() { this.y = this.v = this.b = this.bv = 0; this.paint(); }
    get busy() { return this.y > .3 || Math.abs(this.v) > 2 || Math.abs(this.b) > .2 || Math.abs(this.bv) > 2; }
  }

  /* ---------- one clock ---------- */
  let items = [], raf = 0, last = 0, acc = 0, mem = {}, at = null, on = true; const cost = [];
  const wake = () => { items.forEach(i => { i.sync && i.sync(); if (Ink.still) { i.settle && i.settle(); i.paint(); } }); if (!raf && !Ink.still && !document.hidden && items.length) { last = 0; raf = requestAnimationFrame(tick); } };
  const tick = now => {
    raf = 0; const t0 = performance.now(), dt = last ? Math.min(.05, (now - last) / 1000) : 1 / 120; last = now; acc += dt * Ink.rate; const n = Math.floor(acc / STEP); acc -= n * STEP;
    if (Ink.still) return wake();
    let busy = 0; for (const i of items) if (i.busy) { for (let k = 0; k < n; k++) i.step(STEP); i.paint(); busy = 1; }
    items = items.filter(i => !i.gone); if (busy) { cost.push(performance.now() - t0); if (cost.length > 600) cost.shift(); raf = requestAnimationFrame(tick); }
  };
  document.addEventListener('visibilitychange', wake);
  return {
    WAIT, LUMP, FILL, RING, DROP, SPILL, SHEET, sim:Slosh, wake, tilt:false,
    get on() { return on; }, set on(v) { on = v; },
    touch(x, y) { at = {x, y}; }, // where the finger was last
    recolor() { items.forEach(i => { i.recolor(); i.paint(); }); },
    stats() { const s = [...cost].sort((a, b) => a - b); return {avg:s.reduce((a, b) => a + b, 0) / (s.length || 1), p95:s[Math.floor(s.length * .95)] || 0, max:s[s.length - 1] || 0, n:s.length}; }, reset() { cost.length = 0; },
    leave() { mem = {}; items.forEach(i => { if (i.key) mem[i.key] = i.keep(); }); items = []; },
    spill(el) { if (!on || Ink.still) return; const s = new Spill(el, at); items.push(s); s.paint(); wake(); },
    // still: a gallery, one picture of every control in the middle of its work
    enter(root, {still, fresh} = {}) {
      const mine = [], all = (s, f) => root.querySelectorAll(s).forEach(e => { if (e.offsetWidth || e.matches('.busy')) mine.push(f(e)); }), was = k => still || Ink.still ? null : mem[k];
      all('.bar[data-wait]', e => new Slosh(e)); if (on) { all('.bar:not([data-wait]):not([data-old])', e => new Fill(e, was('tube' + (e.closest('[data-dl]') ? 1 : '')))); all('.busy,.spin i', e => new Ring(e)); all('.sw', e => new Switch(e));
      all('.seg', e => new Drop(e, 'seg', spotOf(e, '.on', 22), () => color(e, 'pill'), was('seg'))); all('.tabs', e => new Drop(e, 'tabs', spotOf(e, '.on svg', 16), () => color(e, 'pri'), was('tabs'))); }
      if (still) { mine.forEach(i => { if (i instanceof Slosh) for (let k = 0; k < 900; k++) i.step(STEP); if (i instanceof Ring) i.a = 2; i.paint(); }); return; }
      items = mine; if (Ink.still) return wake();
      if (fresh && on) { all('.op.good,.op.bad', e => new Spill(e, at)); const s = root.querySelector('.sheet'); if (s && fresh !== 'same') items.push(new Rise(s)); }
      items.forEach(i => i.paint()); wake();
    }
  };
})();
