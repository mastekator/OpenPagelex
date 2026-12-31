/* OPL-140. A word grows like ink: a dry outline, a drop, a blot with eyes, a happy blot. A lesson is ink in a glass tube: the more is remembered, the deeper it stands.
   Everything here is drawn from numbers, no pictures: Flutter repeats it with one Path per level and one CustomPainter for the tube. */
const LEVEL = [T('New','Новое'), T('Started','Начато'), T('Growing','Крепнет'), T('Learned','Выучено')], LEVELIS = T('. Level: ','. Уровень: ');
const MEANS = [T('Not shown yet','Ещё не показывали'), T('You have met it','Уже встречалось'), T('You recall it on different days','Вспоминаете в разные дни'), T('You remember it after a week’s break','Помните после недели перерыва')];
const Lv = (() => {
  const TAU = Math.PI * 2, N = 48, clamp = (v, a, b) => Math.min(b, Math.max(a, v)), bell = (d, w) => Math.exp(-((d / w) ** 2)), n2 = v => v.toFixed(2);
  // One shape per level in a 32 x 32 box, any two flow into each other. r: radius, tip: the point of a drop, ray: eight soft rays, y: centre, ink: 0 outline .. 1 full, eye: open eyes, joy: laughing face
  const K = [{r:7.4, tip:5.6, ray:0, y:19, ink:0, eye:0, joy:0}, {r:7.4, tip:5.6, ray:0, y:19, ink:1, eye:0, joy:0}, {r:11, tip:1.4, ray:0, y:17, ink:1, eye:1, joy:0}, {r:12.6, tip:0, ray:1.9, y:16, ink:1, eye:0, joy:1}];
  const at = t => { const i = clamp(Math.floor(t), 0, 2), k = t - i, o = {}; for (const n in K[0]) o[n] = K[i][n] + (K[i + 1][n] - K[i][n]) * k; return o; };
  const ring = (p, size = 1) => { const P = []; for (let i = 0; i < N; i++) { const a = i / N * TAU, d = a > Math.PI ? a - TAU : a, r = (p.r + p.tip * bell(d, .34) + p.ray * Math.cos(8 * a) + .3 * Math.sin(2 * a + 1)) * size; P.push([16 + r * Math.sin(a), p.y - r * Math.cos(a)]); }
    const m = (a, b) => n2((a[0] + b[0]) / 2) + ' ' + n2((a[1] + b[1]) / 2); return 'M' + m(P[N - 1], P[0]) + P.map((q, i) => `Q${n2(q[0])} ${n2(q[1])} ${m(q, P[(i + 1) % N])}`).join('') + 'Z'; };
  const art = t => { const p = at(t), ink = clamp(p.ink, 0, 1.1), y = p.y, e = clamp(p.eye, 0, 1), j = clamp(p.joy, 0, 1);
    return (ink < .98 ? `<path class="dry" d="${ring(p)}" opacity="${n2(1 - Math.max(0, ink))}"/>` : '') + (ink > .02 ? `<path class="ink" d="${ring(p, Math.sqrt(ink))}"/>` : '')
      + (e > .05 ? `<g opacity="${n2(e)}"><g class="eye"><circle cx="12.3" cy="${n2(y - 1.6)}" r="3"/><circle cx="19.7" cy="${n2(y - 1.6)}" r="3"/></g><g class="pup"><circle cx="12.9" cy="${n2(y - 1.2)}" r="1.7"/><circle cx="20.3" cy="${n2(y - 1.2)}" r="1.7"/></g><path class="lip" d="M13.6 ${n2(y + 4.2)}q2.4 1.9 4.8 0"/></g>` : '')
      + (j > .05 ? `<g opacity="${n2(j)}"><path class="lip" d="M9.2 ${n2(y - 1.4)}q2.4-3.6 4.8 0M18 ${n2(y - 1.4)}q2.4-3.6 4.8 0"/><path class="pup" d="M11.4 ${n2(y + 2.2)}q4.6 1.5 9.2 0q-.6 5.6-4.6 5.6t-4.6-5.6z"/></g>` : ''); };
  const mark = (l, c = '') => `<svg class="lm ${c}" viewBox="0 0 32 32" aria-hidden="true" data-lv="${l}">${art(l)}</svg>`;
  /* the tube. counts: learned, growing, started, new. The ink lies at the bottom like in the waiting tube; the depth is the level, the length is the number of words */
  const DEEP = [1, .62, .3], SOFT = .3; // depth of the ink, share of the height; half of the slope between two depths, share of the height
  const draw = (el, c) => {
    const w = el.offsetWidth, H = el.offsetHeight, all = c.reduce((a, b) => a + b, 0) || 1, r = H / 2, end = x => { const d = Math.min(x, w - x); return d >= r ? 0 : r - Math.sqrt(Math.max(0, r * r - (r - d) ** 2)); };
    let x = 0; const edge = c.slice(0, 3).map(n => x += n / all * w), last = Math.max(edge[2], edge[2] ? H * .9 : 0), full = last > w - .5, up = [], low = [];
    const step = (q, a) => 1 / (1 + Math.exp(-(q - a) / (H * SOFT / 2.2)));
    // a level with no words has no step of its own; the ends of the ink are round
    const deep = q => { let d = c[0] > .01 ? DEEP[0] : c[1] > .01 ? DEEP[1] : DEEP[2]; const to = [c[1] > .01 ? DEEP[1] : DEEP[2], DEEP[2]]; if (c[0] > .01 && (c[1] > .01 || c[2] > .01)) d += (to[0] - d) * step(q, edge[0]); if (c[2] > .01 && c[1] > .01) d += (DEEP[2] - DEEP[1]) * step(q, edge[1]); return d * H; };
    for (let q = 0; q <= last; q += q < r || q > last - r - 1 ? .5 : 1) { const e = end(q), h = deep(q), n = Math.min(h / 2, r), g = full ? 0 : last - q < n ? n - Math.sqrt(Math.max(0, n * n - (n - last + q) ** 2)) : 0; up.push([q, clamp(H - h + g, e, H - e)]); low.unshift([q, Math.max(H - h + g, H - Math.max(e, g))]); }
    const d = up.length > 1 && last > 0 ? 'M' + up.concat(low).map(p => n2(p[0]) + ' ' + n2(p[1])).join('L') + 'Z' : '', shine = c[0] > .01 && edge[0] > H * 1.3;
    el.innerHTML = `<svg width="${w}" height="${H}" viewBox="0 0 ${w} ${H}" aria-hidden="true">${d ? `<path class="ink" d="${d}"/>` : ''}<rect class="glass" x="1" y="1" width="${w - 2}" height="${H - 2}" rx="${r - 1}"/>${shine ? `<path class="gl" d="M${r} ${n2(H * .3)}H${n2(Math.max(r + 1, edge[0] - r * .9))}"/>` : ''}</svg>`;
  };
  const parse = el => el.dataset.trail.split(',').map(Number), trail = el => V212 || draw(el, parse(el));
  return {art, mark, draw, parse, trail, at, SPRING:{k:180, c:11}, FLOW:{k:60, c:14}};
})();
const wn = n => T(`${n}\u00a0${n === 1 ? 'word' : 'words'}`, `${n}\u00a0${plural(n,'слово','слова','слов')}`), sum = c => c.reduce((a, b) => a + b, 0);
const begun = c => c[0] + c[1] + c[2];
// the same line for the lesson list, all five cases
const progress = c => { const [l,,, n] = c, all = sum(c), s = begun(c); return !s ? T('Not started yet','Ещё не начинали') : l === all ? T('All words learned','Все слова выучены') : !n && l ? T(`Learned ${l} of ${all}`,`Выучили ${l} из ${all}`) : l ? T(`Started ${s}, learned ${l} of ${all}`,`Начали ${s}, выучили ${l} из ${all}`) : T(`Started ${s} of ${all}`,`Начали ${s} из ${all}`); };
const SMALL = [2,6,5,4], MID = [7,20,15,78], ZERO = [0,0,0,120], EARLY = [0,4,17,99], BEGUN = [0,64,56,0], MOST = [60,48,12,0], DONE = [120,0,0,0];
// which word has which level: the first words of the lesson were started first, their levels are mixed. Only for the picture
const levelAt = (i, c) => { const s = begun(c); if (i >= s) return 0; const by = [5,7,11,13].find(v => s % v) || 1, j = (i * by + 2) % s; return j < c[0] ? 3 : j < c[0] + c[1] ? 2 : 1; };
const trail = (c, k = '') => `<span class="trail ${k}" data-trail="${c}"${k ? ` data-key="big${sum(c)}"` : ''}></span>`;

