/* ---------- OPL-212: the bar of a lesson. One rule for all variants: the length of the ink is the share of the words, the empty glass is what is left.
   The tilt moves the surface and the edge, never the amount: the area of the ink on the picture is the same at any tilt ---------- */
const P212 = [T('1. The list of lessons','1. Список параграфов'), T('2. The lesson','2. Экран параграфа'), T('3. Waiting for the AI','3. Ожидание ИИ'), T('4. Edge cases of the bar','4. Полоса: крайние случаи')];
let V212 = +(q.get('bar') || 1); if (!V212 && !q.get('screen')) V212 = 1; // 0: as in the app today, 1: one ink, 2: two inks, 3: ten drops
const TANK = {
  h:[22, 30], drop:[25, 34],     // height of the tube and of a drop, pt: in the list, on the lesson screen
  deep:.74,                      // depth of still ink, share of the height. The air above it lets the surface move
  rise:.18,                      // how much deeper the ink gets at the lower end, share of the height
  front:{ahead:1.5, back:.35, bulge:.6, inner:.45}, // how far the edge leans when it runs forward and when it runs back, share of the height; how round it is at rest. inner: the edge between the two inks leans less
  lean:{k:46, c:5.4},            // the ink follows the tilt, goes a little too far and comes to rest in about 1.5 seconds
  wave:{k:120, c:9, by:.03},     // the second, shorter wave: by: share of the speed of the first one
  flow:{k:60, c:14},             // the length when the number of words changes, the same as Springs.trail
  turn:.62, nod:.42,             // drops: how far the surface turns, radians; how far the tip leans, share of the height
  quiet:140                      // while the page scrolls and this many ms after, the ink stands
};
let scrolled = 0; document.addEventListener('scroll', () => scrolled = performance.now(), true);
const area = p => { let s = 0; for (let i = 0, n = p.length; i < n; i++) { const a = p[i], b = p[(i + 1) % n]; s += a[0] * b[1] - b[0] * a[1]; } return Math.abs(s) / 2; };
class Vessel {
  constructor(el, was) {
    this.el = el; this.kind = +(el.closest('[data-bar]')?.dataset.bar ?? V212); this.key = el.dataset.key; const big = +el.matches('.big'), c = Lv.parse(el), all = sum(c) || 1;
    this.H = (this.kind === 3 ? TANK.drop : TANK.h)[big]; el.replaceChildren(); el.style.height = this.H + 'px'; this.w = el.offsetWidth; this.cv = Flow.canvas(el, this.w, this.H, 2);
    this.goal = {s:begun(c) / all, l:c[0] / all}; Object.assign(this, {...this.goal, vs:0, vl:0, a:0, va:0, b:0, vb:0}, was); this.recolor();
  }
  recolor() { const g = n => Flow.color(this.el, n), one = this.kind === 1; this.c = {glass:g('line'), hollow:g('hollow'), gloss:g('gloss'), low:g(one ? 'spark' : 'ink-started'), top:g(one ? 'spark' : 'ink-learned')}; }
  keep() { const {s, l, vs, vl, a, va, b, vb} = this; return {s, l, vs, vl, a, va, b, vb}; }
  settle() { Object.assign(this, this.goal, {vs:0, vl:0, a:0, va:0, b:0, vb:0}); }
  step(dt) {
    if (performance.now() - scrolled < TANK.quiet) return;
    Flow.spring(this, 'a', 'va', Ink.aim, TANK.lean, dt); Flow.spring(this, 'b', 'vb', -this.va * TANK.wave.by, TANK.wave, dt);
    Flow.spring(this, 's', 'vs', this.goal.s, TANK.flow, dt); Flow.spring(this, 'l', 'vl', this.goal.l, TANK.flow, dt); if (!Ink.aim && !this.busy) this.settle();
  }
  get busy() { return Ink.restless || Math.abs(this.a - Ink.aim) + Math.abs(this.va) * .1 + Math.abs(this.b) + Math.abs(this.vb) * .1 > .003 || Math.abs(this.s - this.goal.s) + Math.abs(this.l - this.goal.l) + Math.abs(this.vs) + Math.abs(this.vl) > .0004; }
  // the body of ink up to the length L. to: the length of all the ink, one surface for both inks. Returns the outline and the edge alone
  body(L, to, a, b, shut, lean = 1) {
    a = Math.min(1.12, Math.max(-1.12, a)); const {H, w} = this, r = H / 2, F = TANK.front, soft = Math.min(1, to / (3 * H)), cap = x => { const d = Math.min(x, w - x); return d >= r ? 0 : r - Math.sqrt(Math.max(0, r * r - (r - d) ** 2)); };
    const deep = x => H * Math.min(.985, Math.max(.2, TANK.deep + soft * (TANK.rise * a * (2 * x / to - 1) + b * Math.cos(2 * Math.PI * x / to))));
    // near the end of the tube the edge never touches the glass: some words are still left
    const reach = shut ? 0 : Math.min((a > 0 ? F.ahead : F.back) * H, L * .7, (w - L) * .8) * lean, side = s => L + reach * a * (.5 - s) + Math.min(F.bulge * H, L * .5) * (.2 - (2 * s - 1) ** 4), head = shut ? w : side(1), d = deep(head), edge = [], up = [], low = [];
    const put = (x, y) => { x = Math.min(w, Math.max(0, x)); const c = cap(x); return [x, Math.min(H - c, Math.max(c, y))]; };
    if (!shut) for (let i = 16; i >= 0; i--) { const s = i / 16; edge.push(put(Math.min(w - H * .14, side(s)), H - s * d)); }
    for (let x = 0; x < head; x += x < r || shut && x > w - r - 1 ? .5 : 2) up.push(put(x, H - deep(x)));
    if (shut) up.push([w, r]); for (let x = shut ? w : Math.max(0, side(0)); x > 0; x -= x <= r + 1 || shut && x > w - r ? .5 : 2) low.push(put(x, H)); low.push([0, r]);
    return {all:up.concat(edge, low), edge, deep, d};
  }
  // the same amount of ink as at rest: what the lean has added or taken goes into the length
  ink(L, to) { const {a, b, w} = this; if (L > w - .5) return this.body(w, w, a, b, 1); const rest = area(this.body(L, to, 0, 0).all); let x = L, p, was, slope = this.H * TANK.deep; for (let i = 0; i < 8; i++) { p = this.body(x, to, a, b); const off = rest - area(p.all); if (Math.abs(off) < rest * .004) break; if (was && Math.abs(x - was.x) > .01) slope = Math.max(this.H * .3, (was.off - off) / (x - was.x)); was = {x, off}; x += off / slope; } return p; }
  paint() {
    if (this.kind === 3) return this.drops();
    const {cv, c, w, H, s, l} = this, x = cv.x, r = H / 2, poly = p => { x.beginPath(); p.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); }, least = H * .9;
    const L = s > .9995 ? w : s > .0005 ? Math.min(w - H * .5, Math.max(least, s * w)) : 0, M = this.kind === 1 || l < .0005 ? 0 : l > s - .0005 ? L : Math.min(L - H * .6, Math.max(least, l * w));
    cv.clear(); x.beginPath(); x.roundRect(1, 1, w - 2, H - 2, r - 1); x.fillStyle = c.hollow; x.fill();
    if (L) {
      const all = this.ink(L, L); this.shape = all; poly(all.all); x.closePath(); x.fillStyle = M === L ? c.top : c.low; x.fill();
      if (M && M < L) { const m = this.body(M, L, this.a, this.b, 0, TANK.front.inner); /* its middle stays where the share is: here the length is read, not the area */ poly(m.all); x.closePath(); x.fillStyle = c.top; x.fill(); poly(m.edge); x.strokeStyle = c.hollow; x.lineWidth = 2; x.stroke(); }
      if (L > H * 2.4) { const a = r * 1.05, b = a + Math.min(26, (M && M < L ? M : L) * .3), y = q => H - all.deep(q) + H * .2; x.strokeStyle = c.gloss; x.lineWidth = H * .13; x.lineCap = 'round'; x.beginPath(); x.moveTo(a, y(a)); x.lineTo(b, y(b)); x.stroke(); }
    }
    x.beginPath(); x.roundRect(1, 1, w - 2, H - 2, r - 1); x.strokeStyle = c.glass; x.lineWidth = 1.5; x.stroke();
  }
  /* ten drops, each is a tenth of the words. The shape is the mark "Started" */
  drops() {
    const {cv, c, w, H, s, l} = this, x = cv.x, k = Math.min(H / 21.5, (w / 10 - 3) / 14.8), P = [], turn = this.a * TANK.turn, nx = Math.sin(turn), ny = Math.cos(turn);
    for (let i = 0; i < 48; i++) { const t = i / 48 * Math.PI * 2, d = t > Math.PI ? t - Math.PI * 2 : t, R = 7.4 + 5.6 * Math.exp(-((d / .34) ** 2)); const y = k * 7.4 + k * R * Math.cos(t); P.push([k * R * Math.sin(t) + this.a * TANK.nod * y * y / H, H - 1 - y]); }
    const poly = p => { x.beginPath(); p.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); x.closePath(); }, whole = area(P), at = p => p[0] * nx + p[1] * ny;
    const cut = q => P.flatMap((p, i) => { const o = P[(i + 1) % 48], a = at(p) - q, b = at(o) - q, l = a >= 0 ? [p] : []; if (a * b < 0) l.push([p[0] + (o[0] - p[0]) * a / (a - b), p[1] + (o[1] - p[1]) * a / (a - b)]); return l; });
    const fill = f => { let lo = -H, hi = H * 2; for (let i = 0; i < 18; i++) { const m = (lo + hi) / 2; area(cut(m)) > f * whole ? lo = m : hi = m; } return cut(lo); };
    const part = (v, i) => { const f = Math.min(1, Math.max(0, v * 10 - i)); return f > .001 ? Math.min(i === 9 && v < .9995 ? .85 : 1, Math.max(f, .2)) : 0; }, once = {}, get = f => once[f.toFixed(4)] ??= fill(f);
    cv.clear(); x.lineJoin = 'round'; for (let i = 0; i < 10; i++) { const a = part(s, i), b = Math.min(a, part(l, i)); x.save(); x.translate((i + .5) * w / 10, 0); poly(P); x.fillStyle = c.hollow; x.fill(); if (a) { poly(get(a)); x.fillStyle = c.low; x.fill(); } if (b) { poly(get(b)); x.fillStyle = c.top; x.fill(); } poly(P); x.strokeStyle = c.glass; x.lineWidth = 1.5; x.stroke(); x.restore(); }
  }
}

