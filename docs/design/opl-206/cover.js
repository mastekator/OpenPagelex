/* OPL-206. Ink over the translation of a sentence, and a highlighted word that can be pressed.
   Both are drawn from the lines of the laid out text, so Flutter repeats them with textLines() and a CustomPainter. */

/* ---------- the ink over the translation: one puddle for all lines ---------- */
const Spill = (() => {
  const OUT = 420, GO = 560, TAU = Math.PI * 2, clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const inOut = t => t < .5 ? 4 * t ** 3 : 1 - (2 - 2 * t) ** 3 / 2, part = (t, a, b) => clamp((t - a) / (b - a), 0, 1);
  // the edge is a row of round swells of different length and height, like the ink of a missing word. The same row every time, so the ink does not change when the card is drawn again. 0..1
  const LEN = [1.35, .8, 1.1, .7, 1.5, .95, .75, 1.25, .85, 1.6, .7, 1.05], TALL = [.75, 1, .55, .9, .7, 1, .5, .85, 1, .6, .95, .7];
  const swells = per => { const n = Math.max(6, Math.round(per / 46)), at = [0]; for (let i = 0; i < n; i++) at.push(at[i] + LEN[i % 12]); return at.map(v => v / at[n]); };
  const bump = (s, row) => { let i = 0; while (i < row.length - 2 && s >= row[i + 1]) i++; return TALL[i % 12] * Math.sqrt(Math.sin(Math.PI * clamp((s - row[i]) / (row[i + 1] - row[i]), 0, 1))); };
  // a point of a rounded box at the share s of its edge, and where "out" is there. s = 0 is the middle of the left side
  const edge = (b, s) => { const w = b.r - b.l, h = b.b - b.t, R = Math.min(w, h) / 2 * .86, a = w - 2 * R, c = h - 2 * R, q = Math.PI * R / 2; let d = s * (2 * a + 2 * c + 4 * q);
    const run = [[c / 2, 0], [q, 1], [a, 0], [q, 1], [c, 0], [q, 1], [a, 0], [q, 1], [c / 2, 0]], at = [[b.l, b.b - R - c / 2, 0, -1], [b.l + R, b.t + R], [b.l + R, b.t, 1, 0], [b.r - R, b.t + R], [b.r, b.t + R, 0, 1], [b.r - R, b.b - R], [b.r - R, b.b, -1, 0], [b.l + R, b.b - R], [b.l, b.b - R, 0, -1]];
    for (let i = 0, turn = 2; i < 9; i++) { const [len, arc] = run[i], p = at[i]; if (d > len && i < 8) { d -= len; if (arc) turn++; continue; }
      if (arc) { const g = Math.PI * (1 + (turn - 2) / 2) + d / R, n = [Math.cos(g), Math.sin(g)]; return [p[0] + n[0] * R, p[1] + n[1] * R, ...n]; }
      return [p[0] + p[2] * d, p[1] + p[3] * d, p[3], -p[2]]; } };
  // t: 0 covers all, 1 no ink. shake: 0 at rest, 0..1 a touch before the answer
  const shape = (box, t, shake) => { const {l, r, top, b, n, room, one} = box, k = inOut(part(t, 0, .82)), small = 1 - part(t, .8, 1) ** 2, mid = (top + b) / 2, drop = Math.min(11, (b - top) / 2);
    const cx = r - drop - 2, half = lerp((b - top) / 2, drop, part(k, .75, 1)), left = lerp(l, cx - drop, k), now = {l:lerp(cx, left, small), r:lerp(cx, lerp(r, cx + drop, k), small), t:mid - half * small, b:mid + half * small};
    const jolt = shake && shake < 1 ? Math.sin(shake * TAU * 1.5) * Math.exp(-2.6 * shake) : 0, sy = 1 - .24 * jolt, push = 3 * jolt, wave = (now.r - now.l + now.b - now.t) / (r - l + b - top) * (1 + .9 * jolt), pts = [];
    for (let i = 0; i < n; i++) { const [x, y, nx, ny] = edge(now, i / n), o = bump(i / n, box.row), lag = Math.max(0, -nx) * o * 34 * Math.sin(Math.PI * k) * Math.min(1, 2 * (1 - k)); // the front runs in fingers
      const px = x + nx * o * 9 * wave * wave - lag, py = y + ny * o * (ny > 0 ? 9 : 5) * wave * wave; pts.push([px + push, mid + (py - mid) * sy]); }
    let d = ''; for (let i = 0; i < n; i++) { const p = pts[i], q = pts[(i + 1) % n], m = [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2]; d += (i ? 'Q' + p.map(v => v.toFixed(1)) + ' ' : 'M') + m.map(v => v.toFixed(1)) + (i ? '' : ' '); }
    { const p = pts[0], q = pts[1]; d += 'Q' + p.map(v => v.toFixed(1)) + ' ' + [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2].map(v => v.toFixed(1)) + 'Z'; }
    const dot = (1 - part(t, 0, .45)), dots = (one ? [] : room ? [[r + 17, top + 5 - 3 * jolt, 3.4], [r + 25, top + 13 + 2 * jolt, 2]] : [[r + 7, top - 2 - 3 * jolt, 2.4]]).map(([x, y, q]) => `<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${(q * dot).toFixed(2)}"/>`).join('');
    const gl = now.l + Math.min(13, (now.r - now.l) * .3), gt = now.t + 5 * small, gw = Math.min(15, (now.r - now.l) * .3), light = 1 - part(t, .7, .9);
    return {d, dots, shine:light ? `<path d="M${gl.toFixed(1)} ${(gt + 3).toFixed(1)}q${(gw * .45).toFixed(1)}-3.4 ${gw.toFixed(1)}-3.6" opacity="${light.toFixed(2)}"/><path d="M${(gl + gw + 6).toFixed(1)} ${gt.toFixed(1)}h.1" opacity="${light.toFixed(2)}"/>` : ''}; };
  let uid = 0; const live = new Map;
  const draw = (svg, t, shake) => { const s = shape(svg.box, t, shake), id = svg.dataset.id; svg.innerHTML = `<clipPath id="${id}"><path d="${s.d}"/></clipPath><g class="lo"><path d="${s.d}"/></g><g class="hi">${s.dots}</g><g clip-path="url(#${id})"><path class="hi" transform="translate(0 -3)" d="${s.d}"/></g><g class="shine">${s.shine}</g>`; };
  const measure = p => { const span = p.firstElementChild, g = document.createRange(); g.selectNodeContents(span); const P = p.getBoundingClientRect(), rs = [...g.getClientRects()].filter(r => r.width > 1); if (!rs.length) return null;
    const rtl = getComputedStyle(p).direction === 'rtl'; let l = Math.min(...rs.map(r => r.left)) - P.left, r = Math.max(...rs.map(r => r.right)) - P.left; if (rtl) [l, r] = [P.width - r, P.width - l]; // drawn from the start of the text; the picture is turned over for another direction
    r = Math.max(r, l + 84); r = Math.min(r, P.width - 5); const top = Math.min(...rs.map(r => r.top)) - P.top, b = Math.max(...rs.map(r => r.bottom)) - P.top, w = r - l + 8, h = b - top + 2, per = 2 * (w + h);
    return {l:l - 3, r:r + 3, top:top, b:b, row:swells(per), n:Math.round(per / 7), room:P.width - r > 20, one:b - top < 1.8 * rs[0].height, rtl}; };
  const put = p => { const box = measure(p); if (!box) return; let svg = p.querySelector('svg.pud'); if (!svg) { p.insertAdjacentHTML('beforeend', `<svg class="pud" aria-hidden="true" data-id="sp${++uid}"></svg>`); svg = p.lastElementChild; } svg.box = box; svg.classList.toggle('turn', box.rtl); return svg; };
  const run = (svg, ms, f, end) => { cancelAnimationFrame(live.get(svg)); let t = 0, was = performance.now(); const step = now => { if (!svg.isConnected) return live.delete(svg); t += (now - was) * Ink.rate / ms; was = now; if (Ink.still || t >= 1) { live.delete(svg); return end(); } f(t); live.set(svg, requestAnimationFrame(step)); }; live.set(svg, requestAnimationFrame(step)); };
  return {shape,
    place(root) { root.querySelectorAll('.cov.on').forEach(p => { const svg = put(p); if (svg && !live.has(svg)) draw(svg, 0, 0); }); },
    leave(root) { if (Ink.still) return; root.querySelectorAll('.cov.out').forEach(p => { const svg = put(p); if (!svg) return; draw(svg, 0, 0); run(svg, GO, t => draw(svg, t, 0), () => svg.remove()); }); },
    flinch(p) { const svg = p.querySelector('svg.pud'); if (!svg || Ink.still || live.has(svg)) return; run(svg, OUT, t => draw(svg, 0, t), () => draw(svg, 0, 0)); },
    at(p, t, shake = 0) { const svg = put(p); if (svg) draw(svg, t, shake); }};
})();