/* ---------- part 1: levels and the progress of a lesson ---------- */
const P1 = T('Part 1. Levels and the progress of a lesson','Часть 1. Уровни и прогресс параграфа'), P2 = T('Part 2. Exercises in batches','Часть 2. Упражнения порциями'), P3 = T('Part 3. Words to fix','Часть 3. Доработка'), PARTS140 = [P1, P2, P3];
const L5140 = T('Lesson 5. Visiting friends','Урок 5. В гостях');
const aiMark = c => `<p class="tagline ai165 ${c||''}">${I('talk')}${T('Made by AI','Собрал ИИ')}</p>`; // OPL-165: a lesson the AI made
const lcard = (name, c, rest, to, ai) => `<button class="les lc"${go(to)}><span class="g"><span class="hl" dir="auto">${name}</span>${ai ? aiMark().replace(/p(?=[ >])/g, 'span') : ''}${trail(c)}<span class="sub">${V212 ? say212(c) : progress(c)}${rest ? (V212 && c[0] && c[0] < sum(c) ? '<br>' : ' · ') + rest : ''}</span></span>${c[0] === sum(c) ? Lv.mark(3, 'mid') : ''}${I('r')}</button>`;
const tx = n => T(`${n}\u00a0${n === 1 ? 'text' : 'texts'}`, `${n}\u00a0${plural(n,'текст','текста','текстов')}`);
const lessonCards = () => lcard(L5140, [0,0,0,34], wn(34), 'l4-zero') + lcard(L4, MID, '', 'l4') + lcard(L3, SMALL, tx(2), 'lesson') + lcard(L2, [9,8,6,0], '', 'l4-most') + lcard(L1, [15,0,0,0], `${wn(15)}, ${tx(1)}`, 'l4-done');
const ORDER = [3,2,1,0]; // the same order as in the tube
const lvCard = c => { if (V212 && c[0] !== sum(c)) return lvCard212(c); const all = sum(c), learned = c[0] === all; return `<section class="lvc ${learned ? 'whole1' : ''}" aria-label="${T('Levels of words','Уровни слов')}">${learned ? `<div class="wn">${blob('blot','good','')}</div><div class="g">` : ''}${trail(c, 'big')}
  ${learned ? `<p class="t">${T('All words learned','Все слова выучены')}</p><p class="sub">${T('They will still come back for review now and then.','Изредка они ещё будут возвращаться на повторение.')}</p></div>` : (begun(c) ? '' : `<p class="hl">${T('Not started yet','Ещё не начинали')}</p>`) + `<ul class="lvs" role="list">${ORDER.map((l, i) => `<li class="${c[i] ? '' : 'nil'}">${Lv.mark(l)}<b>${c[i]}</b><span>${LEVEL[l]}</span></li>`).join('')}</ul>`}</section>`; };