/* ---------- the words under the bar: the same in the list and on the lesson screen ---------- */
const dot = k => V212 === 1 ? '' : `<i class="ikd ${k}" aria-hidden="true"></i>`;
const say212 = c => { const all = sum(c), s = begun(c), l = c[0], every = s === all; return !s || l === all ? (l ? dot('top') : '') + progress(c)
  : `<span class="nb212">${dot('low')}${T('Covered','Прошли')}</span> ${every ? T('all','все') : `${s} ${T('of','из')}`}\u00a0${all}` + (l ? `, <span class="nb212">${dot('top')}${T('learned','выучили')}</span> ${l}` : ''); };
const lvCard212 = c => `<section class="lvc" aria-label="${T('Levels of words','Уровни слов')}">${trail(c, 'big')}<p class="hl say212">${say212(c)}</p><ul class="lvs" role="list">${ORDER.map((l, i) => `<li class="${c[i] ? '' : 'nil'}">${Lv.mark(l)}<b>${c[i]}</b><span>${LEVEL[l]}</span></li>`).join('')}</ul></section>`;

/* ---------- screens ---------- */
const ST212 = {zero:[0,0,0,34], early:[0,9,37,74], part:[20,31,34,35], all:[52,40,28,0], done:[15,0,0,0]};
const LES212 = [['zero',L5140],['early',L4],['part',L30],['all',L2],['done',L1]], SN212 = {zero:T('Not started','Не начат'), early:T('46 of 120','46 из 120'), part:T('Some learned','Часть выучена'), all:T('All covered','Пройдены все'), done:T('All learned','Выучен весь')};
const card212 = k => lcard(LES212.find(x => x[0] === k)[1], ST212[k], k === 'zero' ? wn(34) : k === 'part' ? tx(2) : '', 'lb-' + k), list212 = body => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body});
const les212 = (k, c = ST212[k], name = LES212.find(x => x[0] === k)[1], o = {}) => () => goto210(l4('', {name, all:sum(c), c, fix:0, texts:0, ex:'ex', rest:k === 'done', ...o}), {lessons:'lb'});
add(P212[0],'lb',T('Five lessons, five states','Пять параграфов, пять состояний'), () => list212(LES212.map(x => card212(x[0])).join('')));
add(P212[0],'lb-many',T('Twelve lessons','Двенадцать параграфов'), () => list212(Array.from({length:12}, (_, i) => lcard(T(`Lesson ${12 - i}`,`Урок ${12 - i}`), [[0,0,0,28],[0,2,9,30],[0,9,37,74],[3,8,20,9],[8,12,10,14],[20,31,34,35],[14,9,3,0],[52,40,28,0],[31,6,0,0],[36,4,0,0],[41,0,0,0],[15,0,0,0]][i], '', i < 1 ? 'lb-zero' : i > 9 ? 'lb-done' : 'lb-part')).join('')));
for (const [k] of LES212) add(P212[1],'lb-' + k,SN212[k], les212(k));
add(P212[2],'lb-wait',T('The ink of the waiting bar feels the tilt too','Чернила в полосе ожидания тоже чувствуют наклон'), () => S.find(s => s.id === 'reading').f());
const EDGE212 = [[T('Lesson 8. One word of 120','Урок 8. Одно слово из 120'),[0,0,1,119]], [T('Lesson 7. One word of 120 is left','Урок 7. Осталось одно слово из 120'),[90,20,9,1]], [T('Lesson 6. One of 120 is learned','Урок 6. Выучено одно из 120'),[1,40,79,0]], [T('Lesson 5. Three words','Урок 5. Три слова'),[1,0,1,1]], [T('Lesson 4. 1250 words','Урок 4. 1250 слов'),[310,240,200,500]]];
add(P212[3],'lbx',T('One word started, one left, three words, 1250 words','Начато одно слово, осталось одно, три слова, 1250 слов'), () => list212(EDGE212.map(([n, c]) => lcard(n, c, '', 'lb-part')).join('')));
add(P212[3],'lbx-names',T('80 characters, 40 without a space, right to left','80 символов, 40 без пробела, справа налево'), () => list212([[ru ? phraseRu80 : phrase80En,ST212.part],[ru ? wordRu40 : word40En,ST212.early],['الدرس الثالث. الطقس',ST212.all]].map(([n, c]) => lcard(n, c, tx(12), 'lb-part')).join('')));
add(P212[3],'lbx-big',T('The lesson: 1250 words','Параграф: 1250 слов'), les212('part', [310,240,200,500], T('The whole textbook','Весь учебник')));

