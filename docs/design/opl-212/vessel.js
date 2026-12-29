/* ---------- OPL-212: the bar of a lesson. One rule: the length of the ink is the share of the words, the empty glass is what is left.
   The tilt moves the surface and the edge, never the amount: the area of the ink on the picture is the same at any tilt ---------- */
const P212 = [T('1. The list of lessons','1. Список параграфов'), T('2. The lesson','2. Экран параграфа'), T('3. Waiting for the AI','3. Ожидание ИИ'), T('4. Edge cases of the bar','4. Полоса: крайние случаи')];
let V212 = +q.get('bar') || 3; // 3: the chosen bar. 1 and 2: the first and the second round, kept only to compare
const TANK = {
  h:[22, 30],                    // height of the tube, pt: in the list, on the lesson screen
  deep:.74,                      // depth of still ink while words are left, share of the height. The air above it lets the surface move. All words covered: 1, no air at all
  gap:.5,                        // while words are left, at least this much empty glass at the right end, share of the height
  edge:.055,                     // the thin line between the two inks, share of the height at its middle; it thins out to nothing at both ends
  bubble:[{r:.22, y:.38, k:15, c:5.2}, {r:.12, y:.3, k:8, c:3.6}], // a full tube keeps two air bubbles, always inside the ink. r: radius, y: depth, shares of the height; k, c: how lazily they float to the higher end
  far:.5,                        // the tilt at which the bubbles reach the end
  rise:.18,                      // how much deeper the ink gets at the lower end, share of the height
  front:{ahead:1.5, back:.35, bulge:.6, inner:.45}, // how far the edge leans when it runs forward and when it runs back, share of the height; how round it is at rest. inner: the edge between the two inks leans less
  lean:{k:46, c:5.4},            // the ink follows the tilt, goes a little too far and comes to rest in about 1.5 seconds
  wave:{k:120, c:9, by:.03},     // the second, shorter wave: by: share of the speed of the first one
  flow:{k:60, c:14},             // the length when the number of words changes, the same as Springs.trail
  quiet:140                      // while the page scrolls and this many ms after, the ink stands
};
let scrolled = 0; document.addEventListener('scroll', () => scrolled = performance.now(), true);
const area = p => { let s = 0; for (let i = 0, n = p.length; i < n; i++) { const a = p[i], b = p[(i + 1) % n]; s += a[0] * b[1] - b[0] * a[1]; } return Math.abs(s) / 2; };
class Vessel {
  constructor(el, was) {
    this.el = el; this.kind = +(el.closest('[data-bar]')?.dataset.bar ?? V212); this.key = el.dataset.key; const big = +el.matches('.big'), c = Lv.parse(el), all = sum(c) || 1;
    this.H = TANK.h[big]; el.replaceChildren(); el.style.height = this.H + 'px'; this.w = el.offsetWidth; this.cv = Flow.canvas(el, this.w, this.H, 2);
    // s: covered, l: learned, shares of the words. full, whole: 1 when all are covered, all are learned; they go there smoothly
    this.goal = {s:begun(c) / all, l:c[0] / all, full:+(begun(c) === all), whole:+(c[0] === all)}; Object.assign(this, this.goal, {a:0, va:0, b:0, vb:0, p0:0, vp0:0, p1:0, vp1:0}); for (const k in this.goal) this['v' + k] = 0; Object.assign(this, was); this.recolor();
  }
  recolor() { const g = n => Flow.color(this.el, n); this.c = {glass:g('line'), hollow:g('hollow'), air:g('air'), gloss:g('gloss'), low:g('ink-started'), top:g('ink-learned')}; }
  keep() { return Object.fromEntries(['a', 'b', 'p0', 'p1', ...Object.keys(this.goal)].flatMap(k => [[k, this[k]], ['v' + k, this['v' + k]]])); }
  settle() { Object.assign(this, this.goal, {a:0, va:0, b:0, vb:0, p0:0, vp0:0, p1:0, vp1:0}); for (const k in this.goal) this['v' + k] = 0; }
  step(dt) {
    if (performance.now() - scrolled < TANK.quiet) return;
    Flow.spring(this, 'a', 'va', Ink.aim, TANK.lean, dt); Flow.spring(this, 'b', 'vb', -this.va * TANK.wave.by, TANK.wave, dt); TANK.bubble.forEach((o, i) => Flow.spring(this, 'p' + i, 'vp' + i, this.high, o, dt));
    for (const k in this.goal) Flow.spring(this, k, 'v' + k, this.goal[k], TANK.flow, dt); if (!Ink.aim && !this.busy) this.settle();
  }
  // where the bubbles float: 0 their place at rest, -1 and 1 the ends. Air goes up, against the pull
  get high() { return Math.min(1, Math.max(-1, -Ink.aim / TANK.far)); }
  get busy() { return Ink.restless || Math.abs(this.a - Ink.aim) + Math.abs(this.va) * .1 + Math.abs(this.b) + Math.abs(this.vb) * .1 > .003 || this.kind === 3 && this.full > .001 && TANK.bubble.some((o, i) => Math.abs(this['p' + i] - this.high) + Math.abs(this['vp' + i]) > .004) || Object.keys(this.goal).some(k => Math.abs(this[k] - this.goal[k]) + Math.abs(this['v' + k]) > .0004); }
  // the body of ink up to the length L. to: the length of all the ink, one surface for both inks. Returns the outline and the edge alone
  body(L, to, a, b, shut, lean = 1) {
    a = Math.min(1.12, Math.max(-1.12, a)); const {H, w} = this, r = H / 2, F = TANK.front, soft = Math.min(1, to / (3 * H)), cap = x => { const d = Math.min(x, w - x); return d >= r ? 0 : r - Math.sqrt(Math.max(0, r * r - (r - d) ** 2)); };
    const f = this.kind === 1 ? 0 : Math.min(1, Math.max(0, this.full)), deep = x => H * Math.min(.985 + .015 * f, Math.max(.2, TANK.deep + (1 - TANK.deep) * f + (1 - f) * soft * (TANK.rise * a * (2 * x / to - 1) + b * Math.cos(2 * Math.PI * x / to))));
    // near the end of the tube the edge never touches the glass: some words are still left
    const reach = shut ? 0 : Math.min((a > 0 ? F.ahead : F.back) * H, L * .7, (w - L) * .8) * lean, side = s => L + reach * a * (.5 - s) + Math.min(F.bulge * H, L * .5) * (.2 - (2 * s - 1) ** 4), head = shut ? w : side(1), d = deep(head), edge = [], up = [], low = [];
    const put = (x, y) => { x = Math.min(w, Math.max(0, x)); const c = cap(x); return [x, Math.min(H - c, Math.max(c, y))]; };
    if (!shut) for (let i = 16; i >= 0; i--) { const s = i / 16; edge.push(put(Math.min(w - H * .14 * (1 - f), side(s)), H - s * d)); }
    for (let x = 0; x < head; x += x < r || shut && x > w - r - 1 ? .5 : 2) up.push(put(x, H - deep(x)));
    if (shut) up.push([w, r]); for (let x = shut ? w : Math.max(0, side(0)); x > 0; x -= x <= r + 1 || shut && x > w - r ? .5 : 2) low.push(put(x, H)); low.push([0, r]);
    return {all:up.concat(edge, low), edge, deep, d};
  }
  // the same amount of ink as at rest: what the lean has added or taken goes into the length
  ink(L, to) { const {a, b, w} = this; if (L > w - .5) return this.body(w, w, a, b, 1); const rest = area(this.body(L, to, 0, 0).all); let x = L, p, was, slope = this.H * TANK.deep; for (let i = 0; i < 8; i++) { p = this.body(x, to, a, b); const off = rest - area(p.all); if (Math.abs(off) < rest * .004) break; if (was && Math.abs(x - was.x) > .01) slope = Math.max(this.H * .3, (was.off - off) / (x - was.x)); was = {x, off}; x += off / slope; } return p; }
  paint() {
    const {cv, c, w, H, s, l} = this, x = cv.x, r = H / 2, poly = p => { x.beginPath(); p.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); }, least = H * .9, old = this.kind === 1, part = (a, b, t) => a + (b - a) * Math.min(1, Math.max(0, t));
    const now = this.kind === 3, K = now ? 0 : H * .9, most = Math.min(w - H * TANK.gap, Math.max(least, s * w)), L = s <= .0005 ? 0 : old ? s > .9995 ? w : most : part(most, w, this.full);
    const M = l < .0005 ? 0 : old ? l > s - .0005 ? L : Math.min(L - H * .6, Math.max(least, l * w)) : this.goal.l === this.goal.s && !this.goal.whole ? L + K : part(Math.min(L - H * .6, Math.max(least, l * w)), L + K, this.whole);
    cv.clear(); x.beginPath(); x.roundRect(1, 1, w - 2, H - 2, r - 1); x.fillStyle = c.hollow; x.fill();
    if (L) {
      const all = this.ink(L, L), two = M && M < (old ? L : L + K / 2 - (now ? .5 : 0)); this.shape = all; poly(all.all); x.closePath(); x.fillStyle = two || !M ? c.low : c.top;
      if (two && this.kind === 2) {
        const a = Math.min(1.12, Math.max(-1.12, this.a)), F = TANK.front, d = all.deep(M), run = Math.min((a > 0 ? F.ahead : F.back) * H, M * .7, Math.max(0, w - M) * .8) * F.inner * a, n = Math.hypot(run, d), ux = d / n, uy = run / n, my = H - d / 2;
        const g = x.createLinearGradient(M - ux * K / 2, my - uy * K / 2, M + ux * K / 2, my + uy * K / 2); g.addColorStop(0, c.top); g.addColorStop(1, c.low); x.fillStyle = g;
      }
      x.fill();
      if (two && old) { const m = this.body(M, L, this.a, this.b, 0, TANK.front.inner); poly(m.all); x.closePath(); x.fillStyle = c.top; x.fill(); poly(m.edge); x.strokeStyle = c.hollow; x.lineWidth = 2; x.stroke(); }
      if (two && now) { // the colour changes at once, along a round edge that leans; on it a line as thin as a hair, thickest in the middle
        const m = this.body(M, L, this.a, this.b, 0, TANK.front.inner), n = m.edge.length - 1, t = m.edge.map((_, i) => H * TANK.edge / 2 * Math.sqrt(Math.sin(Math.PI * i / n)));
        x.save(); x.clip(); poly(m.all); x.closePath(); x.fillStyle = c.top; x.fill(); poly([...m.edge.map(([a, b], i) => [a + t[i], b]), ...m.edge.map(([a, b], i) => [a - t[i], b]).reverse()]); x.closePath(); x.fillStyle = c.hollow; x.fill(); x.restore();
      }
      let clear = 1; const air = [];
      if (now && this.full > .01) { // the air bubbles: at rest in the middle of the longer ink, never on the border
        const home = !two ? L / 2 : M > w / 2 ? M / 2 : (M + w) / 2;
        const apart = H * .42; TANK.bubble.forEach((o, i) => { const p = Math.min(1, Math.max(-1, this['p' + i])), h = home + i * apart, end = (p < 0 ? r : w - r - apart) + i * apart;
          air.push([Math.max(h + (end - h) * Math.abs(p), i ? air[0][0] + apart : r), H * o.y, H * o.r * Math.min(1, this.full)]); }); // the big one pushes the small one, they never overlap
        clear = Math.min(1, Math.max(0, (Math.min(...air.map(o => o[0])) - r * 1.05 - 26) / H)); // the highlight on the glass gives way to a bubble
      }
      if (L > H * 2.4) { x.globalAlpha = clear; const a = r * 1.05, b = a + Math.min(26, (two ? M : L) * .3), y = q => H - Math.min(H * .94, all.deep(q)) + H * .2; x.strokeStyle = c.gloss; x.lineWidth = H * .13; x.lineCap = 'round'; x.beginPath(); x.moveTo(a, y(a)); x.lineTo(b, y(b)); x.stroke(); x.globalAlpha = 1; }
      for (const [X, Y, R] of air) { if (R < .5) continue; const skin = Math.min(H * .05, R * .4); // a thin skin, light inside
        x.beginPath(); x.arc(X, Y, R, 0, 2 * Math.PI); x.fillStyle = c.gloss; x.fill(); x.beginPath(); x.arc(X, Y, R - skin / 2, 0, 2 * Math.PI); x.strokeStyle = c.air; x.lineWidth = skin; x.stroke();
        if (R > H * .15) { x.beginPath(); x.arc(X - R * .3, Y - R * .3, R * .24, 0, 2 * Math.PI); x.fillStyle = '#fff'; x.fill(); }
      }
    }
    x.globalAlpha = old ? 1 : 1 - Math.min(1, Math.max(0, this.full)); /* a full tube is all ink: its outline would look like a gap */ x.beginPath(); x.roundRect(1, 1, w - 2, H - 2, r - 1); x.strokeStyle = c.glass; x.lineWidth = 1.5; x.stroke(); x.globalAlpha = 1;
  }
}