const lessonTop = o => `${o.c ? lvCard(o.c) : ''}<div class="row2">${o.rest ? B('off',T('Review','Повторять')) : B('p',T('Review 14','Повторять 14'),o.go || 'lq-q')}${B('s',T('Exercises','Упражнения'),o.ex || 'exercises')}</div>${o.fix ? fixRow(o.fix) : ''}`;
const VOC = [['stasiun',{RU:'вокзал',EN:'station'}],['tiket pulang pergi',{RU:'билет туда и обратно',EN:'return ticket'}],['jembatan',{RU:'мост',EN:'bridge'}],['belok kiri',{RU:'повернуть налево',EN:'to turn left'}],['peta',{RU:'карта',EN:'map'}],['tersesat',{RU:'заблудиться',EN:'to get lost'}],['koper',{RU:'чемодан',EN:'suitcase'}],['menyeberang',{RU:'переходить улицу',EN:'to cross the street'}],['perahu',{RU:'лодка',EN:'boat'}],['jauh',{RU:'далеко',EN:'far'}],['berhenti',{RU:'останавливаться',EN:'to stop'}],['lampu merah',{RU:'красный свет',EN:'red light'}],['kereta malam',{RU:'ночной поезд',EN:'night train'}],['sepeda',{RU:'велосипед',EN:'bicycle'}],['gunung',{RU:'гора',EN:'mountain'}],['pelabuhan',{RU:'порт',EN:'harbour'}],['antre',{RU:'стоять в очереди',EN:'to queue'}],['bensin',{RU:'бензин',EN:'petrol'}],['pagi-pagi',{RU:'рано утром',EN:'early in the morning'}],['jalan setapak',{RU:'тропинка',EN:'path'}],['menunggu',{RU:'ждать',EN:'to wait'}],['bertanya',{RU:'спрашивать',EN:'to ask'}],['lurus',{RU:'прямо',EN:'straight ahead'}],['penumpang',{RU:'пассажир',EN:'passenger'}]];
const VOC120 = Array.from({length:120}, (_, i) => VOC[i % VOC.length]), LN = () => L3 === L30 ? L4 : L3, edge = () => L3 !== L30;
const l4 = (over, o = {}) => { const d = {name:LN(), all:120, c:MID, fix:{n:3}, ex:'ex', ...o}; return edge() ? lesson(over, d) : withW(VOC120, () => lesson(over, d))(); };
add(P1,'l4',T('A lesson of 120 words','Параграф на 120 слов'), () => l4());
add(P1,'l4-zero',T('Not started','Ещё не начинали'), () => l4('', {name:L5140, all:34, c:[0,0,0,34], fix:0, texts:0, ex:'ex-new'}));
add(P1,'l4-early',T('The first days: 21 words started, none learned','Первые дни: начали 21 слово, выученных нет'), () => l4('', {c:EARLY, fix:0}));
add(P1,'l4-begun',T('All words started, none learned','Начали все, выученных нет'), () => l4('', {c:BEGUN, fix:0}));
add(P1,'l4-most',T('60 of 120 learned','Выучили 60 из 120'), () => l4('', {c:MOST, fix:0}));
add(P1,'l4-done',T('All words learned','Все слова выучены'), () => l4('', {name:L1, all:15, c:[15,0,0,0], fix:0, rest:1, texts:1, ex:'ex-all'}));
add(P1,'l4-empty',T('No words in the lesson','В параграфе нет слов'), () => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L5140, body:empty(T('There are no words here','Здесь пока нет слов'),T('Add a word to review it.','Добавьте слово, чтобы его повторять.')), foot:B('p',T('Add from a photo','Добавить по фото'),'photos','cam')+B('q',T('Add a word','Добавить слово'),'word-edit','plus')}));
// the word: its level, three directions, what holds it back. d: levels of Recognize, Recall, Listen
const DIRS = [T('Recognize','Узнавание'), T('Recall','Вспоминание'), T('Listen','На\u00a0слух')], quo = s => T(s, `«${s}»`);
const listOf = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + T(' and ',' и ') + a[a.length - 1];
const wordLevel = (o = {}) => { const d = o.d || [3,2,2], on = d.filter(Boolean), l = on.length ? Math.min(...on) : 0, weak = d.map((x, i) => x === l ? quo(DIRS[i]) : '').filter(Boolean), odd = on.length > 1 && Math.max(...on) > l;
  return `<section class="wl" aria-label="${T('Level of the word','Уровень слова')}"><div class="wlh">${Lv.mark(l, 'xl')}<p><b class="t">${LEVEL[l]}</b><span class="sub">${MEANS[l]}</span></p></div><ul class="wls" role="list">${DIRS.map((n, i) => `<li>${Lv.mark(d[i], 'mid')}<p><span>${n}</span><b>${LEVEL[d[i]]}</b></p></li>`).join('')}</ul>${odd ? `<p class="sub">${T(`The word’s level follows its weakest side: ${listOf(weak)}.`,`Уровень слова — по самому слабому: ${listOf(weak)}.`)}</p>` : ''}${o.miss ? `<p class="sub">${T('Recall starts when the word has a Russian translation.','«Вспоминание» начнётся, когда у слова будет перевод на русский.')}</p>` : ''}${o.fix ? fixNote(o.fix) : ''}</section>`; };
// the first word of the lesson that has this level
const withLevel = l => VOC[VOC.findIndex((_, i) => levelAt(i, MID) === l && i !== 9 && i !== 10 && i !== 5)] || VOC[23];
const word = (o, w = withLevel(2)) => () => l4(edge() ? editor({to:'l4', ...o}) : withW([w, ...VOC], () => editor({to:'l4', ...o}))());
add(P1,'wd',T('A word: Growing','Слово: «Крепнет»'), word({}));
add(P1,'wd-new',T('A word: New','Слово: «Новое»'), word({d:[0,0,0]}, ['tamu',{RU:'гость',EN:'guest'}]));
add(P1,'wd-start',T('A word: Started, one direction so far','Слово: «Начато», пока одно направление'), word({d:[1,0,0]}, withLevel(1)));
add(P1,'wd-learned',T('A word: Learned','Слово: «Выучено»'), word({d:[3,3,3]}, withLevel(3)));
add(P1,'wd-voice',T('The voice appeared later: Listen has just started','Голос появился позже: «На слух» только началось'), word({d:[3,3,1]}, withLevel(1)));
add(P1,'wd-nomain',T('No main translation: Recall has not started','Нет перевода на основной язык: «Вспоминание» не начато'), word({d:[2,0,2], miss:1}));

/* the level right after an answer: a tag on the lower edge of the card, in the space that is empty before the answer too */
const lvTag = ([a, b], calm) => `<span class="lvt" aria-hidden="true" data-from="${a}" data-to="${b}">${Lv.mark(b)}<span>${calm ? T('Level: ','Уровень: ') : ''}${LEVEL[b]}</span></span>`;
const FXD = `<span class="fxd">${I('ok')}${T('Fixed','Доработано')}</span>`, news = inTitle => (GROW ? `<p class="vh">${T('Level of the word: ','Уровень слова: ')}${LEVEL[GROW[1]]}</p>` : '') + (FIXED && !inTitle ? FXD : '');
// Where the tag goes: 1) on the card; 2) the card has left the screen or the label of the first row is in the way: in the title row of the panel, if the row does not get taller; 3) on the line above "Next", like the tag "More".
// again: scrolls the page to its place after an answer
const placeTag = (c, res, again) => { const t = c.querySelector('.bub .lvt'); if (!t) return; const box = e => e.getBoundingClientRect(), b = box(c.querySelector('.bub')), top = box(c).top + c.querySelector('.top').offsetHeight, foot = () => box(c.querySelector('.dock')).top, r = box(t), near = c.querySelector('.row1:first-child .mk');
  if (b.bottom - 34 > top && b.bottom + 16 < foot() && (!near || box(near).right + 8 < r.left)) return;
  const h = res.offsetHeight, y = c.scrollTop; t.classList.add('in'); (res.querySelector('.hd h2') || res.querySelector('h2')).after(t); if (res.offsetHeight === h && box(t).top > top && box(t).bottom < foot()) return;
  t.classList.add('low'); c.querySelector('.dock').append(t); res.classList.add('lowtag'); again(); };