/* ---------- the page with all variants side by side, the panel beside the phone, the tilt by hand ---------- */
const NV212 = [T('As it is now','Как сейчас'), T('One ink','Одни чернила'), T('Two inks','Двое чернил'), T('Ten drops','Десять капель')];
const ABOUT = [T('The length is the words, the depth is their level','Длина — слова, глубина — их уровень'), T('How much is covered. What is learned is only in the text','Сколько пройдено. Выученное видно только в тексте'), T('Covered, learned and left are seen at once','Сразу видно, что пройдено, выучено и осталось'), T('A drop is a tenth of the words. Lively, but busy in a long list','Капля — десятая часть слов. Живо, но в длинном списке пестрит')];
let st212 = 'early';
const withV = (v, f) => { const was = V212; V212 = v; try { return f(); } finally { V212 = was; } };
const slide = () => `<label class="sl212"><span>${T('Tilt','Наклон')}</span><input type="range" min="-40" max="40" value="0" step="1" data-lean aria-label="${T('Tilt of the phone, degrees','Наклон телефона, градусы')}"></label><button data-sway>${T('Rock it','Покачать')}</button>`;
const box = () => `<div class="tb212" data-box>${mouse || tilt === 'no' ? slide() : ''}${mouse ? '' : `<button class="go212" data-tilt></button>`}</div>`;
const box212 = () => { const b = document.querySelector('.cmp [data-box]'); if (b) { b.outerHTML = box(); tiltButton(); } };
const cells212 = () => { const cell = (v, html, more = '') => `<div class="cell"><h3>${v ? v + '. ' : ''}${NV212[v]}${v === 2 ? ` <em>${T('recommended','советую')}</em>` : ''}</h3>${more}<div class="phone cut212" data-bar="${v}">${withV(v, () => html())}</div></div>`;
  return `<h2>${T('In the list of lessons','В списке параграфов')}</h2><div class="row212">${[0,1,2,3].map(v => cell(v, () => card212(st212), `<p class="ab212">${ABOUT[v]}</p>`)).join('')}</div>
    <h2>${T('On the lesson screen','На экране параграфа')}</h2><div class="row212">${[0,1,2,3].map(v => cell(v, () => lvCard(ST212[st212]))).join('')}</div>`; };