/* ---------- the words under the bar: the same in the list and on the lesson screen ---------- */
const dot = k => `<i class="ikd ${k}" aria-hidden="true"></i>`;
const say212 = c => { const all = sum(c), s = begun(c), l = c[0], every = s === all; return !s || l === all ? (l ? dot('top') : '') + progress(c)
  : `<span class="nb212">${dot('low')}${T('Covered','Прошли')}</span> ${every ? T('all','все') : `${s} ${T('of','из')}`}\u00a0${all}` + (l ? `, <span class="nb212">${dot('top')}${T('learned','выучили')}</span> ${l}` : ''); };
const lvCard212 = c => `<section class="lvc" aria-label="${T('Levels of words','Уровни слов')}">${trail(c, 'big')}<p class="hl say212">${say212(c)}</p><ul class="lvs" role="list">${ORDER.map((l, i) => `<li class="${c[i] ? '' : 'nil'}">${Lv.mark(l)}<b>${c[i]}</b><span>${LEVEL[l]}</span></li>`).join('')}</ul></section>`;

/* ---------- screens ---------- */
const ST212 = {zero:[0,0,0,34], early:[0,9,37,74], part:[20,31,34,35], near:[20,40,58,2], all:[52,40,28,0], done:[15,0,0,0]};
const NEAR = T('Lesson 3. The weather, part one','Урок 3. Погода, часть первая');
const LES212 = [['zero',L5140],['early',L4],['part',L30],['near',NEAR],['all',L2],['done',L1]], SN212 = {zero:T('Not started','Не начат'), early:T('46 of 120','46 из 120'), part:T('Some learned','Часть выучена'), near:T('118 of 120','118 из 120'), all:T('All covered','Пройдены все'), done:T('All learned','Выучен весь')};
const card212 = k => lcard(LES212.find(x => x[0] === k)[1], ST212[k], k === 'zero' ? wn(34) : k === 'part' ? tx(2) : '', 'lb-' + k), list212 = body => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body});
const les212 = (k, c = ST212[k], name = LES212.find(x => x[0] === k)[1], o = {}) => () => goto210(l4('', {name, all:sum(c), c, fix:0, texts:0, ex:'ex', rest:k === 'done', ...o}), {lessons:'lb'});
add(P212[0],'lb',T('Six lessons, six states','Шесть параграфов, шесть состояний'), () => list212(LES212.map(x => card212(x[0])).join('')));
add(P212[0],'lb-many',T('Twelve lessons','Двенадцать параграфов'), () => list212(Array.from({length:12}, (_, i) => lcard(T(`Lesson ${12 - i}`,`Урок ${12 - i}`), [[0,0,0,28],[0,2,9,30],[0,9,37,74],[3,8,20,9],[8,12,10,14],[20,31,34,35],[14,9,3,0],[52,40,28,0],[31,6,0,0],[36,4,0,0],[41,0,0,0],[15,0,0,0]][i], '', i < 1 ? 'lb-zero' : i > 9 ? 'lb-done' : 'lb-part')).join('')));
for (const [k] of LES212) add(P212[1],'lb-' + k,SN212[k], les212(k));
add(P212[2],'lb-wait',T('The ink of the waiting bar feels the tilt too','Чернила в полосе ожидания тоже чувствуют наклон'), () => S.find(s => s.id === 'reading').f());
const EDGE212 = [[T('Lesson 8. One word of 120','Урок 8. Одно слово из 120'),[0,0,1,119]], [T('Lesson 7. One word of 120 is left','Урок 7. Осталось одно слово из 120'),[90,20,9,1]], [T('Lesson 6. One of 120 is learned','Урок 6. Выучено одно из 120'),[1,40,79,0]], [T('Lesson 5. All but one of 120 learned','Урок 5. Выучены все, кроме одного'),[119,1,0,0]], [T('Lesson 4. Three words','Урок 4. Три слова'),[1,0,1,1]], [T('Lesson 3. 1250 words','Урок 3. 1250 слов'),[310,240,200,500]]];
add(P212[3],'lbx',T('One word started, one left, three words, 1250 words','Начато одно слово, осталось одно, три слова, 1250 слов'), () => list212(EDGE212.map(([n, c]) => lcard(n, c, '', 'lb-part')).join('')));
add(P212[3],'lbx-names',T('80 characters, 40 without a space, right to left','80 символов, 40 без пробела, справа налево'), () => list212([[ru ? phraseRu80 : phrase80En,ST212.part],[ru ? wordRu40 : word40En,ST212.early],['الدرس الثالث. الطقس',ST212.all]].map(([n, c]) => lcard(n, c, tx(12), 'lb-part')).join('')));
add(P212[3],'lbx-big',T('The lesson: 1250 words','Параграф: 1250 слов'), les212('part', [310,240,200,500], T('The whole textbook','Весь учебник')));

