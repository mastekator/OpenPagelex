// Liquid ink: every character is a closed ring of points on springs plus a few loose drops, painted on a small canvas.
// No filters, no video, no layout work: Flutter repeats it with CustomPainter, Path.quadraticBezierTo and one Ticker.
// State (position, size, contour, face, all with velocities) lives in the character, not in the screen, so a new
// movement always starts from the current shape and speed. Lengths are in units of a 120 x 120 box, time in seconds.
const lerp = (a, b, k) => a + (b - a) * k;
const Ink = (() => {
  const N = 48, TAU = Math.PI * 2, STEP = 1 / 240, R = 49;
  const SIN = [], COS = [], ANG = []; for (let i = 0; i < N; i++) { const t = i / N * TAU; ANG.push(t > Math.PI ? t - TAU : t); SIN.push(Math.sin(t)); COS.push(Math.cos(t)); }
  // k: stiffness, c: damping, mass is 1. These numbers are the hand-off to development
  const SPRING = { move:{k:140, c:17}, size:{k:120, c:14}, face:{k:260, c:27}, jump:{k:180, c:10}, ring:{k:170, c:9, near:500}, press:{k:900, c:42}, skin:{k:420, c:15, near:900} };
  const IDLE = {amp:.75, fps:30};
  // Tilt. dead, full: change of the gravity direction (sine of the angle) that is ignored / that gives 76% of the way. smooth: seconds, hand tremor goes out.
  // rest: after this many seconds within move the new way to hold the phone becomes the zero, in about settle seconds; drift: the same while it moves. ask: share of the movement on question and answer screens.
  // sag: how far the contour runs ahead, units. gaze: pupils, share of the eye. way: the farthest shift, points
  const TILT = {dead:.015, full:.25, smooth:.12, move:.05, rest:5, settle:3, drift:30, ask:.4, sag:1.8, gaze:.24, eyes:{k:160, c:20}, blot:{way:5, k:60, c:13}, pink:{way:7, k:110, c:15}, amber:{way:3, k:35, c:11}};
  const clampTo = (v, a, b) => Math.min(b, Math.max(a, v)), bell = (d, w) => Math.exp(-((d / w) ** 2));
  const turn = a => a > Math.PI ? a - TAU : a < -Math.PI ? a + TAU : a;
  let rate = 1, still = false;
  // gravity in the axes of the screen (right, down, towards the viewer): last sample, smoothed, zero. aim: where the ink is pulled, 0..1 long
  let held = null, grav = null, zero = null, anchor = null, calmFor = 0, aimX = 0, aimY = 0, share = 1;
  const pull = dt => {
    if (!held) { aimX = aimY = 0; return; }
    calmFor += dt; if (Math.hypot(grav[0] - anchor[0], grav[1] - anchor[1], grav[2] - anchor[2]) > TILT.move) { anchor = [...grav]; calmFor = 0; }
    const slow = calmFor > TILT.rest ? TILT.settle : TILT.drift;
    for (let i = 0; i < 3; i++) { grav[i] += (held[i] - grav[i]) * (1 - Math.exp(-dt / TILT.smooth)); zero[i] += (grav[i] - zero[i]) * (1 - Math.exp(-dt / slow)); }
    // forward and back is a turn between two axes, so it works the same with the phone flat, at an angle or upright
    const x = grav[0] - zero[0], y = zero[1] * grav[2] - zero[2] * grav[1], m = Math.hypot(x, y), k = m > TILT.dead ? Math.tanh((m - TILT.dead) / TILT.full) / m * share : 0;
    aimX = x * k; aimY = y * k;
  };

  /* ---------- poses: plain numbers, so any pose can flow into any other ---------- */
  const calm = {egg:1, arms:0, melt:0, gap:15, ey:-5, er:12, lid:1, my:17, mw:8, open:0, blush:0};
  const POSE = {
    '':calm,
    good:{...calm, egg:0, arms:6, ey:-12, er:9.5, lid:0, my:-2, mw:12, open:15, blush:1},
    bad:{...calm, egg:.3, melt:.3, ey:0, er:10.5, my:18, mw:6},
    flat:{...calm, egg:0, melt:1, ey:0, er:9, lid:.8, my:12, mw:5},
    shut:{...calm, lid:0, mw:4}
  };
  // Today: the pose is a function of the share of cards left, 1..0. The face is small and high while the number is inside
  const day = (left, out) => {
    const k = 1 - left, g = out ? 1 : clampTo(k / .3, 0, 1), y = lerp(36, 53, g);
    return {egg:1 - k, arms:5.5 * clampTo((k - .5) / .5, 0, 1), melt:0, gap:lerp(13, 15, g), ey:y - 63, er:lerp(7.5, 11, g), lid:left ? 1 : 0, my:y + lerp(12, 14, g) - 63, mw:lerp(7, 14, k), open:15 * clampTo((k - .3) / .7, 0, 1), blush:clampTo((k - .3) / .3, 0, 1)};
  };
  const KEYS = Object.keys(calm);
  const HOMES = [[-74,-40,6],[-42,-74,4.5],[14,-85,6.5],[63,-62,5],[80,-10,4],[-82,8,3.5]]; // drops that hover around a happy blot
  const radius = (i, p, phase) => {
    const a = ANG[i], m = p.melt;
    let r = R + lerp(3, 8, p.egg) * bell(a, .5) + 3 * p.egg * SIN[i] ** 2 + p.arms * Math.cos(8 * a) + 1.4 * Math.sin(2 * a + phase);
    if (m > .001) {
      const w = 1 + .22 * m, h = 1 - .32 * m;
      r = r / Math.hypot(SIN[i] / w, COS[i] / h) + 11 * m * (bell(a - 1.95, .42) + bell(a + 1.95, .42));
      if (COS[i] < -.2) r = lerp(r, Math.min(r, R * h / -COS[i]), Math.min(1, m * 2));
    }
    return r;
  };
  const spring = (o, x, v, to, s, dt) => { o[v] += (s.k * (to - o[x]) - s.c * o[v]) * dt; o[x] += o[v] * dt; };
  // one step of a closed ring: e = distance from the target contour, neighbours pull each other, so a push runs along the edge as a wave
  const ringStep = (e, v, s, dt, push) => {
    const n = e.length; let prev = e[n - 1]; const first = e[0];
    for (let i = 0; i < n; i++) { const cur = e[i], next = i + 1 < n ? e[i + 1] : first; v[i] += (-s.k * cur - s.c * v[i] + s.near * (prev + next - 2 * cur) + push(i)) * dt; prev = cur; }
    for (let i = 0; i < n; i++) e[i] += v[i] * dt;
  };
  const trace = (c, X, Y) => {
    const n = X.length; c.beginPath(); c.moveTo((X[n-1] + X[0]) / 2, (Y[n-1] + Y[0]) / 2);
    for (let i = 0; i < n; i++) { const j = (i + 1) % n; c.quadraticCurveTo(X[i], Y[i], (X[i] + X[j]) / 2, (Y[i] + Y[j]) / 2); }
    c.closePath();
  };

  class Body {
    constructor(who) {
      this.who = who; this.phase = {blot:0, pink:2.1, amber:4.2}[who] || 0;
      this.p = {...calm}; this.pv = {}; KEYS.forEach(k => this.pv[k] = 0); this.pose = calm;
      this.r = new Float64Array(N); this.v = new Float64Array(N); this.T = new Float64Array(N); this.e = new Float64Array(N); this.X = new Float64Array(N); this.Y = new Float64Array(N);
      this.x = this.y = this.vx = this.vy = this.ax = this.ay = 0; // offset from the slot, px
      this.s = 1; this.sv = 0; this.size = 1; this.j = this.jv = 0; this.t = 0; this.drops = []; this.queue = []; this.hot = 1;
      this.room = {l:1, r:1, u:1, d:1}; this.level(); // tilt of the body and of the pupils, -1..1. Separate from x and y, so it adds to any scene
      this.settle();
    }
    level() { this.lx = this.ly = this.lvx = this.lvy = this.gx = this.gy = this.gvx = this.gvy = 0; }
    settle() { // jump to the end of any movement: static gallery and Reduce Motion
      Object.assign(this.p, this.pose); KEYS.forEach(k => this.pv[k] = 0); this.x = this.y = this.vx = this.vy = this.ax = this.ay = this.sv = this.j = this.jv = 0; this.s = this.size; this.queue = [];
      for (let i = 0; i < N; i++) { this.r[i] = radius(i, this.p, this.phase); this.v[i] = 0; }
      this.drops = this.drops.filter(d => d.home); this.drops.forEach(d => { [d.x, d.y, d.r] = d.home; d.vx = d.vy = 0; });
      this.hot = 1;
    }
    at(delay, f) { this.queue.push({t:this.t + delay, f}); }
    set(pose) { this.pose = pose; this.hot = 1; }
    kick(angle, power, width = .7) { let sum = 0; const g = []; for (let i = 0; i < N; i++) sum += g[i] = bell(turn(ANG[i] - angle), width); for (let i = 0; i < N; i++) this.v[i] += power * (g[i] - sum / N); this.hot = 1; }
    hop(power) { this.jv -= power; this.hot = 1; }
    edge(a) { return this.s * this.r[Math.round(((a + 2 * TAU) % TAU) / TAU * N) % N]; }
    // drops leave the edge, then fly back and merge
    burst(n, power, from = -1.5, to = 1.5, r = 6) { for (let i = 0; i < n; i++) { const a = n > 1 ? lerp(from, to, i / (n - 1)) : from, d = this.edge(a) - 4; this.drops.push({x:Math.sin(a) * d, y:-Math.cos(a) * d, vx:Math.sin(a) * power * (.8 + .4 * (i % 2)), vy:-Math.cos(a) * power * (.8 + .4 * (i % 2)), r:r * (.75 + .25 * (i * 7 % 3)), age:0, back:.2}); this.kick(a, 60, .3); } }
    satellites(on) { if (on && !this.drops.some(d => d.home)) HOMES.forEach(h => this.drops.push({x:h[0] * .5, y:h[1] * .5, vx:0, vy:0, r:h[2], home:h, age:0})); if (!on) this.drops.forEach(d => { if (d.home) { d.home = null; d.back = 0; d.age = 0; } }); }
    // part of the blot runs down and soaks away: the size follows the lost area
    drain(from, n, floor) { for (let i = 0; i < n; i++) this.at(.1 + i * .13, () => { const a = Math.PI + [-.95, 1.05, -1.1, .9, -1][i], d = this.edge(a) - 9; this.drops.push({x:Math.sin(a) * d, y:-Math.cos(a) * d, vx:0, vy:26, r:1, to:9 - i, age:0, fall:1, floor, wet:1}); this.kick(a, 90, .35); this.size = Math.sqrt(lerp(from * from, 1, (i + 1) / n)); this.hot = 1; }); }
    // more cards for today: the opposite of drain. Drops leave the pressed button at (x, y) and join one by one, the size follows the area that has arrived
    fill(from, n, x, y, joined, done) { this.s = Math.min(this.s, from); this.size = from; let got = 0; for (let i = 0; i < n; i++) { const w = i - (n - 1) / 2; this.drops.push({x:x + w * 17, y, vx:w * 24, vy:-60, r:12 - 2 * (i % 2), age:-.06 - [2,0,3,1,4][i % 5] * .08, fly:.42, joined:() => { this.size = Math.sqrt(lerp(from * from, 1, ++got / n)); this.sv += .5; joined(got); if (got === n) { this.hop(90); done(); } }}); } }
    // app start: drops from all sides merge one by one
    gather(rx, ry, pose, done) {
      const n = 7, full = R * Math.sqrt(.9 / n); this.drops = []; Object.assign(this.p, {...pose, egg:0, arms:0, ...{lid:0, open:0, blush:0, mw:4}}); this.set({...pose, egg:0, arms:0, lid:0, open:0, blush:0, mw:4});
      this.s = this.size = .3; let got = 0;
      for (let i = 0; i < n; i++) { const a = i * 2.4 + .6, d = 1 + .12 * (i % 3); this.drops.push({x:Math.sin(a) * d * rx, y:-Math.cos(a) * d * ry, vx:Math.cos(a) * 60, vy:Math.sin(a) * 60, r:full * (.8 + .2 * (i % 3)), age:-i * .055, fly:.36, joined:() => { this.size = Math.sqrt(.1 + .9 * ++got / n); this.sv += .6; if (got === n) { this.set(pose); this.hop(90); done(); } }}); }
    }
    step(dt) {
      this.t += dt;
      while (this.queue.length) { const i = this.queue.findIndex(q => q.t <= this.t); if (i < 0) break; this.queue.splice(i, 1)[0].f(); }
      const px = this.vx, py = this.vy;
      spring(this, 'x', 'vx', 0, SPRING.move, dt); spring(this, 'y', 'vy', 0, SPRING.move, dt); spring(this, 's', 'sv', this.size, SPRING.size, dt); spring(this, 'j', 'jv', 0, SPRING.jump, dt);
      const L = TILT[this.who]; const Q = this.room, toX = clampTo(aimX, -Q.l, Q.r), toY = clampTo(aimY, -Q.u, Q.d); spring(this, 'lx', 'lvx', toX, L, dt); spring(this, 'ly', 'lvy', toY, L, dt); spring(this, 'gx', 'gvx', aimX, TILT.eyes, dt); spring(this, 'gy', 'gvy', aimY, TILT.eyes, dt);
      const lx = this.lx, ly = this.ly, l2 = lx * lx + ly * ly;
      const u = 120 / this.px, ax = clampTo((this.vx - px) / dt * u, -6000, 6000) * .35, ay = clampTo((this.vy - py) / dt * u, -6000, 6000) * .35;
      for (const k of KEYS) { this.pv[k] += (SPRING.face.k * (this.pose[k] - this.p[k]) - SPRING.face.c * this.pv[k]) * dt; this.p[k] += this.pv[k] * dt; }
      const A = IDLE.amp, t = this.t, f = this.phase;
      for (let i = 0; i < N; i++) { const a = ANG[i], q = lx * SIN[i] - ly * COS[i]; this.T[i] = radius(i, this.p, f) + TILT.sag * (q + 2 * q * q - l2) + A * (Math.sin(2 * a + 1.3 * t + f) + .7 * Math.sin(3 * a - 1.7 * t)); this.e[i] = this.r[i] - this.T[i]; }
      ringStep(this.e, this.v, SPRING.ring, dt, i => -(ax * SIN[i] - ay * COS[i]));
      for (let i = 0; i < N; i++) this.r[i] = clampTo(this.T[i] + this.e[i], 18, 84);
      for (const d of this.drops) this.dropStep(d, dt);
      this.drops = this.drops.filter(d => !d.gone);
    }
    dropStep(d, dt) {
      d.age += dt; if (d.age < 0) return;
      if (d.home) { const s = SPRING.move, h = d.home, w = Math.sin(this.t * 1.6 + h[0]) * 1.5; d.vx += (s.k * .7 * (h[0] + this.lx * 3 - d.x) - s.c * .8 * d.vx) * dt; d.vy += (s.k * .7 * (h[1] + this.ly * 3 + w - d.y) - s.c * .8 * d.vy) * dt; }
      else if (d.fall) {
        if (d.r < d.to) d.r += 60 * dt;
        d.vy += (d.age > .12 ? 1500 : 200) * dt;
        if (d.y > d.floor) { d.y = d.floor; d.vy = 0; d.wet -= dt / .28; if (d.wet <= 0) d.gone = 1; }
      } else if (d.fly) { const k = (Math.PI / 2 / d.fly) ** 2; d.vx -= k * d.x * dt; d.vy -= k * d.y * dt; }
      else { const k = d.age > d.back ? 150 : 0, c = d.age > d.back ? 3 : 4; d.vx += (-k * d.x - c * d.vx) * dt; d.vy += (-k * d.y - c * d.vy) * dt; }
      d.x += d.vx * dt; d.y += d.vy * dt;
      if (!d.home && !d.fall && (d.fly || d.age > d.back)) { const a = Math.atan2(d.x, -d.y); if (Math.hypot(d.x, d.y) < this.edge(a) + d.r * .1) { d.gone = 1; this.kick(a, d.r * 14, .45); d.joined && d.joined(); } }
    }
    get busy() {
      if (this.queue.length || Math.abs(this.x) + Math.abs(this.y) > .3 || Math.abs(this.s - this.size) > .003 || Math.abs(this.j) > .2 || Math.abs(this.jv) > 2 || Math.abs(aimX - this.gx) + Math.abs(aimY - this.gy) > .03 || Math.abs(this.lvx) + Math.abs(this.lvy) > .05) return true;
      for (const d of this.drops) if (!d.home || Math.abs(d.vx) + Math.abs(d.vy) > 8) return true;
      let sum = 0; for (let i = 0; i < N; i++) sum += Math.abs(this.v[i]); return sum / N > 2.2 || KEYS.some(k => Math.abs(this.pv[k]) > 1);
    }

    /* ---------- painting ---------- */
    mount(slot, side) {
      this.slot = slot; this.px = slot.offsetWidth || 1; this.side = side || this.px * 2.1;
      const c = this.canvas = document.createElement('canvas'), d = Math.min(devicePixelRatio || 1, this.side > 450 ? 2 : 3); c.width = c.height = Math.round(this.side * d); c.style.width = c.style.height = this.side + 'px'; c.style.margin = -this.side / 2 + 'px';
      slot.replaceChildren(c); this.c = c.getContext('2d'); this.d = d; this.colors();
    }
    colors() { const s = getComputedStyle(document.documentElement), g = n => s.getPropertyValue('--' + n).trim(); this.col = {f:g(this.who), lo:g(this.who + '-lo'), ink:g('face'), shine:g('shine'), tongue:g('tongue'), cheek:this.who === 'pink' ? g('pink-lo') : g('pink')}; }
    paint() {
      const c = this.c, u = this.d * this.px / 120, C = this.col, p = this.p, s = this.s, half = this.canvas.width / 2;
      c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, half * 2, half * 2);
      const way = TILT[this.who].way, tx = this.x + this.lx * way, ty = this.y + this.ly * way; this.canvas.style.transform = tx || ty ? `translate(${tx.toFixed(2)}px,${ty.toFixed(2)}px)` : '';
      // below the ground a hop turns into a squash; on the way it stretches along the movement
      const down = Math.max(0, this.j), sq = clampTo(down / 60, 0, .3), k = 120 / this.px, vx = this.vx * k, vy = this.vy * k + this.jv, sp = Math.hypot(vx, vy), st = clampTo(sp / 2600, 0, .3), dx = sp ? vx / sp : 0, dy = sp ? vy / sp : 0;
      const a = (1 + st * dx * dx - st * .5 * dy * dy) * (1 + sq * .8), b = 1.5 * st * dx * dy, e = (1 + st * dy * dy - st * .5 * dx * dx) * (1 - sq);
      const oy = 3 + Math.min(0, this.j) + sq * R * s + p.melt * 15 * s;
      const X = this.X, Y = this.Y; for (let i = 0; i < N; i++) { const x = this.r[i] * SIN[i] * s, y = -this.r[i] * COS[i] * s; X[i] = a * x + b * y; Y[i] = b * x + e * y; }
      c.setTransform(u, 0, 0, u, half, half + oy * u); c.fillStyle = C.f;
      for (const d of this.drops) if (d.age >= 0) this.paintDrop(d);
      trace(c, X, Y); c.fill();
      // the darker belly is cut from the same contour, so no clipping is needed
      const A = 12, B = N - 12; c.beginPath(); c.moveTo(X[A], Y[A]); for (let i = A + 1; i < B; i++) c.quadraticCurveTo(X[i], Y[i], (X[i] + X[i+1]) / 2, (Y[i] + Y[i+1]) / 2); c.lineTo(X[B], Y[B]); c.quadraticCurveTo(0, Math.max(Y[A], Y[B]) + 62 * s * (1 - .35 * p.melt), X[A], Y[A]); c.fillStyle = C.lo; c.fill();
      const lx = clampTo(vx * .006, -6, 6), ly = clampTo(vy * .006, -5, 5); // the face runs slightly ahead of the body
      c.setTransform(u * a * s, u * b * s, u * b * s, u * e * s, half + lx * u, half + (oy + ly) * u); this.paintFace();
    }
    paintDrop(d) {
      const c = this.c, D = Math.hypot(d.x, d.y), ang = Math.atan2(d.x, -d.y), edge = this.edge(ang), size = Math.max(.1, d.r), gap = D - edge - size, max = size * 2.4 + 5;
      const st = clampTo(Math.hypot(d.vx, d.vy) / 900, 0, .5) * clampTo((gap - max) / max, 0, 1), // round while joined, so the neck meets it exactly
        wet = d.wet == null ? 1 : Math.max(0, d.wet), flat = d.fall && d.y > d.floor - 1 ? 1 - wet : 0;
      const r = size;
      c.beginPath(); c.ellipse(d.x, d.y, r * (1 + st) * (flat ? 1 + flat : 1) * Math.sqrt(wet), r * (flat ? 1 - .8 * flat : 1 - st * .4) * Math.sqrt(wet), flat ? 0 : Math.atan2(d.vy, d.vx), 0, TAU); c.fill();
      // the neck: two curves between the drop and the nearest part of the edge, thinner with distance until it snaps
      if (gap > max || D < edge * .8 || flat) return;
      const nx = d.x / D, ny = d.y / D, q = clampTo(1 - Math.max(0, gap) / max, 0, 1), foot = Math.min(.75, r * (.5 + .7 * q) / edge), top = 1.25 * Math.sqrt(q), mid = r * q * q * .7;
      // n runs from the blot to the drop, m across. Both ends leave along the outline, so the join has no corners
      const n1 = D - r * Math.cos(top), m1 = r * Math.sin(top), l1 = Math.max(0, m1 - mid * .6) / Math.max(.4, Math.cos(top)) * .8;
      const at = (n, m) => [nx * n - ny * m, ny * n + nx * m], line = side => { const base = this.edge(ang + side * foot) - 1.5, n0 = base * Math.cos(foot), m0 = base * Math.sin(foot), l0 = clampTo((m0 - mid * .6) / Math.cos(foot), 0, r + gap); return [[n0, m0], [n0 + l0 * Math.sin(foot), m0 - l0 * Math.cos(foot)], [n1 - l1 * Math.sin(top), m1 - l1 * Math.cos(top)], [n1, m1]].map(([n, m]) => at(n, side * m)); };
      const l = line(1), o = line(-1);
      c.beginPath(); c.moveTo(...l[0]); c.bezierCurveTo(...l[1], ...l[2], ...l[3]); c.lineTo(d.x, d.y); c.lineTo(...o[3]); c.bezierCurveTo(...o[2], ...o[1], ...o[0]); c.lineTo(0, 0); c.closePath(); c.fill();
    }
    paintFace() {
      const c = this.c, p = this.p, C = this.col, r = p.er; c.lineCap = 'round';
      c.strokeStyle = C.shine; c.lineWidth = 5.5; c.beginPath(); c.moveTo(-38, -8 + 14 * p.melt); c.quadraticCurveTo(-34, -20 + 14 * p.melt, -25, -27 + 14 * p.melt); c.stroke();
      if (p.blush > .02) { c.globalAlpha = clampTo(p.blush, 0, 1); c.fillStyle = C.cheek; for (const m of [-1, 1]) { c.beginPath(); c.ellipse(m * (p.gap + r + 4), Math.max(p.ey + r * .9, p.my), 6, 4, 0, 0, TAU); c.fill(); } c.globalAlpha = 1; }
      const lid = clampTo(p.lid, 0, 1.15);
      for (const m of [-1, 1]) {
        const x = m * p.gap;
        if (lid > .22) { c.fillStyle = C.shine; c.beginPath(); c.ellipse(x, p.ey, r, r * lid, 0, 0, TAU); c.fill(); c.fillStyle = C.ink; c.beginPath(); c.ellipse(x + r * (.2 + TILT.gaze * this.gx), p.ey + r * TILT.gaze * this.gy * Math.min(1, lid), r * .55, r * .55 * Math.min(1, lid), 0, 0, TAU); c.fill(); }
        else { const up = r * 1.5 * (1 - lid / .22); c.strokeStyle = C.ink; c.lineWidth = r * .46; c.beginPath(); c.moveTo(x - r, p.ey + up * .3); c.quadraticCurveTo(x, p.ey - up, x + r, p.ey + up * .3); c.stroke(); }
      }
      const w = p.mw, o = Math.max(0, p.open), y = p.my, sag = lerp(6, 3, clampTo(o / 15, 0, 1)) * Math.min(1, w / 7);
      c.strokeStyle = c.fillStyle = C.ink; c.lineWidth = 2.8;
      if (o > .6) { c.beginPath(); c.moveTo(-w, y); c.quadraticCurveTo(0, y + sag, w, y); c.quadraticCurveTo(w * .85, y + 5 + o, 0, y + 5 + o); c.quadraticCurveTo(-w * .85, y + 5 + o, -w, y); c.fill(); }
      c.beginPath(); c.moveTo(-w, y); c.quadraticCurveTo(0, y + sag * 1.6, w, y); c.stroke();
      if (o > 7) { c.fillStyle = C.tongue; c.beginPath(); c.ellipse(0, y + 2.5 + o * .8, w * .48, o * .17, 0, 0, TAU); c.fill(); }
    }
  }

  /* ---------- the big button: the same ring, laid along a rounded box ---------- */
  class Skin {
    constructor(btn) {
      this.btn = btn; const w = this.w = btn.offsetWidth, h = this.h = btn.offsetHeight, pad = this.pad = 14, d = Math.min(devicePixelRatio || 1, 3);
      const c = this.canvas = document.createElement('canvas'); c.className = 'skin'; c.width = (w + pad * 2) * d; c.height = (h + pad * 2) * d; c.style.cssText = `width:${w + pad * 2}px;height:${h + pad * 2}px;left:${-pad}px;top:${-pad}px`; this.c = c.getContext('2d'); this.d = d;
      const s = getComputedStyle(btn), rad = n => s[`border${n}Radius`].split(' ').map(parseFloat), pts = [];
      // corners in order, each an elliptical arc; straight sides get a point every 9 px
      const corner = (n, cx, cy, from) => { const [rx, ry = rx] = rad(n), y0 = Math.min(ry, h / 2); for (let i = 0; i <= 6; i++) { const a = from + i / 6 * Math.PI / 2; pts.push([cx + (cx ? -rx : rx) + rx * Math.cos(a), cy + (cy ? -y0 : y0) + y0 * Math.sin(a), Math.cos(a), Math.sin(a)]); } };
      const side = (n) => { const A = pts[pts.length - 1], B = pts.next, len = Math.hypot(B[0] - A[0], B[1] - A[1]), m = Math.floor(len / 9); for (let i = 1; i < m; i++) pts.push([lerp(A[0], B[0], i / m), lerp(A[1], B[1], i / m), n[0], n[1]]); };
      const R1 = rad('TopRight'), R2 = rad('BottomLeft');
      corner('TopLeft', 0, 0, Math.PI); pts.next = [w - R1[0], 0]; side([0, -1]); corner('TopRight', w, 0, -Math.PI / 2); corner('BottomRight', w, h, 0); pts.next = [R2[0], h]; side([0, 1]); corner('BottomLeft', 0, h, Math.PI / 2);
      this.b = pts; const n = pts.length; this.e = new Float64Array(n); this.v = new Float64Array(n); this.X = new Float64Array(n); this.Y = new Float64Array(n); this.p = this.pv = 0; this.f = new Float64Array(n);
      const g = v => s.getPropertyValue(v).trim(); this.col = {face:g('--btn-face'), lip:g('--btn-lip'), ring:g('--btn-ring')}; const px = v => parseFloat(g(v)) || 0; this.wall = px('--btn-wall'); this.lipH = px('--btn-low'); this.rim = btn.matches('.btn.p') && !btn.closest('.work');
      btn.prepend(c); btn.classList.add('liquid'); this.label = [...btn.childNodes].filter(x => x !== c);
    }
    press(x, y) { this.down = 1; let sum = 0; this.b.forEach((b, i) => sum += this.f[i] = bell(Math.hypot(b[0] - x, b[1] - y), 52)); sum /= this.b.length; this.b.forEach((b, i) => { this.f[i] = -3600 * (this.f[i] - sum) + 700; }); }
    release() { if (this.down) { this.down = 0; this.v.forEach((_, i) => this.v[i] -= this.f[i] * .02); } }
    step(dt) { spring(this, 'p', 'pv', this.down ? 1 : 0, SPRING.press, dt); ringStep(this.e, this.v, SPRING.skin, dt, i => this.down ? this.f[i] : 0); }
    get busy() { let m = 0; for (let i = 0; i < this.e.length; i++) m = Math.max(m, Math.abs(this.e[i]) + Math.abs(this.v[i]) * .02); return this.down || m > .15 || Math.abs(this.p) > .02; }
    paint() {
      const c = this.c, lip = this.lipH * (1 - .75 * clampTo(this.p, 0, 1.2)), drop = 4 * this.p; c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, this.canvas.width, this.canvas.height); c.setTransform(this.d, 0, 0, this.d, this.pad * this.d, this.pad * this.d);
      const wall = this.wall, layer = (top, bottom, color, inside = 0) => { this.b.forEach((b, i) => { const e = clampTo(this.e[i], -12, 12); this.X[i] = b[0] + b[2] * (e - inside); this.Y[i] = b[1] + b[3] * (e - inside) + (b[3] < 0 ? -b[3] * (drop + top) : -b[3] * bottom); }); trace(c, this.X, this.Y); c.fillStyle = color; c.fill(); };
      if (wall) layer(0, 0, this.col.ring); layer(0, 0, this.col.lip, wall); layer(0, lip, this.col.face, wall); if (this.rim && !this.btn.closest('.good,.bad,.idk')) { c.globalAlpha = .38; layer(0, lip, '#fff'); c.globalAlpha = 1; layer(4, lip, this.col.face); }
    }
    end() { this.canvas.remove(); this.btn.classList.remove('liquid'); }
  }

  /* ---------- one clock for everything on screen ---------- */
  const cast = {}, stills = new Map(); let live = [], skin = null, raf = 0, last = 0, acc = 0; const cost = [], gaps = [];
  const seen = new IntersectionObserver(list => { list.forEach(e => { e.target.dataset.seen = e.isIntersecting ? 1 : ''; }); wake(); });
  const wake = () => { if (!raf && !document.hidden) { last = 0; held = zero = null; /* after a pause the phone is held in a new way */ raf = requestAnimationFrame(tick); } };
  const tick = now => {
    raf = 0; const t0 = performance.now(), dt = last ? Math.min(.05, (now - last) / 1000) : 1 / 120; if (last) { gaps.push(now - last); if (gaps.length > 240) gaps.shift(); } last = now;
    acc += dt * rate; const n = Math.floor(acc / STEP); acc -= n * STEP;
    const shown = live.filter(b => b.slot.dataset.seen); let worked = 0;
    if (!still) for (let i = 0; i < n; i++) { pull(STEP); for (const b of shown) b.step(STEP); }
    for (const b of shown) { const busy = !still && b.busy; if (busy || b.hot || (!still && now - b.drawn >= 1000 / IDLE.fps - 2)) { b.paint(); b.drawn = now; b.hot = 0; worked = 1; } }
    if (skin) { for (let i = 0; i < n; i++) skin.step(STEP); skin.paint(); worked = 1; if (!skin.busy) { skin.end(); skin = null; } }
    if (worked) { cost.push(performance.now() - t0); if (cost.length > 240) cost.shift(); }
    if ((shown.length && !still) || skin) raf = requestAnimationFrame(tick); else last = 0;
  };
  addEventListener('resize', () => { live.forEach(b => { if (b.slot.offsetWidth !== b.px) { b.mount(b.slot); b.hot = 1; } room(b, b.slot.closest('.phone')); }); wake(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) { cancelAnimationFrame(raf); raf = 0; } else wake(); }); // stops in the background, goes on from the same shape

  const poseOf = s => s.dataset.left ? day(+s.dataset.left, s.dataset.out) : POSE[s.dataset.mood || ''];
  const joyful = s => s.dataset.mood === 'good' || s.dataset.left === '0';
  // tilt never takes a character into the edge of the screen, a text or the button: free space on each side, as a share of the full tilt
  const room = (b, phone) => {
    const r = b.slot.getBoundingClientRect(), p = phone.getBoundingClientRect(), drops = b.drops.some(d => d.home), side = r.width * (drops ? .76 : .48), x = r.left + r.width / 2, y = r.top + r.height / 2;
    const free = {l:x - side - p.left, r:p.right - x - side, u:y - side - p.top, d:p.bottom - y - r.height * .5};
    phone.querySelectorAll('h1,.num.out,.late1,.mid0 .t,.btn.p,.bub').forEach(e => { const q = e.getBoundingClientRect(); if (e.closest('.dock') || q.right < x - side || q.left > x + side) return; if (q.top > y) free.d = Math.min(free.d, q.top - y - r.height * .5); else if (q.bottom < y) free.u = Math.min(free.u, y - side - q.bottom); });
    const full = TILT[b.who].way + (TILT.sag * 2 + (drops ? 3 : 0)) * b.px / 120; b.room = {}; for (const k in free) b.room[k] = clampTo((free[k] - 2) / full, 0, 1);
  };
  const rectIn = (el, box) => { const a = el.getBoundingClientRect(), b = box.getBoundingClientRect(); return {x:a.left - b.left + a.width / 2, y:a.top - b.top + a.height / 2}; };

  return {
    SPRING, IDLE, TILT, POSE, day,
    // how the phone is held, degrees as in DeviceOrientationEvent: beta 0 flat, 90 upright; gamma to the right. The first sample is the zero
    hold(beta, gamma) { if (still || beta == null) return; const b = beta * Math.PI / 180, g = gamma * Math.PI / 180; held = [Math.cos(b) * Math.sin(g), Math.sin(b), -Math.cos(b) * Math.cos(g)]; if (!zero) { zero = [...held]; grav = [...held]; anchor = [...held]; calmFor = 0; } },
    get held() { return !!held; }, letGo() { held = zero = null; },
    get rate() { return rate; }, set rate(v) { rate = v; },
    get still() { return still; }, set still(v) { still = v; live.forEach(b => { b.size = 1; b.set(poseOf(b.slot)); b.satellites(joyful(b.slot)); b.settle(); b.level(); }); held = zero = null; wake(); },
    stats() { const s = [...cost].sort((a, b) => a - b), g = [...gaps].sort((a, b) => a - b), at = (l, q) => l.length ? l[Math.min(l.length - 1, Math.floor(l.length * q))] : 0; return {avg:s.reduce((a, b) => a + b, 0) / (s.length || 1), p95:at(s, .95), max:at(s, 1), fps:g.length ? 1000 / at(g, .5) : 0}; },
    reset() { cost.length = gaps.length = 0; },
    recolor() { live.forEach(b => { b.colors(); b.hot = 1; }); stills.forEach(b => { b.colors(); b.paint(); }); wake(); },
    // remember where everyone is on the old screen, before it goes away
    leave(phone) { live.forEach(b => { const p = rectIn(b.slot, phone); b.was = {x:p.x + b.x, y:p.y + b.y, px:b.px}; }); if (skin && skin.btn.matches('.btn')) { const c = skin.canvas, a = c.getBoundingClientRect(), b = phone.getBoundingClientRect(); skin.ghost = {c, x:a.left - b.left, y:a.top - b.top}; } const g = skin && skin.ghost; skin = null; return g; },
    // put the characters into the slots of the new screen. A character that was already on screen flows there from where it is
    enter(phone, plan = () => {}) {
      share = phone.querySelector('.ask,.res') ? TILT.ask : 1; seen.disconnect(); const slots = [...phone.querySelectorAll('.char')], next = [];
      for (const s of slots) {
        const who = s.dataset.who, old = live.find(b => b.who === who), b = old || new Body(who), before = old && b.canvas, pose = b.pose; cast[who] = b; s.dataset.seen = 1;
        const big = +s.dataset.from || 1, w = s.offsetWidth; b.mount(s, +s.dataset.side || Math.min(440, Math.max(w * 2.1, w * big * 1.3))); b.set(poseOf(s)); b.drawn = 0; b.fresh = !old;
        if (old && !still) { const p = rectIn(s, phone), k = b.was.px / b.px; b.queue = []; b.x = b.was.x - p.x; b.y = b.was.y - p.y; b.s *= k; b.sv *= k; b.size = 1; b.s = Math.min(b.s, b.side / b.px * .8); b.drops.forEach(d => { d.x *= k; d.y *= k; d.vx *= k; d.vy *= k; d.r *= k; d.joined = null; if (d.fly) { d.fly = 0; d.back = 0; d.age = Math.max(0, d.age); } }); }
        else { b.size = 1; if (!old || still) b.settle(); }
        b.satellites(joyful(s)); if (still || b.fresh) b.settle();
        if (still && (!old || JSON.stringify(pose) !== JSON.stringify(b.pose))) { // Reduce Motion: only what changed fades over
          b.canvas.animate([{opacity:0}, {opacity:1}], {duration:200}); if (before) { s.append(before); before.animate([{opacity:1}, {opacity:0}], {duration:200, fill:'forwards'}).finished.then(() => before.remove(), () => {}); }
        }
        room(b, phone); next.push(b); seen.observe(s);
      }
      live = next; if (!still) plan(cast); wake();
    },
    // gallery: one still picture per slot, only while it is near the viewport
    gallery(root) { const io = new IntersectionObserver(l => l.forEach(e => { const s = e.target; if (!e.isIntersecting) { stills.delete(s); return s.replaceChildren(); } const b = new Body(s.dataset.who); b.mount(s); b.set(poseOf(s)); b.satellites(joyful(s)); b.settle(); b.paint(); stills.set(s, b); }), {rootMargin:'200px'}); root.querySelectorAll('.char').forEach(s => io.observe(s)); },
    poke(slot, x, y) { const b = live.find(b => b.slot === slot); if (!b || still) return; const r = slot.getBoundingClientRect(), a = Math.atan2(x - r.left - r.width / 2, -(y - r.top - r.height / 2)); b.kick(a, -330, .6); b.hop(-60); const back = b.pose; if (back.lid > .5) { b.pose = {...back, lid:.45}; b.at(.16, () => { if (b.pose.lid === .45) b.pose = back; }); } wake(); },
    press(btn, x, y) { if (still) return; if (skin && skin.btn !== btn) { skin.end(); skin = null; } const r = btn.getBoundingClientRect(); if (!skin) skin = new Skin(btn); skin.press(x - r.left, y - r.top); wake(); },
    release() { skin && skin.release(); }
  };
})();