const compare212 = () => `<main class="cmp"><h1>${T('The bar of a lesson: three variants','Полоса параграфа: три варианта')}</h1><p>${T('The ink moves with the phone, its amount does not change. Choose a state and tilt.','Чернила двигаются от наклона, но их количество не меняется. Выберите состояние и наклоняйте.')}</p>
  <div class="bar212">${box()}<div class="ch212" role="group" aria-label="${T('State of the lesson','Состояние параграфа')}">${LES212.map(([k]) => `<button data-st="${k}" aria-pressed="${k === st212}">${SN212[k]}</button>`).join('')}</div></div>
  <div data-cells>${cells212()}</div>
  <h2>${T('Try it in the app','Попробовать в приложении')}</h2><div class="op212">${[1,2,3].map(v => `<a href="${url({view:'one', screen:'lb', bar:v})}">${v}. ${NV212[v]}</a>`).join('')}<a href="${url({view:'one', screen:'lb', bar:'0'})}">${T('As it is now','Как сейчас')}</a></div>
  <h2>${T('Waiting for the AI','Ожидание ИИ')}</h2><p>${T('The approved bar. New: it feels the tilt.','Утверждённая полоса. Новое: она чувствует наклон.')}</p><div class="row212"><div class="cell"><div class="phone cut212 w212"><p class="t">${T('Finding words in 4 photos','Ищем слова на 4 фото')}</p>${waitBar(T('Finding words','Ищем слова'),'gap6')}</div></div></div></main>`;