// the drop that jumps from the blue blot to the word. Numbers: 220 ms wait, 420 ms flight, then the mark grows on a spring. side: the drop goes round along the edge of the screen, not over the answers
const HOPDROP = {wait:220, fly:420, side:52, up:24};
const spring1 = (from, to, s, f, done) => { let x = from, v = 0, last = 0; const tick = now => { const dt = last ? Math.min(.05, (now - last) / 1000) * Ink.rate : 1 / 120; last = now; for (let i = 0; i < dt * 240; i++) { v += (s.k * (to - x) - s.c * v) / 240; x += v / 240; } if (Ink.still || Math.abs(v) < .01 && Math.abs(x - to) < .004) { f(to); return done && done(); } f(x); requestAnimationFrame(tick); }; requestAnimationFrame(tick); };
const growTag = phone => { const t = phone.querySelector('.lvt'); if (!t || Ink.still) return; const a = +t.dataset.from, b = +t.dataset.to, m = t.querySelector('svg'), act = phone.querySelector('.res.good .act'); if (a === b) return; m.innerHTML = Lv.art(a);
  const grow = () => t.isConnected && spring1(a, b, b > a ? Lv.SPRING : {k:90, c:19}, x => { m.innerHTML = Lv.art(clampLv(x)); });
  if (b < a || !act) return void setTimeout(grow, 300 / Ink.rate);
  const P = phone.getBoundingClientRect(), mid = e => { const r = e.getBoundingClientRect(); return [r.left - P.left + r.width / 2, r.top - P.top + r.height / 2]; }, [x0, y0] = mid(act), [x1, y1] = mid(m), d = document.createElement('i'); d.className = 'hopd'; d.style.cssText = `left:${x0}px;top:${y0}px`; phone.append(d);
  const frames = Array.from({length:13}, (_, i) => { const k = i / 12, s = .7 + .5 * Math.sin(k * Math.PI); return {transform:`translate(${(x1 - x0) * k + HOPDROP.side * Math.sin(k * Math.PI)}px,${(y1 - y0) * k - HOPDROP.up * Math.sin(k * Math.PI)}px) scale(${s})`}; });
  const f = d.animate(frames, {duration:HOPDROP.fly, delay:HOPDROP.wait, fill:'both', easing:'cubic-bezier(.35,0,.6,1)'}); f.playbackRate = Ink.rate; anims.add(f); f.finished.then(() => { anims.delete(f); d.remove(); grow(); }, () => d.remove()); };
const clampLv = x => Math.min(3.25, Math.max(-.02, x));
// a tube that is on both screens flows from the old state to the new one
const trailsOf = p => p ? [...p.querySelectorAll('.trail.big')].map(Lv.parse) : [];
const flowTrails = (p, was) => { if (V212 || Ink.still) return; p.querySelectorAll('.trail.big').forEach((e, i) => { const a = was[i], b = Lv.parse(e); if (!a || a.join() === b.join()) return; const s = sum(b) / sum(a); Lv.draw(e, a.map(v => v * s)); spring1(0, 1, Lv.FLOW, k => e.isConnected && Lv.draw(e, b.map((v, j) => Math.max(0, a[j] * s + (v - a[j] * s) * k)))); }); };
const G = {lq:[['koper',{RU:'чемодан',EN:'suitcase'}],['jembatan',{RU:'мост',EN:'bridge'}],['peta',{RU:'карта',EN:'map'}],['perahu',{RU:'лодка',EN:'boat'}]], lr:[['stasiun',{RU:'вокзал',EN:'station'}],['sepeda',{RU:'велосипед',EN:'bicycle'}],['gunung',{RU:'гора',EN:'mountain'}],['tiket',{RU:'билет',EN:'ticket'}]], ll:[['tersesat',{RU:'заблудиться',EN:'to get lost'}],['belok kiri',{RU:'повернуть налево',EN:'to turn left'}],['berhenti',{RU:'остановиться',EN:'to stop'}],['bertanya',{RU:'спросить',EN:'to ask'}]]};
for (const [k, from, n, next, up, down] of [['lq','q',6,'lr-q',[1,2],[2,1]],['lr','recall',7,'ll-q',[2,3],[3,2]],['ll','listen',8,'lt-q',[0,1],[0,1]]]) {
  DIR[k] = {...DIR[from], n, next, right:0, wrong:[1,2,3], c121:1, grow:{good:up, bad:down, idk:down}};
  const name = {lq:DIRS[0], lr:DIRS[1], ll:DIRS[2]}[k];
  for (const [s, r, t] of [['q','',T('question','вопрос')],['ok','good',T('correct, ','верно, ') + `${LEVEL[up[0]]} → ${LEVEL[up[1]]}`],['bad','bad',T('mistake, ','ошибка, ') + `${LEVEL[down[0]]} → ${LEVEL[down[1]]}`],['idk','idk',T('I don’t know','не знаю')]]) add(P1, `${k}-${s}`, `${name}: ${t}`, () => withW(LEN121[q.get('len')] || G[k], () => choice(k, r))());
}
const typedSet = (g, key, o, w, name) => { TY[key] = {...o, w}; const run = (r, t) => withW4(w, () => typing(key, r, t))();
  add(g, `${key}-q`, `${name}: ${T('question','вопрос')}`, () => run('', '')); add(g, `${key}-ok`, `${name}: ${T('correct','верно')}`, () => run('good', w[0])); add(g, `${key}-typo`, `${name}: ${T('typo','опечатка')}`, () => run('typo', w[0].slice(0, -3) + w[0].slice(-2))); add(g, `${key}-bad`, `${name}: ${T('mistake','ошибка')}`, () => run('bad', w[0].slice(0, -3) + 'o')); add(g, `${key}-idk`, `${name}: ${T('I don’t know','не знаю')}`, () => run('idk')); };
typedSet(P1, 'lt', {n:24, m:24, exit:'today-few', next:'today-done', back:TY.type.back, grow:{good:[2,3], bad:[3,2], idk:[3,2]}}, ['jembatan',{RU:'мост',EN:'bridge'}], T('Typing in review','Ввод в повторении'));
// all done for today
const grewLine = n => `<p class="grew late1"><span class="three" aria-hidden="true">${[1,2,3].slice(-Math.min(3, n)).map(l => Lv.mark(l, 'mid')).join('')}</span><span>${T(`${wn(n)} grew today`,`Сегодня подросло ${wn(n)}`)}</span></p>`;
const moreCards = () => DONE165 === 'none' ? `<div class="morec">${B('s',T('Make the next lesson','Собрать следующий урок'),'nx','talk')}<p class="sub ctr gap2">${T('Your AI lessons have no new cards left.','В уроках от ИИ не осталось новых карточек.')}</p></div>` : `<div class="morec">${B('s',T('20 more new cards','Ещё 20\u00a0новых карточек'),'today')}<p class="sub ctr gap2">${T('You’ll review them in the coming days.','В\u00a0следующие дни они вернутся на повторение.')}</p></div>` + (DONE165 ? nextRow : '');
add(P1,'done-1',T('All done for today: one word grew','На сегодня всё: подросло одно слово'), () => today('today-done', 3, 0, '', 1));
add(P1,'done-0',T('All done for today: no word grew','На сегодня всё: ни одно слово не подросло'), () => today('today-done', 3, 0, '', 0));