/* ---------- the page "before and after", the panel beside the phone, the tilt by hand ---------- */
const NV212 = [, T('First version','Первый вариант'), T('Second version','Второй вариант'), T('Now','Сейчас')];
let st212 = 'all';
const withV = (v, f) => { const was = V212; V212 = v; try { return f(); } finally { V212 = was; } };
const slide = () => `<label class="sl212"><span>${T('Tilt','Наклон')}</span><input type="range" min="-40" max="40" value="0" step="1" data-lean aria-label="${T('Tilt of the phone, degrees','Наклон телефона, градусы')}"></label><button data-sway>${T('Rock the phone','Покачать')}</button>`;
const box = () => `<div class="tb212" data-box>${mouse || tilt === 'no' ? slide() : ''}${mouse ? '' : `<button class="go212" data-tilt></button>`}</div>`;
const box212 = () => { const b = document.querySelector('.cmp [data-box]'); if (b) { b.outerHTML = box(); tiltButton(); } };
const pair212 = (html, vs = [2,3]) => `<div class="row212">${vs.map(v => `<div class="cell"><h3>${NV212[v]}</h3><div class="phone cut212" data-bar="${v}">${withV(v, html)}</div></div>`).join('')}</div>`;
const cells212 = () => pair212(() => lvCard(ST212[st212]));
const compare212 = () => `<main class="cmp"><h1>${T('The bar of a lesson: bubbles and a thin line','Полоса параграфа: пузырьки и тонкая линия')}</h1><p>${T('Tilt and compare. The ink moves, its amount does not change.','Наклоняйте и сравнивайте. Чернила двигаются, но их количество не меняется.')}</p>
  <div class="bar212">${box()}</div>
  <h2>${T('1. A full bar is alive','1. Полная полоса живая')}</h2><p>${T('Two air bubbles stay in a full bar. They float to the higher end. The ink is still full to the brim.','В полной полосе остались два пузырька. Они всплывают к верхнему концу. Чернила по-прежнему до краёв.')}</p>${['all','done'].map(k => pair212(() => card212(k))).join('')}
  <h2>${T('2. A thin line between the inks','2. Тонкая линия между чернилами')}</h2><p>${T('The inks meet at a clear edge again. The line is thinner and fades at both ends.','Граница снова чёткая. Линия тоньше, чем в первом варианте, и сходит на нет к концам.')}</p>${pair212(() => card212('part'), [1,2,3])}${pair212(() => lcard(L4, [66,12,8,34], '', 'lb-part'), [1,2,3])}
  <h2>${T('3. On the lesson screen','3. На экране параграфа')}</h2><div class="bar212 st212"><div class="ch212" role="group" aria-label="${T('State of the lesson','Состояние параграфа')}">${LES212.map(([k]) => `<button data-st="${k}" aria-pressed="${k === st212}">${SN212[k]}</button>`).join('')}</div></div><div data-cells>${cells212()}</div>
  <h2>${T('Try it in the app','Попробовать в приложении')}</h2><div class="op212"><a href="${url({view:'one', screen:'lb', bar:''})}">${T('The list of lessons','Список параграфов')}</a><a href="${url({view:'one', screen:'lb-part', bar:''})}">${T('The lesson','Экран параграфа')}</a></div>
  <h2>${T('Waiting for the AI','Ожидание ИИ')}</h2><p>${T('The approved bar. New: it feels the tilt.','Утверждённая полоса. Новое: она чувствует наклон.')}</p><div class="row212"><div class="cell"><div class="phone cut212 w212"><p class="t">${T('Finding words in 4 photos','Ищем слова на 4 фото')}</p>${waitBar(T('Finding words','Ищем слова'),'gap6')}</div></div></div></main>`;