const start212 = () => { const r = document.querySelector('.cmp'); if (!r) return; r.querySelectorAll('.trail').forEach((e, i) => e.dataset.key = 'cmp' + i); r.querySelectorAll('.char').length && Ink.gallery(r); r.querySelectorAll('[data-bar="0"] .trail').forEach(e => Lv.draw(e, Lv.parse(e))); Flow.enter(r); };
const inside212 = () => `<h2>${T('The bar of a lesson','Полоса параграфа')}</h2><p>${T('Open a lesson and go back. The phone is live.','Открывайте параграфы и возвращайтесь к списку. Телефон живой.')}</p>${`<div class="tb212">${slide()}</div>`}
  <h3>${T('Variant','Вариант')}</h3><div class="seg121" role="group" aria-label="${T('Variant','Вариант')}">${[1,2,3,0].map(v => `<button data-barv="${v}" aria-pressed="${V212 === v}">${v ? `${v}. ${NV212[v]}` : T('As it is now','Как сейчас')}</button>`).join('')}</div>
  ${listB(T('State','Состояние'), [['lb',T('List','Список')], ...LES212.map(([k]) => ['lb-' + k, SN212[k]]), ['lb-wait',T('Waiting','Ожидание')]])}
  ${listB(T('Edge cases','Крайние случаи'), [['lbx',T('1 of 120, 3, 1250 words','1 из 120, 3, 1250 слов')],['lbx-names',T('Long names','Длинные названия')],['lb-many',T('12 lessons','12 параграфов')],['lbx-big',T('A lesson of 1250','Параграф на 1250')]])}`;
const leanTo = x => () => { if (!Ink.held) level(); Ink.hold(HOLD, x); document.querySelectorAll('[data-lean]').forEach(e => e.value = x); root.style.setProperty('--lean', x / 10 + 'deg'); };
document.addEventListener('input', e => { if (e.target.matches('[data-lean]')) { ++run; leanTo(+e.target.value)(); } }, true);
document.addEventListener('click', e => {
  const v = e.target.closest('[data-barv]'), s = e.target.closest('[data-st]'), w = e.target.closest('[data-sway]'); if (!v && !s && !w) return; e.stopImmediatePropagation();
  if (w) return void script([leanTo(0), 200, leanTo(28), 1300, leanTo(-28), 1400, leanTo(0), 1600]);
  if (v) { V212 = +v.dataset.barv; Flow.leave(); return nav({screen:one.id, bar:v.dataset.barv}, {step:0, script:1, cut:1}); }
  st212 = s.dataset.st; document.querySelectorAll('[data-st]').forEach(b => b.setAttribute('aria-pressed', b === s)); Flow.leave(); document.querySelector('[data-cells]').innerHTML = cells212(); start212();
}, true);