/* ---------- part 2: exercises ---------- */
const SPN = T('Spelling','Написание'), DCN = T('Dictation','Диктант');
const tube = (n, of) => `<span class="bar" aria-hidden="true"${n ? '' : ' data-old'} aria-valuemax="${of}"><i style="width:${n / of * 100}%"></i></span>`;
const fixTag = n => n ? `<span class="tagline">${I('redo')}${T(`To fix: ${n}`,`На доработке: ${n}`)}</span>` : '';
const scoreLine = (n, of) => `<b>${n === of ? T(`All ${wn(of)} correct`,`Все ${wn(of)} верно`) : T(`${n} of ${of} correct`,`Верно ${n} из ${of}`)}</b>`, OLDEST = n => T(`Next batch: ${wn(n)}, the oldest answers first.`,`В порции ${wn(n)}, сначала самые давние ответы.`);
const pracB = (n, to, k = 'p') => B(k, T(`Practice ${wn(n)}`,`Пройти ${wn(n)}`), to), allB = (n, to) => B('s', T(`All ${n}`,`Все ${n}`), to).replace('<button', `<button aria-label="${T(`All ${wn(n)} at once`,`Все ${wn(n)} за один раз`)}"`);
// o: n correct, of, fix, batch (0 = nothing left to ask today), left: words that wait for another\u00a0day, off: why it cannot start
const exCard = (name, how, o, id, k = 'p') => `<section class="xc" aria-label="${name}"><button class="xh"${go(id === 'sp' ? 'ew' : 'ew-d')}><span class="g"><span class="t">${name}</span><span class="sub">${how}</span></span>${I('r')}<span class="xs">${tube(o.n, o.of)}<span class="xl">${scoreLine(o.n, o.of)}${fixTag(o.fix)}</span></span></button>
  ${o.off ? `<p class="sub">${o.off}</p>` : o.batch ? `<div class="row2">${pracB(o.batch, id + '-q', k)}${o.batch < o.of ? allB(o.of, id + '-q') : ''}</div>` : `<p class="sub">${o.left ? LATER(o.left) + ' ' : ''}${OLDEST(o.again || 10)}</p><div class="row2">${B('s',T('Practice again','Пройти ещё раз'),id + '-q')}${allB(o.of, id + '-q')}</div>`}</section>`;
const LATER = n => T(`That’s all for today. We’ll check ${wn(n)} on another\u00a0day.`,`На сегодня всё. ${wn(n)} проверим в другой\u00a0день.`);
const NOVOICE = T('Nothing can read Bahasa Indonesia aloud yet','Озвучить Bahasa Indonesia пока нечем');
const exs = (name, s, d, o = {}) => page({left:back(T('Lesson','Параграф'),o.back || 'l4'), large:T('Exercises','Упражнения'), body:`<p class="sub lead1">${name}. ${T('Exercises do not change word levels or review dates.','Упражнения не меняют уровни слов и даты повторения.')}</p>${s ? exCard(SPN, T('See the translation, type the word','По переводу ввести слово'), s, 'sp') : exOff(SPN,T('No word here has a Russian translation yet. Add at least one.','Ни у одного слова нет перевода на русский. Добавьте хотя бы один.'))}${exCard(DCN, T('Listen and type the word','Услышать и ввести слово'), d, 'dc', s && s.batch ? 's' : 'p')}${d.off ? B('q',T('How to turn on audio','Как включить озвучку'),'no-voice') : ''}`});
const SP = {n:34, of:120, fix:2, batch:10}, DC = {n:12, of:120, fix:1, batch:10};
const exlist = (o = {}) => exs(L3, o.noMain ? 0 : {n:4, of:17, fix:0, batch:13}, {n:0, of:17, fix:0, batch:10, ...(o.noVoice ? {off:NOVOICE} : {})}, {back:'lesson'});
add(P2,'ex',T('A lesson of 120 words','Параграф на 120 слов'), () => exs(LN(), SP, DC));
add(P2,'ex-new',T('Not started','Ещё не начинали'), () => exs(L5140, {n:0, of:34, batch:10}, {n:0, of:34, batch:10}, {back:'l4-zero'}));
add(P2,'ex-few',T('The batch holds the whole lesson: one button','В порцию входит весь параграф: кнопка одна'), () => exs(L1, {n:0, of:14, batch:14}, {n:6, of:14, batch:8}));
add(P2,'ex-today',T('Nothing left to ask today, 3 words wait','На сегодня спросить нечего, 3 слова ждут'), () => exs(LN(), {n:117, of:120, fix:3, left:3}, DC));
add(P2,'ex-all',T('Everything is correct','Верны все слова'), () => exs(L1, {n:15, of:15, again:10}, {n:15, of:15, again:10}, {back:'l4-done'}));
add(P2,'ex-novoice',T('The voice is gone: the progress of Dictation stays','Голос пропал: прогресс «Диктанта» остаётся'), () => exs(LN(), SP, {...DC, off:NOVOICE}));
// words of an exercise in three groups
const group3 = (ic, t, l, tag) => l.length ? `<h2 class="gh">${I(ic)}${t} · ${l.n || l.length}</h2><div class="grp">${l.map((w, i) => wrow(w, {to:'wd', tag:tag && tag(i)})).join('')}</div>` : '';
const many = (l, n) => Object.assign(l, {n}), CHECKED = `<span class="tagline">${I('ok')}${T('Correct, we’ll check on another\u00a0day','Верно, проверим в другой\u00a0день')}</span>`;
const exWords = (name, o, id, groups, extra = '') => { const say = o.off || (o.batch ? '' : o.left ? LATER(o.left) : OLDEST(10)); return page({work:1, left:back(T('Exercises','Упражнения'),'ex'), large:name, body:`<div class="xp">${tube(o.n, o.of)}<p>${scoreLine(o.n, o.of)}</p>${extra}${say && BIG ? `<p class="sub">${say}</p>` : ''}</div>${group3('redo',T('To fix','На доработке'),groups[0],i => o.checked && i >= groups[0].length - o.checked ? CHECKED : '')}${group3('drop',T('Not yet','Ещё не было'),groups[1])}${group3('ok',T('Correct','Верно'),groups[2])}`,
  foot:(say && !BIG ? `<p class="sub center">${say}</p>` : '') + (o.off ? '' : o.batch ? pracB(o.batch, id + '-q') + B('q',T(`All ${wn(o.of)} at once`,`Все ${wn(o.of)} за один раз`),id + '-q') : B('s',T('Practice again','Пройти ещё раз'),id + '-q'))}); };