/* ---------- the word that can be pressed ---------- */
const REACH = OS ? 48 : 44; // the least area of a touch
const Key = (() => {
  let on = null, turn = 0;
  // the area stays where it was when the key goes down, or a touch near its edge would be lost
  const areas = key => { const sunk = parseFloat(getComputedStyle(key).top) || 0, g = document.createRange(); g.selectNodeContents(key.querySelector('.kt') || key); return [...g.getClientRects()].filter(r => r.width > 1).map(r => { const w = Math.max(REACH, r.width + 4), h = Math.max(REACH, r.height + 4), x = (r.left + r.right) / 2, y = (r.top + r.bottom) / 2 - sunk; return {l:x - w / 2, r:x + w / 2, t:y - h / 2, b:y + h / 2, x, y}; }); };
  // the nearest highlighted place whose area has this point; the rest of the sentence is not pressed
  const under = (root, x, y) => { let best = null, far = 1e9; root.querySelectorAll('.stn .tap').forEach(k => areas(k).forEach(a => { if (x < a.l || x > a.r || y < a.t || y > a.b) return; const d = Math.hypot(x - clampK(x, a.l + 20, a.r - 20), y - a.y); if (d < far) { far = d; best = k; } })); return best; };
  const clampK = (v, a, b) => a > b ? (a + b) / 2 : Math.min(b, Math.max(a, v));
  const up = () => { turn++; if (on) on.classList.remove('down'); on = null; };
  return {areas, under, up,
    down(k) { up(); on = k; k.classList.add('down'); },
    // stays down until the word has been read; pressed again, it comes up for a moment and starts from the beginning
    read(k, word) { const again = on === k && k.dataset.reads; if (on !== k) { up(); on = k; } k.dataset.reads = 1; const me = ++turn, end = () => { if (me === turn) { delete k.dataset.reads; up(); } };
      if (again && !Ink.still) { k.classList.remove('down'); setTimeout(() => me === turn && k.classList.add('down'), 90); } else k.classList.add('down'); Sound.speak(word, end); }};
})();