const start212 = () => { const r = document.querySelector('.cmp'); if (!r) return; r.querySelectorAll('.trail').forEach((e, i) => e.dataset.key = 'cmp' + i); r.querySelectorAll('.char').length && Ink.gallery(r); Flow.enter(r); };
const inside212 = () => `<h2>${T('The bar of a lesson','Полоса параграфа')}</h2><p>${T('Open a lesson and go back. The phone is live.','Открывайте параграфы и возвращайтесь к списку. Телефон живой.')}</p>${`<div class="tb212">${slide()}</div>`}
  <h3>${T('The bar','Полоса')}</h3><div class="seg121" role="group" aria-label="${T('The bar','Полоса')}">${[3,2,1].map(v => `<button data-barv="${v}" aria-pressed="${V212 === v}">${NV212[v]}</button>`).join('')}</div>
  ${listB(T('State','Состояние'), [['lb',T('List','Список')], ...LES212.map(([k]) => ['lb-' + k, SN212[k]]), ['lb-wait',T('Waiting','Ожидание')]])}
  ${listB(T('Edge cases','Крайние случаи'), [['lbx',T('1 of 120, 3, 1250 words','1 из 120, 3, 1250 слов')],['lbx-names',T('Long names','Длинные названия')],['lb-many',T('12 lessons','12 параграфов')],['lbx-big',T('A lesson of 1250','Параграф на 1250')]])}`;
const leanTo = x => () => { if (!Ink.held) level(); Ink.hold(HOLD, x); document.querySelectorAll('[data-lean]').forEach(e => e.value = x); root.style.setProperty('--lean', x / 10 + 'deg'); };
document.addEventListener('input', e => { if (e.target.matches('[data-lean]')) { ++run; leanTo(+e.target.value)(); } }, true);
document.addEventListener('click', e => {
  const v = e.target.closest('[data-barv]'), s = e.target.closest('[data-st]'), w = e.target.closest('[data-sway]'); if (!v && !s && !w) return; e.stopImmediatePropagation();
  if (w) return void script([leanTo(0), 200, leanTo(28), 1300, leanTo(-28), 1400, leanTo(0), 1600]);
  if (v) { V212 = +v.dataset.barv; Flow.leave(); return nav({screen:one.id, bar:v.dataset.barv === '3' ? '' : v.dataset.barv}, {step:0, script:1, cut:1}); }
  st212 = s.dataset.st; document.querySelectorAll('[data-st]').forEach(b => b.setAttribute('aria-pressed', b === s)); Flow.leave(); document.querySelector('[data-cells]').innerHTML = cells212(); start212();
}, true);