P.drop = '<path d="M12 4c3 4.2 5.5 7 5.5 10a5.5 5.5 0 0 1-11 0c0-3 2.500-5.800 5.500-10z" stroke-dasharray="3 3.4"/>';
const cut3 = (fix, b, c) => { if (edge()) return [many([W[0],W[1]], fix.length), many([W[1],W[3]], b), many([W[0],W[2]], c)]; const rest = VOC120.filter((_, i) => !fix.includes(i)); return [many(fix.map(i => VOC[i]), fix.length), many(rest.slice(c, c + b), b), many(rest.slice(0, c), c)]; };
add(P2,'ew',T('Words of Spelling: to fix, not yet, correct','Слова «Написания»: доработать, ещё не было, верно'), () => exWords(SPN, SP, 'sp', cut3([9,10], 84, 34)));
add(P2,'ew-d',T('Words of Dictation','Слова «Диктанта»'), () => exWords(DCN, DC, 'dc', cut3([9], 107, 12)));
add(P2,'ew-today',T('Nothing left to ask today','На сегодня спросить нечего'), () => exWords(SPN, {n:117, of:120, fix:3, left:3, checked:3}, 'sp', cut3([9,10,7], 0, 117)));
add(P2,'ew-all',T('Everything is correct','Верны все слова'), () => exWords(SPN, {n:120, of:120}, 'sp', cut3([], 0, 120)));
add(P2,'ew-part',T('8 words have no Russian translation','У 8 слов нет перевода на русский'), () => exWords(SPN, {...SP, of:112}, 'sp', cut3([9,10], 76, 34), `<p class="sub">${T('8 more words have no Russian translation, so Spelling skips them.','Ещё 8 слов сюда не входят: у них нет перевода на русский.')}</p>`));
typedSet(P2, 'sp', {n:4, m:10, exit:'ex', next:'er'}, ['berhenti',{RU:'останавливаться',EN:'to stop'}], SPN);
typedSet(P2, 'dc', {n:4, m:10, exit:'ex', next:'er-skip', ear:1}, ['pelabuhan',{RU:'порт',EN:'harbour'}], DCN);
// the result of a batch
const total = (n, of, fix) => `<div class="xc res0">${tube(n, of)}<p class="xl">${n === of ? scoreLine(n, of) : `<b>${T(`${n} of ${of} correct so far`,`Всего верно ${n} из ${of}`)}</b>`}${fixTag(fix)}</p></div>`;
const nextN = (n, to) => B('s', T(`${n} more ${n === 1 ? 'word' : 'words'}`,`Ещё ${wn(n)}`), to), FIN = to => B('s',T('Finish','Готово'),to || 'ex'), fixB = (n, to) => B('p',T(`Fix ${wn(n)}`,`Доработать ${wn(n)}`),to,'redo');
const mist = l => `<h2>${T('Mistakes','Ошибки')}</h2>${l.map(w => wcard(w, {to:'wd'})).join('')}`, bad2 = () => edge() ? [W[0], W[1]] : [VOC[10], VOC[7]];
// large text: only the main button stays at the bottom, the others go after the list, so the mistakes are seen
const res2 = (title, big_, body, foot, more = '') => page({title, large:big_, body:body + (BIG ? more : ''), foot:foot + (BIG ? '' : more)}), okN = (n, m) => T(`${n} of ${m} correct`,`Верно ${n} из ${m}`);
const cheer = (name, t, s, body, foot) => page({title:name, body:`<div class="whole won"><div class="mid0"><div class="duo">${blob('blot','good','good')}</div><p class="t">${t}</p>${s ? `<p class="sub">${s}</p>` : ''}</div>${body}</div>`, foot});
const LATER2 = T('We’ll check these words on another\u00a0day. Until then they stay in “To fix”.','Эти слова проверим в другой\u00a0день. До тех пор они на доработке.');
add(P2,'er',T('Result: 2 mistakes','Итог: 2 ошибки'), () => res2(SPN, okN(8,10), total(42,120,2) + mist(bad2()), fixB(2,'sf-q'), `<div class="row2">${FIN()}${nextN(10,'sp-q')}</div>`));
add(P2,'er-fix',T('After “Fix”: both correct','После «Доработать»: оба верны'), () => cheer(SPN, T('Both words correct','Оба слова верно'), LATER2, total(42,120,2), nextNp(10,'sp-q') + B('q',T('Finish','Готово'),'ex')));
add(P2,'er-again',T('After “Fix”: one mistake is left','После «Доработать»: осталась одна ошибка'), () => res2(SPN, okN(1,2), `<p class="sub lead1">${T('We’ll check the correct word on another\u00a0day.','Верное слово проверим в другой\u00a0день.')}</p>` + total(42,120,2) + mist(bad2().slice(1)), fixB(1,'sf-q'), `<div class="row2">${FIN()}${nextN(10,'sp-q')}</div>`));
const nextNp = (n, to) => nextN(n, to).replace('btn s', 'btn p');
add(P2,'er-clean',T('Result: no mistakes','Итог: без ошибок'), () => cheer(SPN, T('All 10 words correct','Все 10 слов верно'), '', total(44,120,2), nextNp(10,'sp-q') + B('q',T('Finish','Готово'),'ex')));
add(P2,'er-last',T('Result: nothing left to ask today','Итог: на сегодня спросить больше нечего'), () => cheer(SPN, T('All 13 words correct','Все 13 слов верно'), LATER(3), total(117,120,3), B('p',T('Finish','Готово'),'ex-today') + B('q',T('Practice again','Пройти ещё раз'),'sp-q')));
add(P2,'er-all',T('Result: the whole lesson is correct','Итог: верен весь параграф'), () => cheer(SPN, T('All 120 words correct','Все 120 слов верно'), T('You are ready for class.','Можно идти на урок.'), total(120,120,0), B('p',T('Finish','Готово'),'ex-all') + B('q',T('Practice again','Пройти ещё раз'),'sp-q')));
add(P2,'er-skip',T('Dictation: 2 words could not be played','«Диктант»: 2 слова не удалось озвучить'), () => res2(DCN, okN(7,8), total(19,120,2) + mist(bad2().slice(0, 1)) + `<h2>${T('2 words skipped','Пропущено 2 слова')}</h2><p class="sub" style="margin:-4px 0 12px">${T('They couldn’t be played: no internet. Nothing changed for them.','Не получилось озвучить: нет сети. Для них ничего не изменилось.')}</p>${[13,15].map(i => wcard(edge() ? W[i % 4] : VOC[i])).join('')}`, fixB(1,'dc-q'), `<div class="row2">${FIN()}${nextN(10,'dc-q')}</div>`));
typedSet(P2, 'sf', {n:1, m:2, exit:'er', next:'er-fix'}, VOC[10], T('Fixing right after the batch','Доработка сразу после порции'));