const P206 = [T('1. The path','1. Основной путь'), T('2. Ink over the translation','2. Клякса на переводе'), T('3. The word is pressed','3. Нажатие на слово'), T('4. Edge cases: the ink','4. Крайние случаи: клякса'), T('5. Edge cases: the word','5. Крайние случаи: слово')];
const O206 = O129[''], W206 = (w, rest = O206) => [w, ...rest.filter(x => x[0] !== w[0]).slice(0, 3)];
const two206 = S129[''], one206 = S129.short;
const q206 = (id, how, s, words, next, n = 6) => ask5(id, how, s, 0, [1,2,3], n, next, words);
const all206 = (g, id, name, how, s, words, next, n) => { for (const [k, r, t] of [['q','',T('before the answer','до ответа')],['ok','good',T('correct','верно')],['bad','bad',T('mistake','ошибка')],['idk','idk',T('“I don’t know”','«Не знаю»')]]) add(P206[g], `${id}-${k}`, `${name}: ${t}`, withData({NOTE:words === O206 ? NOTE : ''}, () => q206(id, how, s, words, next, n)(r))); };
const RECOG = T('Recognize','Узнавание'), RECALL = T('Recall','Вспоминание');
all206(0,'kq',RECOG,'word',two206,O206,'kg-q',6);
all206(0,'kg',RECALL,'gap',two206,O206,'ko-q',7);
const GRID206 = W206(['pendatang',{RU:'приезжий',EN:'newcomer'}], O129.grid);
all206(1,'ko',T('One line, recognize','Одна строка, узнавание'),'word',one206,GRID206,'kr-q',8);
all206(1,'kr',T('One line, recall','Одна строка, вспоминание'),'gap',one206,GRID206,'kq-q',9);
const st206 = (id, name, vo) => add(P206[2], id, name, withVO({w:() => O206[0][0], ...vo}, () => q206('kq','word',two206,O206,'kg-q')('')));
st206('kt-rest',T('At rest: a key','Обычное: клавиша'),{});
st206('kt-press',T('Under a finger','Под пальцем'),{down:1});
st206('kt-wait',T('Waiting for the voice: the ring is on the speaker','Ждём голос: кольцо на динамике'),{down:1, st:'wait'});
st206('kt-read',T('The word is read','Слово звучит'),{down:1});
st206('kt-fail',T('It did not work: the reason is at the speaker','Не вышло: причина у динамика'),{st:'net'});
st206('kt-none',T('Nothing can read it: highlighted, not a key','Озвучить нечем: выделено, но не клавиша'),{off:1});
const TW206 = [['tangga',{RU:'лестница',EN:'ladder'}],['atap',{RU:'крыша',EN:'roof'}],['ember',{RU:'ведро',EN:'bucket'}],['tamu',{RU:'гость',EN:'guest'}]], AR206 = 'يقف الوافد طويلا أمام ذلك البيت القديم لأنه لا يعرف أحدا هناك بعد.';
all206(3,'kl',T('80 characters','80 символов'),'word',E.p80[0],W206(E.p80[1]),'kq-q',9);
all206(3,'kw',T('A word of 40 letters','Слово из 40 букв'),'gap',{...one206, tr:E.w40[0].tr},GRID206,'kq-q',9);
all206(3,'ka',T('Right to left','Справа налево'),'word',{...two206, tr:AR206},O206,'kq-q',9);
all206(3,'ks',T('Two letters in the translation','Перевод из двух букв'),'gap',{t:'# masuk.', tr:'Он.'},GRID206,'kq-q',9);
all206(4,'ke',T('Two letters','Две буквы'),'word',{t:'Besok kami pergi # pulau kecil itu.', tr:'Завтра мы едем на тот маленький остров.'},W206(['ke',{RU:'в, на, к',EN:'to'}],O129.grid),'kd-q',9);
all206(4,'kd',T('Twice in the sentence','Дважды в предложении'),'word',SEN.twice,TW206,'kp-q',9);
all206(4,'kp',T('A phrase on two lines','Фраза на двух строках'),'word',{t:'Nenek duduk di teras, # sambil minum teh manis.', tr:'Бабушка сидит на веранде, смотрит на дождь и пьёт сладкий чай.'},W206(['menonton hujan',{RU:'смотреть на дождь',EN:'to watch the rain'}]),'kf-q',9);
all206(4,'kf',T('A word of 40 letters','Слово из 40 букв'),'word',E.w40[0],W206(E.w40[1]),'kj-q',9);
all206(4,'kj',T('Japanese, no spaces','Японский, без пробелов'),'word',E.ja[0],[E.ja[1], ...E.ja[2]],'kb-q',9);
all206(4,'kb',T('Arabic','Арабский'),'word',E.ar[0],[E.ar[1], ...E.ar[2]],'kq-q',9);