/* ---------- part 3: words to fix ---------- */
const TOFIX = T('To fix','На доработке'), startFix = (n, to = 'f1-q') => B('s', T(`Fix ${n}`,`Доработать ${n}`), to).replace('<button', `<button aria-label="${T(`Fix ${wn(n)}`,`Доработать ${wn(n)}`)}"`);
// o: n words, today: answered today, ask: size of the batch, off: why nothing can start
const fixRow = o => { const ask = o.ask ?? Math.min(o.n - (o.today || 0), 10); return `<section class="les fx" aria-label="${TOFIX}"><button class="g"${go(o.to || (o.off ? 'fx-voice' : ask ? 'fx' : 'fx-today'))}><span class="g"><span class="hl">${TOFIX}</span><span class="sub">${wn(o.n)}${o.off ? '. ' + o.off : ask ? (o.today ? T(`, ${o.today} correct today`,`, сегодня верно ${o.today}`) : '') : T('. That’s all for today, we’ll check on another\u00a0day.','. На сегодня всё, проверим в другой\u00a0день.')}</span></span>${I('r')}</button>${ask && !o.off ? startFix(ask, o.go) : ''}</section>`; };
const SIDE = [...DIRS, SPN, DCN], WHERE = [T('in review or in Spelling','в повторении или в «Написании»'), T('in review or in Spelling','в повторении или в «Написании»'), T('in a Listen card or in Dictation','на слух в повторении или в «Диктанте»'), T('in Spelling','в «Написании»'), T('in Dictation','в «Диктанте»')];
const madeIn = l => T(`${l.length > 1 ? 'Mistakes' : 'Mistake'} in: `, `${l.length > 1 ? 'Ошибки' : 'Ошибка'}: `) + l.map(i => quo(SIDE[i])).join(', ');
const fixNote = o => `<div class="note fxn">${I('redo')}<span><b>${TOFIX}.</b> ${madeIn(o.in)}. ${o.today ? T('Correct today. We’ll check on another\u00a0day, and it leaves the list.','Сегодня верно. Проверим в другой\u00a0день, и слово уйдёт из доработки.') : o.in.length > 1 ? T(`It leaves the list after correct answers on another\u00a0day: ${listOf(o.in.map(i => WHERE[i]))}.`,`Уйдёт после верных ответов в другой\u00a0день: ${listOf(o.in.map(i => WHERE[i]))}.`) : T(`It leaves the list after a correct answer on another\u00a0day ${WHERE[o.in[0]]}.`,`Уйдёт после верного ответа в другой\u00a0день ${WHERE[o.in[0]]}.`)}</span></div>`;
const LEAVES = T('A word leaves this list after a correct answer on another\u00a0day. Review dates do not change.','Слово уходит отсюда после верного ответа в другой\u00a0день. Даты повторения не меняются.');
const madeTag = l => `<span class="tagline made">${madeIn(l)}</span>`, waitTag = s => `<span class="tagline">${I('mute')}${s}</span>`;
const FX = [[9,[3,4]],[10,[3]],[5,[2]]], FX4 = [...FX, [3,[0],CHECKED]];
const fxs = (l, o = {}) => page({left:back(T('Lesson','Параграф'),o.back || 'l4'), large:TOFIX, body:`${o.say && BIG ? `<p class="hl lead1">${o.say}</p>` : ''}<p class="sub lead1">${LEAVES}</p>${l.map(([i, m, t], k) => wcard(edge() ? W[k % 4] : VOC[i % VOC.length], {to:'wd-fix', tag:madeTag(m) + (t || '')})).join('')}`, foot:o.say ? (BIG ? '' : `<p class="sub center">${o.say}</p>`) + (o.foot || '') : fixB(o.ask, 'f1-q')});
const ALLTODAY = T('That’s all for today. We’ll check these words on another\u00a0day.','На сегодня всё. Эти слова проверим в другой\u00a0день.');
add(P3,'fx',T('Words to fix','Слова на доработке'), () => fxs(FX, {ask:3}));
add(P3,'fx-mix',T('One word is correct today','Одно слово сегодня уже верно'), () => fxs(FX4, {ask:3, back:'l4-mix'}));
add(P3,'fx-many',T('26 words: a batch of 10','26 слов: порция из 10'), () => fxs(Array.from({length:26}, (_, i) => [i, [[3,4],[3],[2],[1],[0],[4]][i % 6]]), {ask:10, back:'l4-many'}));
add(P3,'fx-today',T('All answered today','На сегодня всё'), () => fxs(FX4.map(([i, m]) => [i, m, CHECKED]), {say:ALLTODAY, back:'l4-today'}));
add(P3,'fx-voice',T('No voice: words by ear wait','Голос пропал: слова на слух ждут'), () => fxs([[5,[2],waitTag(T('Waits for a voice','Ждёт голоса'))],[15,[4],waitTag(T('Waits for a voice','Ждёт голоса'))]], {say:NOVOICE, foot:B('q',T('How to turn on audio','Как включить озвучку'),'no-voice'), back:'l4-voice'}));
add(P3,'fx-nomain',T('A word without a Russian translation','Слово без перевода на русский'), () => fxs([[10,[3]],[7,[1],waitTag(T('No Russian translation: we’ll ask in review, or add one','Нет перевода на русский: добавьте его или ответьте в повторении')).replace(P.mute, P.pen)]], {ask:1}));
add(P3,'l4-mix',T('The lesson: one word is correct today','Параграф: одно слово сегодня уже верно'), () => l4('', {fix:{n:4, today:1, to:'fx-mix'}}));
add(P3,'l4-many',T('The lesson: 26 words to fix','Параграф: на доработке 26 слов'), () => l4('', {fix:{n:26, to:'fx-many'}}));
add(P3,'l4-today',T('The lesson: all answered today','Параграф: на сегодня всё'), () => l4('', {fix:{n:4, today:4}}));
add(P3,'l4-voice',T('The lesson: all wait for a voice','Параграф: все ждут голоса'), () => l4('', {fix:{n:2, off:NOVOICE}}));
add(P3,'wd-fix',T('A word to fix','Слово на доработке'), word({fix:{in:[3,4]}}, VOC[9]));
add(P3,'wd-fix2',T('Correct today','Сегодня ответили верно'), word({fix:{in:[0], today:1}}, VOC[3]));
typedSet(P3, 'f1', {n:1, m:3, exit:'l4', next:'f2-q', fixed:1}, VOC[10], T('By the translation','По переводу'));
typedSet(P3, 'f2', {n:2, m:3, exit:'l4', next:'fr', ear:1}, VOC[5], T('By ear','На слух'));
DIR.lf = {...DIR.lq, n:9, next:'lt-q', fixed:1}; add(P3,'lf-ok',T('Review: the word grew and is fixed','Повторение: слово подросло и ушло из доработки'), () => withW(LEN121[q.get('len')] || G.lr, () => choice('lf', 'good'))()); add(P3,'lf-q',T('Review: the question','Повторение: вопрос'), () => withW(LEN121[q.get('len')] || G.lr, () => choice('lf', ''))());
for (const [k, r] of [['bad','bad'],['idk','idk']]) add(P3, `lf-${k}`, T('Review: ','Повторение: ') + (r === 'bad' ? T('mistake','ошибка') : T('I don’t know','не знаю')), () => withW(LEN121[q.get('len')] || G.lr, () => choice('lf', r))());
add(P3,'fr',T('Result','Итог'), () => res2(TOFIX, okN(2,3), `<p class="sub lead1">${T('1 word is fixed. We’ll check one more on another\u00a0day.','Доработано 1 слово. Ещё одно проверим в другой\u00a0день.')}</p>` + mist(bad2().slice(0, 1)), fixB(1,'f2-q') + B('q',T('Finish','Готово'),'l4')));
add(P3,'fr-all',T('Result: no words left to fix','Итог: дорабатывать больше нечего'), () => cheer(TOFIX, T('All words are fixed','Все слова доработаны'), T('If a word slips again, it will be back in this list.','Если слово снова забудется, оно вернётся в этот список.'), '', B('p',T('Finish','Готово'),'l4')));

/* edge data for the new screens */
for (const [id, d] of [['w40',{...fill(word40,{RU:wordRu40,EN:word40En})}],['p80',{...fill(phrase80,{RU:phraseRu80,EN:phrase80En,AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر',JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'})}]])
  for (const s of ['l4','wd','wd-fix','ew','er','fx','ex'].map(i => S.find(x => x.id === i))) add(T('Longest data for the new screens','Самые длинные данные на новых экранах'), `${id}-${s.id}`, s.name, withData(d, s.f));
PARTS140.push(T('Longest data for the new screens','Самые длинные данные на новых экранах'));
console.assert(['ZERO','EARLY','BEGUN','MOST','DONE','MID'].every((n, i) => sum([ZERO,EARLY,BEGUN,MOST,DONE,MID][i]) === 120), 'levels do not add up');
console.assert([SMALL, MID, EARLY, BEGUN, MOST].every(c => [3,2,1,0].every((l, i) => Array.from({length:sum(c)}, (_, k) => levelAt(k, c)).filter(x => x === l).length === c[i])), 'levelAt');

/* the panel beside the phone */
const listB = (t, l) => `<h3>${t}</h3><div class="seg121" role="group" aria-label="${t}">${l.map(([v, n]) => `<button data-set="screen" data-v="${v}" aria-pressed="${one.id === v}">${n}</button>`).join('')}</div>`;
const inside140 = () => { const ans = /^l[qrlf]-/.test(one.id), k = ans ? one.id.slice(0, 2) : 'lq'; return `<h2>${T('A word grows like ink','Слово растёт, как чернила')}</h2><p>${T('Everything on the phone can be pressed. Or jump to a state here.','На телефоне всё нажимается. Или выберите состояние здесь.')}</p>
  ${listB(T('1. Levels: the answer','1. Уровни: ответ'), [['lq-q',T('Question','Вопрос')],['lq-ok',T('Growing','Стало «Крепнет»')],['lr-ok',T('Learned','Стало «Выучено»')],['ll-ok',T('First answer','Первый ответ')],['lr-bad',T('Mistake','Ошибка')],['today-done',T('All done','На сегодня всё')]])}
  ${ans ? choiceOf(T('Length of the options','Длина вариантов'), 'len', [['',T('Short','Короткие')],['one',T('One line','В строку')],['two',T('Two lines','Две строки')],['edge',T('80 characters','80 знаков')],['rtl',T('Right to left','Справа налево')]]) : ''}
  ${listB(T('1. Levels: the lesson','1. Уровни: параграф'), [['lessons',T('List','Список')],['l4-zero',T('Not started','Не начат')],['l4-early',T('First days','Первые дни')],['l4','42 / 120'],['l4-begun',T('All started','Начат весь')],['l4-most',T('60 learned','Выучено 60')],['l4-done',T('All learned','Выучен')],['wd',T('A word','Слово')]])}
  ${listB(T('2. Exercises','2. Упражнения'), [['ex',T('Exercises','Экран')],['ew',T('Words','Список слов')],['er',T('Result, 2 mistakes','Итог, 2 ошибки')],['er-fix',T('After fixing','После доработки')],['er-clean',T('No mistakes','Без ошибок')],['ex-today',T('All for today','На сегодня всё')],['ex-all',T('All correct','Всё верно')]])}
  ${listB(T('3. To fix','3. Доработка'), [['l4-many',T('In the lesson','В параграфе')],['fx',T('List','Список')],['f1-ok',T('Fixed','Доработано')],['lf-ok',T('Fixed in review','То же в повторении')],['fx-today',T('All for today','На сегодня всё')],['fx-voice',T('No voice','Нет голоса')],['wd-fix',T('A word','Слово')]])}
  <div class="opts2 gapv"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`; };

// OPL-129: a question with a sentence after the answer
PARTS140.push(SC);
const inside = () => { if (P263.includes(one.g)) return inside263(); if (P212.includes(one.g)) return inside212(); if (P210.includes(one.g)) return inside210(); if (P206.includes(one.g)) return inside206(); if (P204.includes(one.g)) return inside204(); if (P180.includes(one.g)) return inside180(); if (one.g !== SC) return PARTS140.includes(one.g) ? inside140() : inside165(); const k = one.id.split('-')[0];
  return `<h2>${T('A sentence stays in sight','Предложение остаётся на экране')}</h2><p>${T('Press an answer on the phone, or jump to a state here. The panel shows only what has left the screen.','Нажмите ответ на телефоне или выберите состояние здесь. Панель показывает только то, что ушло с экрана.')}</p>`
    + choiceOf(T('State','Состояние'),'screen',[[k+'-q',T('Question','Вопрос')],[k+'-ok',T('Correct','Верно')],[k+'-bad',T('Mistake','Ошибка')],[k+'-idk',T('I don’t know','Не знаю')]])
    + choiceOf(T('Direction','Направление'),'screen',[[one.id.replace(/^s./,'sq'),T('Recognize','Узнавание')],[one.id.replace(/^s./,'sg'),T('Recall','Вспоминание')]])
    + choiceOf(T('Options','Варианты'),'opt',[['grid',T('Grid','Сетка')],['',T('One line','В одну строку')],['two',T('Two lines','В две строки')]])
    + choiceOf(T('Sentence','Предложение'),'sen',[['short',T('One line','Одна строка')],['',T('Three lines','Три строки')]])
    + choiceOf(T('Place of the right answer','Место верного ответа'),'at',[['1','1'],['2','2'],['3','3'],['','4']]); };