/* ---------- touches ---------- */
let AREAS = 0;
const areas206 = () => { const p = document.querySelector('.bench .phone'); if (!p) return; p.querySelectorAll('.area206').forEach(a => a.remove()); if (!AREAS) return; const c = p.querySelector('.scroll'), C = c.getBoundingClientRect();
  p.querySelectorAll('.stn .tap').forEach(k => Key.areas(k).forEach(a => { const d = document.createElement('i'); d.className = 'area206'; d.style.cssText = `left:${a.l - C.left}px;top:${a.t - C.top + c.scrollTop}px;width:${a.r - a.l}px;height:${a.b - a.t}px`; c.append(d); })); };
const word206 = k => k.querySelector('.kt').textContent;
document.addEventListener('pointerdown', e => { if (all) return; const p = e.target.closest('.phone'); if (!p || e.target.closest('button,.dock,.top')) return; const k = Key.under(p, e.clientX, e.clientY); if (k) { if (!k.dataset.reads) Key.down(k); } });
addEventListener('pointercancel', Key.up); // the finger went on to scroll
document.addEventListener('click', e => { if (all) return; const p = e.target.closest('.phone'); if (!p || e.target.closest('button,.dock,.top')) return;
  const k = Key.under(p, e.clientX, e.clientY); if (k) return Key.read(k, word206(k));
  Key.up(); const c = e.target.closest('.cov.on'); if (c) Spill.flinch(c); });
document.addEventListener('contextmenu', e => { if (e.target.closest('.cov.on')) e.preventDefault(); });
const open206 = (phone, how = {}) => { Key.up(); if (all) return; if (!how.cut) Spill.leave(phone); areas206(); const id = one.id, k = phone.querySelector('.stn .tap'), later = (ms, f) => setTimeout(() => one.id === id && phone.isConnected && f(), ms / Ink.rate);
  if (!P206.includes(one.g) || how.cut) return;
  if (id === 'kt-wait') later(2600, () => nav({screen:'kt-read'}, {script:1}));
  else if (id === 'kt-read') Key.read(k, word206(k));
  else if (/^k[^t]-q$/.test(id) && k) Sound.speak(word206(k)); }; // the word sounds by itself (OPL-198), nothing on the screen shows it
const rest206 = [['-q',T('Question','Вопрос')],['-ok',T('Correct','Верно')],['-bad',T('Mistake','Ошибка')],['-idk',T('“I don’t know”','«Не знаю»')]], row206 = id => rest206.map(([s, n]) => [id + s, n]);
const inside206 = () => `<h2>${T('A sentence: ink and a word','Предложение: клякса и слово')}</h2><p>${T('Press the highlighted word, then the ink over the translation, then an answer. The phone is live: you can go through all the questions.','Нажмите на выделенное слово, потом на кляксу над переводом, потом на вариант ответа. Телефон живой: можно пройти все вопросы.')}</p>
  ${listB(RECOG, row206('kq'))}${listB(RECALL, row206('kg'))}
  ${listB(T('Translation in one line','Перевод в одну строку'), [['ko-q',RECOG],['ko-ok',T('After the answer','После ответа')],['kr-q',RECALL],['kr-ok',T('After the answer','После ответа')]])}
  ${listB(P206[2], [['kt-rest',T('At rest','Обычное')],['kt-press',T('Pressed','Нажатие')],['kt-wait',T('Waiting','Ожидание')],['kt-read',T('Being read','Чтение')],['kt-fail',T('Failure','Не вышло')],['kt-none',T('No voice','Озвучить нечем')]])}
  ${listB(P206[3], [['kl-q',T('80 characters','80 символов')],['kw-q',T('40 letters','40 букв')],['ka-q',T('Right to left','Справа налево')],['ks-q',T('Two letters','Две буквы')]])}
  ${listB(P206[4], [['ke-q',T('Two letters','Две буквы')],['kd-q',T('Twice','Дважды')],['kp-q',T('Two lines','Две строки')],['kf-q',T('40 letters','40 букв')],['kj-q',T('Japanese','Японский')],['kb-q',T('Arabic','Арабский')]])}
  <div class="opts2 gapv"><button data-areas aria-pressed="${!!AREAS}">${T('Show touch areas','Показать зоны нажатия')}</button><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`;
document.addEventListener('click', e => { const b = e.target.closest('[data-areas]'); if (!b) return; e.stopPropagation(); AREAS = !AREAS; b.setAttribute('aria-pressed', AREAS); areas206(); }, true);
