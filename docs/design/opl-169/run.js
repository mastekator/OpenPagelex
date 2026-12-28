/* ---------- runtime: draws the screen, the viewer and the panel beside the phone ---------- */
const root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
const paint = () => root.dataset.theme = q.get('theme') || (dark.matches ? 'dark' : 'light');
paint(); dark.onchange = () => { paint(); Ink.recolor(); Flow.recolor(); };
root.lang = ru ? 'ru' : 'en';
root.style.setProperty('--grow', +q.get('scale') || 1); root.style.fontSize = 17 * (+q.get('scale') || 1) + 'px';
if (q.get('w')) root.dataset.w = q.get('w');
const fresh = q.get('view') === 'new', all = fresh || q.get('view') === 'all', lab = q.get('view') === 'motion';
const find = () => S.find(s => s.id === q.get('screen')) || S.find(s => s.id === 'today');
let one = find();
const url = o => { const n = new URLSearchParams(q); n.delete('typed'); if (!('pick' in o) && 'screen' in o) n.delete('pick'); for (const k in o) o[k] ? n.set(k, o[k]) : n.delete(k); return '?' + n; };
const pick = (label, key, opts) => `<div role="group" aria-label="${label}">${opts.map(([v, t]) => `<a href="${url({[key]:v})}" data-key="${key}" data-v="${v}"${(q.get(key) || '') === v ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
// every control that flows: a button opens its screen and plays it once, then the phone is free to press. [button, what to do by hand, screen, script]
const LENS121 = [['one',T('One line','В одну строку')],['mix',T('A word, long translations','Слово и длинные переводы')],['','' + T('All in two lines','Все в две строки')],['note',T('Three lines, note, 3 languages','Три строки, заметка, 3 языка')],['edge',T('80 characters, 4 languages','80 знаков, 4 языка')],['rtl',T('Right to left','Справа налево')]];
const DEMOS = [];
const choiceOf = (title, key, list) => `<h3>${title}</h3><div class="seg121" role="group" aria-label="${title}">${list.map(([v, t]) => `<button data-set="${key}" data-v="${v}" aria-pressed="${(key === 'screen' ? one.id : q.get(key) || '') === v}">${t}</button>`).join('')}</div>`;
let demoAt = -1;
const spotSwitch = () => document.querySelector('.phone [data-calm]').scrollIntoView({block:'center'});
const flick = () => { const b = document.querySelector('.phone [data-calm]'); b.setAttribute('aria-checked', b.getAttribute('aria-checked') !== 'true'); Flow.wake(); };
const choose = b => { const was = b.parentElement.querySelector('.sel'); if (was === b) return; was.classList.remove('sel'); was.setAttribute('aria-checked', false); const tick = was.querySelector('.ti'); tick.classList.add('ti'); b.append(tick); b.classList.add('sel'); b.setAttribute('aria-checked', true); b.classList.toggle('ink0', Flow.on); Flow.spill(b); };
const pickOpt = i => () => { const b = document.querySelectorAll('.phone [data-opt]')[i], r = b.getBoundingClientRect(); Flow.touch(r.left + r.width * .3, r.top + r.height / 2); choose(b); };
const statesPanel = () => `<aside class="lab states s121">${inside()}</aside>`;
const NEW = NEW169;
const LIST = fresh ? S.filter(s => NEW.includes(s.id)) : S;
const steps = [['today',T('All ahead','Всё впереди')],['today-half',T('Half','Половина')],['today-few',T('Almost done','Почти всё')],['today-done',T('Done','Готово')]];
const group = (label, list) => `<div role="group" aria-label="${label}">${list.map(([id, t]) => `<a href="${url({view:lab ? 'motion' : '', screen:id})}" data-step="${id}"${!all && one.id === id ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const viewer = () => `${pick(T('Screens','Экраны'),'view',[['',T('One screen','Один экран')],['new',T('New ones','Новые')],['all',T('All screens','Все экраны')],['motion',T('Motion','Анимации')]])}${pick(T('Theme','Тема'),'theme',[['','System'],['light','Light'],['dark','Dark']])}${pick(T('Language','Язык'),'lang',[['','RU'],['en','EN']])}${pick(T('Phone','Телефон'),'os',[['','iPhone'],['android','Android'],['android3',T('Android, 3 buttons','Android, 3 кнопки')]])}${all || !lab && !DAY[one.id] && !/^done-/.test(one.id) ? '' : `<div><button data-tilt></button></div>`}${pick(T('Text size','Размер шрифта'),'scale',[['',T('Regular text','Обычный шрифт')],['1.5',T('Large text','Крупный шрифт')],['3.1',T('Largest','Самый крупный')]])}${pick(T('Width','Ширина'),'w',[['','393 × 852'],['375','375 × 667'],['320','320 × 568']])}${lab || one.g === TD && one.id !== 'today-done' ? group(T('Blot on Today','Клякса на «Сегодня»'),steps) : ''}`;
// a text: the same text stays where it was scrolled when only the voice changes; the card moves into the page when it would cover too much of it
const DOCK_MAX = .45;
const textOf = p => (p.querySelector('[data-text]') || {dataset:{}}).dataset.text;
const fitCard = p => { const c = p.querySelector('.dock .pl'), t = p.querySelector('.tx'); if (c && t && p.querySelector('.dock').offsetHeight > p.clientHeight * DOCK_MAX) t.after(c); };
let recT = 0;
const record = k => { clearTimeout(recT); recT = setTimeout(() => { if (one.id === k + '-wait') nav({screen:k + '-play'}, {script:1}); }, 7000); }; // here it always takes 7 seconds; the real time is not known yet
const aloud = p => { Sound.quiet(); const r = p.querySelector('[data-read]'); if (!r) return; const id = one.id, end = () => { if (one.id === id && !/-fail-/.test(id)) nav({screen:r.dataset.end}, {script:1}); };
  Sound.read([...p.querySelectorAll('main .read')].map(e => ({t:e.textContent, pitch:r.dataset.read === 'google' && e.closest('.rep') ? (e.closest('.r2') ? .6 : 1.35) : 1})), end); };
const translate = b => { TRON = b.getAttribute('aria-expanded') === 'true' ? 0 : 1; const p = b.closest('.phone'), c = p.querySelector('.scroll'), top = c.getBoundingClientRect().top + p.querySelector('.top').offsetHeight;
  const spot = [...p.querySelectorAll('main .read')].find(e => e.getBoundingClientRect().bottom > top) || p.querySelector('main .read'), y = spot.getBoundingClientRect().top; // the reply being read stays under the eyes
  p.querySelectorAll('.rtr').forEach(e => e.hidden = !TRON); b.textContent = TRL[TRON]; b.setAttribute('aria-expanded', !!TRON); c.scrollTop += spot.getBoundingClientRect().top - y; c.onscroll(); Flow.wake(); };
const render = () => { const typed = q.get('typed'), key = one.id.split('-')[0]; if (!typed || !TY[key]) return one.f(); const v = judge((TY[key].w || W[4])[0], typed); return (TY[key].w ? withW4(TY[key].w, () => typing(key, {ok:'good', synonym:'syn'}[v] || v, v === 'synonym' ? '' : typed))() : typing(key, {ok:'good', synonym:'syn'}[v] || v, v === 'synonym' ? '' : typed)); };
// bars get their material once something scrolls under them; a long answer opens with the panel in view
// one column, after an answer. The page moves by the empty space above the question. By more only for two reasons: a marked row would stay under the button,
// or the text is larger than ASK_KEEPS and the title of the panel would stay hidden. Never so far that the mark of the right answer goes under the bar
const ASK_KEEPS = 1.3;
// OPL-121. The page moves only as far as the end of the panel needs, at most to the word of the question: its label may leave, the word stays.
// When that is not enough (small phone, large text, a note): the marked rows, the title and the first line under it, and the tag "More" above the button
const restAt121 = (c, res) => {
  const y = e => e.getBoundingClientRect().top - c.getBoundingClientRect().top + c.scrollTop, head = c.querySelector('.top').offsetHeight, room = c.clientHeight - c.querySelector('.dock').offsetHeight, show = (e, air) => y(e) + e.offsetHeight + air - room;
  const most = c.scrollHeight - c.clientHeight, label = y(c.querySelector('.ask .wx')) - head - 12, cap = y(c.querySelector('.op.good')) - head - 14;
  if (most <= label) return most;
  return Math.min(most, cap, Math.max(0, label, ...[...c.querySelectorAll('.op.good,.op.bad')].map(e => show(e, 8)), show(res.querySelector(res.matches('.full') ? '.ans' : '.brief .tr>span,.hd'), 32)));
};
// the blot and the wave take the place that is free above the panel, and give it back when it is needed for text
const roomy = (c, res) => { const o = c.querySelector('.opts').getBoundingClientRect().bottom, free = Math.max(0, res.getBoundingClientRect().top - o - 20); res.style.setProperty('--act', Math.min(80, 72 + free) + 'px'); res.style.setProperty('--wave', Math.min(26, 8 + free) + 'px'); };
const restAt = (c, res) => {
  const y = e => e.getBoundingClientRect().top - c.getBoundingClientRect().top + c.scrollTop, room = c.clientHeight - c.querySelector('.dock').offsetHeight, show = (e, air) => y(e) + e.offsetHeight + air - room;
  const spare = y(c.querySelector('.ask')) - c.querySelector('.top').offsetHeight, marks = [...c.querySelectorAll('.op.good,.op.bad')].map(e => show(e, 8));
  const right = c.querySelector('.mk.good,.op.good'), cap = right ? y(right) - c.querySelector('.top').offsetHeight - 8 : Infinity;
  return Math.min(c.scrollHeight - c.clientHeight, cap, Math.max(0, spare, ...marks, SCALE > ASK_KEEPS || c.querySelector('.sen') ? show(res.querySelector('h2'), 4) : 0));
};
// a question with a sentence is taller. First the blot behind the button leaves, then the options get lower. The same before and after the answer
const PEEK = 84;
const fitSen = c => { const o = c.querySelector('.sen ~ .opts,.opts.col:not(.was)'); if (!o) return; const need = () => o.getBoundingClientRect().bottom - c.getBoundingClientRect().top + c.scrollTop + 8, room = c.clientHeight - c.querySelector('.dock').offsetHeight; c.classList.toggle('nopeek', need() + PEEK > room); c.classList.toggle('tight', !!c.querySelector('.sen') && need() > room); };
const bars = root => root.querySelectorAll('.scroll').forEach(c => { c.querySelectorAll('[data-trail]').forEach(e => Lv.trail(e)); fitCard(c.closest('.phone')); fitSen(c);
  c.onscroll = () => { c.classList.toggle('scrolled', c.scrollTop > 4); c.classList.toggle('more', c.scrollTop + c.clientHeight < c.scrollHeight - 4); }; c.onscroll();
  const spot = c.querySelector('[data-spot]'); if (spot) c.scrollTop = spot.offsetTop - c.clientHeight * .4; // the state this screen is about
  const res = c.querySelector('.res'); if (res && res.matches('.slim')) {
    c.scrollTop = restAt121(c, res); const top = c.getBoundingClientRect().top + c.querySelector('.top').offsetHeight, seen = e => e.getBoundingClientRect().top >= top;
    if (!seen(c.querySelector('.ask .wx'))) { res.classList.add('full'); c.scrollTop = restAt121(c, res); }
    placeTag(c, res, () => c.scrollTop = restAt121(c, res));
    roomy(c, res); const calm = c.onscroll, label = c.querySelector('.bub .sub'); (c.onscroll = () => { calm(); label.classList.toggle('gone1', !seen(label)); })(); return;
  }
  if (!res) return;
  const rest = () => { if (c.scrollHeight > c.clientHeight) c.scrollTop = c.querySelector('.opts.col,.sen ~ .opts') ? restAt(c, res) : Math.min(res.offsetTop - c.clientHeight * .3, c.scrollHeight); };
  rest(); placeTag(c, res, rest);
});

/* ---------- motion: what happens when a screen opens. Numbers are described in the design page, section "Motion" ---------- */
const EASE = 'cubic-bezier(.16,1,.3,1)', anims = new Set();
const move = (el, frames, duration, o = {}) => { if (!el || Ink.still && !o.soft) return; const a = el.animate(frames, {duration, easing:EASE, fill:'backwards', ...o}); a.playbackRate = Ink.rate; anims.add(a); a.finished.then(() => anims.delete(a), () => anims.delete(a)); return a; };
let from142 = null; // where the pressed button was, the drops start there
let shown = 1; // the share the Today blot was last drawn with
const cues = {
  good:c => { c.blot.at(.02, () => { c.blot.hop(330); c.blot.burst(4, 460, -1.2, 1.2, 6); }); if (c.pink) c.pink.at(.08, () => { c.pink.hop(210); c.pink.burst(2, 330, -.8, .8, 6); }); },
  bad:c => { c.blot.set(Ink.POSE.flat); c.blot.at(.42, () => { c.blot.set(Ink.POSE.bad); c.blot.kick(0, 160); }); },
  typo:c => { c.blot.at(.28, () => { c.blot.burst(1, 640, -1.1, -1.1, 9); }); }, // one drop is out of place and comes back
  idk:c => c.blot.hop(110)
};
// which scene is heard. A postponed card nods too, but it is not an answer, so it stays silent
const heard = (phone, from, to, launch, back) => {
  const cue = phone.querySelector('.char[data-cue]:not([data-cue=""])');
  return launch ? 'launch' : back ? 'more' : from > 1 ? (to ? 'session' : 'day') : /^er-(clean|last|all)$/.test(one.id) ? 'perfect' : /^er-?(fix|again|skip)?$/.test(one.id) ? 'result' : one.id.startsWith('listen-skip') ? '' : cue ? cue.dataset.cue : '';
};
const open_ = (phone, launch) => {
  const pool = phone.querySelector('.pool'), main = pool && pool.querySelector('.main .char'), to = main && +main.dataset.left, num = pool && pool.querySelectorAll('.num,.late1');
  const from = main && shown > to ? blotScale(shown) / blotScale(to) : 1, was = shown;
  if (main) { shown = to; if (from > 1) main.dataset.from = from; if (launch || !was && to) main.dataset.side = 720; }
  const name = heard(phone, from, to, launch, main && !was && to), tag = phone.querySelector('.lvt'); Sound.scene(name);
  Feel.scene(FEEL[name] ? name === 'good' && tag && +tag.dataset.to > +tag.dataset.from ? 'good+' : name : '');
  const ear = phone.querySelector('.say[data-say]'); if (ear) Sound.speak(ear.dataset.say); // a Listen card reads its word at once
  growTag(phone);
  Ink.enter(phone, c => {
    if (main) {
      const b = c.blot, place = [b.x, b.y]; b.settle();
      if (launch) {
        num.forEach(n => n.style.opacity = 0);
        b.at(1.8, () => { b.mount(b.slot); b.hot = 1; }); // the start needs a canvas as large as the screen, the rest does not
        const u = 120 / b.px; b.gather(235 * u, 330 * u, b.pose, () => num.forEach(n => { n.style.opacity = ''; move(n, [{opacity:0, transform:'scale(.8)'}, {opacity:1, transform:'none'}], 260); }));
        [c.pink, c.amber].forEach((x, i) => { x.s = x.size = 0; x.at(.5 + i * .1, () => { x.size = 1; x.sv = 3; x.hot = 1; }); });
        if (!to) { b.drops = b.drops.filter(d => !d.home); b.at(.95, () => b.satellites(true)); }
      } else if (!was && to) { // the day goes on: more cards were taken
        const m = main.getBoundingClientRect(), p = phone.getBoundingClientRect(), k = 120 / b.px, end = b.pose, at = from142 ? [(from142.x - (m.left - p.left + m.width / 2)) * k, (from142.y - (m.top - p.top + m.height / 2)) * k] : [0, 100];
        num.forEach(n => n.style.opacity = 0);
        b.pose = Ink.day(0); b.satellites(true); b.settle(); [b.x, b.y] = place; b.drops.forEach(d => ['x','y','r'].forEach(v => d[v] *= blotScale(0) / blotScale(to))); b.satellites(false); // the happy star stays as it was until the first drop arrives, its own drops come home
        b.fill(blotScale(0) / blotScale(to), 5, ...at, got => got === 1 && b.set(end), () => num.forEach(n => { n.style.opacity = ''; move(n, [{opacity:0, transform:'scale(.8)'}, {opacity:1, transform:'none'}], 260); }));
        b.at(1.8, () => { b.mount(b.slot); b.hot = 1; }); [c.pink, c.amber].forEach((x, i) => x.at(.3 + i * .12, () => x.hop(160)));
      } else if (from > 1) {
        const end = b.pose; b.s = b.size = from; b.drops = []; b.pose = Ink.day(was, was < .75); Object.assign(b.p, b.pose); b.at(.1, () => b.set(end)); b.drain(from, was - to > .3 ? 5 : 4, to ? 96 : 62); // beside the number, or above the headline
        [c.pink, c.amber].forEach((x, i) => { x.settle(); x.at(.5 + i * .12, () => x.hop(to ? 90 : 260)); });
        num.forEach(n => move(n, [{opacity:0}, {opacity:1}], 250, {delay:120}));
        if (!to) b.at(.8, () => { b.hop(380); b.burst(4, 430, -1.3, 1.3, 6); b.satellites(true); });
      }
      return;
    }
    const cue = phone.querySelector('.char[data-cue]:not([data-cue=""])'); if (cue) { if (c.blot && c.blot.fresh) { c.blot.s = .35; c.blot.y = 70; } return cues[cue.dataset.cue](c); }
    if (phone.querySelector('.ask')) { c.pink.kick(1.6, 260); c.pink.hop(70); } // a new question
  });
};
// A new screen without reloading the page: the characters stay alive and flow into their new places
const show = (o = {}) => {
  Flow.leave(); const old = document.querySelector('body .phone'), more = old && old.querySelector('.morec .btn'), mr = more && more.getBoundingClientRect(), list0 = old && old.querySelector('.pool ~ h2'), y142 = list0 && list0.getBoundingClientRect().top; from142 = mr && {x:mr.left + mr.width / 2 - old.getBoundingClientRect().left, y:mr.top + mr.height / 2 - old.getBoundingClientRect().top};
  const at0 = old ? old.querySelector('.scroll').scrollTop : 0, had = old && old.querySelector('.sheet'), was = one, leftBy = old && old.isConnected ? Ink.leave(old) : null, res = old && old.querySelector('.res'), box = old && old.getBoundingClientRect(), tone = res && {top:res.getBoundingClientRect().top - box.top, css:getComputedStyle(res).backgroundColor, wave:WAVE};
  one = find(); document.querySelector('.viewer').innerHTML = viewer(); tiltButton(); marks();
  const t = document.createElement('template'); t.innerHTML = render(); const phone = t.content.firstElementChild, kept = textOf(old) && textOf(old) === textOf(phone) ? old.querySelector('.scroll').scrollTop : 0; const inks = trailsOf(old); old.replaceWith(phone); bars(phone); flowTrails(phone, inks); if (kept) { phone.querySelector('.scroll').scrollTop = kept; } const openWord = old.querySelector('.ov[data-live]'); if (openWord && textOf(old) === textOf(phone)) { const w = old.querySelector('mark.on'), i = [...old.querySelectorAll('mark')].indexOf(w); phone.querySelectorAll('mark')[i].classList.add('on'); phone.append(openWord); }
  const play = !phone.matches('.work'), same = was.id.split('-')[0] === one.id.split('-')[0];
  Flow.enter(phone, {fresh:o.cut ? 0 : had ? 'same' : 1}); if (o.launch || one.id === was.id) Flow.wake();
  open_(phone, o.launch); aloud(phone);
  // focus: the result, or the start of the new screen; the viewer keeps its own button
  const spot = o.step ? document.querySelector(`[data-step="${o.step}"]`) : mr && phone.querySelector('.num') || phone.querySelector('.res h2, [data-typed]') || phone.querySelector('h1, .wx, .bub p'); if (spot && !o.script) { if (!spot.matches('a,input')) spot.tabIndex = -1; spot.focus({preventScroll:true}); }
  if (!all && !o.step && innerWidth <= 860) document.querySelector('.bench').scrollIntoView();
  if (o.launch || o.cut || Ink.still) return;
  const list1 = mr && phone.querySelector('.pool ~ h2'); if (list1) { const d = y142 - list1.getBoundingClientRect().top; if (d) phone.querySelectorAll('.pool ~ h2, .pool ~ .les').forEach(n => move(n, [{transform:`translateY(${d}px)`}, {transform:'none'}], 420)); } if (list1) phone.querySelectorAll('.pool ~ .sub').forEach(n => move(n, [{opacity:0}, {opacity:1}], 250, {delay:250})); // the lessons move to their new place
  // the old answer panel runs down behind the new question; the pressed button sinks after it. Nothing here takes touches
  if (tone && !phone.querySelector('.res')) { const g = document.createElement('div'); g.className = 'ghost'; g.setAttribute('aria-hidden', 'true'); g.style.cssText = `top:${tone.top}px;--rb:${tone.css}`; g.innerHTML = tone.wave; phone.prepend(g); const a = move(g, [{transform:'none'}, {transform:'translateY(100%)'}], 320, {easing:'cubic-bezier(.5,0,.8,.5)', fill:'forwards'}); a.finished.then(() => g.remove(), () => {}); }
  if (leftBy) { const {c, x, y} = leftBy; c.style.left = x + 'px'; c.style.top = y + 'px'; c.className = 'skin gone'; phone.prepend(c); const a = move(c, [{transform:'none', opacity:1}, {transform:'translateY(26px) scale(.72,.5)', opacity:0}], 260, {easing:'ease-in', fill:'forwards'}); a.finished.then(() => c.remove(), () => {}); }
  const panel = phone.querySelector('.res');
  if (panel && panel.matches('.slim')) { const y = phone.querySelector('.scroll').scrollTop - at0; if (y) phone.querySelectorAll('.ask,.opts').forEach(n => move(n, [{transform:`translateY(${y}px)`}, {transform:'none'}], 420)); } // the page moves together with the panel, it does not jump
  if (panel) { move(panel, [{transform:'translateY(56px)'}, {transform:'none'}], 420); move(panel.querySelector('.wave'), [{transform:'translateX(-50%)'}, {transform:'none'}], 1100); }
  else if (play && !same) phone.querySelectorAll('.bub,.opts,.field').forEach((n, i) => move(n, [{transform:`translate(${i ? 0 : 18}px,${i ? 22 : 0}px)`, opacity:.2}, {transform:'none', opacity:1}], 300 + i * 60));
};
// before: the panel only slides up, as in the app today
const marks = () => panel121();
const panel121 = () => { const p = document.querySelector('.s121'); if (!p) return; const f = p.contains(document.activeElement) && document.activeElement, id = b => JSON.stringify(b.dataset); p.innerHTML = inside(); const n = f && [...p.querySelectorAll('button')].find(b => id(b) === id(f)); if (n) n.focus({preventScroll:true}); };
const nav = (o, how = {}) => { history[how.script ? 'replaceState' : 'pushState'](null, '', url({view:lab ? 'motion' : '', ...o})); q = new URLSearchParams(location.search); show(how); };

/* ---------- motion lab ---------- */
let run = 0; // a new button cancels the script of the previous one
const wait = ms => new Promise(r => setTimeout(r, ms / Ink.rate));
const script = async list => { const me = demo = ++run; for (const x of list) { if (me !== run) return; if (typeof x === 'number') await wait(x); else x(); } if (me === run) { demo = -1; Ink.letGo(); } };
const cut = (screen, before = 1) => () => { shown = before; nav({screen}, {cut:1, script:1}); }, to = screen => () => nav({screen}, {script:1});
const pressIt = sel => () => { const b = document.querySelector('.phone ' + sel), r = b.getBoundingClientRect(); Flow.touch(r.left + r.width * .35, r.top + r.height * .5); Ink.press(b, r.left + r.width * .35, r.top + r.height * .5); };
/* ---------- tilt: the mouse on a computer, the sensor on a phone. The app needs no permission and no button ---------- */
const mouse = matchMedia('(hover:hover) and (pointer:fine)').matches, HOLD = 45; // degrees, the usual way to hold a phone
let tilt = sessionStorage.getItem('tilt') ?? (mouse && lab ? 'on' : ''), demo = -1; // tilt: '' | on | no (the browser gave no sensor). demo: a scene of the lab moves the phone
const tiltButton = () => { const b = document.querySelector('[data-tilt]'); if (!b) return; b.disabled = Ink.still; b.setAttribute('aria-pressed', tilt === 'on' && !Ink.still);
  b.textContent = Ink.still ? T('Tilt is off: Reduce Motion is on','Наклон выключен: включено «Уменьшение движения»') : tilt === 'no' ? T('No sensor. Try again','Нет датчика. Ещё раз') : mouse ? T('Tilt with the mouse','Наклон мышью') : tilt ? T('Tilt is on','Наклон включён') : T('Turn on tilt','Включить наклон'); };
const setTilt = v => { tilt = v; sessionStorage.setItem('tilt', v === 'no' ? '' : v); tiltButton(); };
const sensor = e => { if (e.beta != null && demo !== run) Ink.hold(e.beta, e.gamma); };
const level = () => { Ink.letGo(); Ink.hold(HOLD, 0); };
const overMouse = e => { if (tilt !== 'on' || demo === run || e.pointerType !== 'mouse') return; if (!Ink.held) level(); const r = document.querySelector('.phone').getBoundingClientRect(), k = (v, a, size) => Math.min(1, Math.max(-1, (v - a - size / 2) / size * 2)); Ink.hold(HOLD + 25 * k(e.clientY, r.top, r.height), 35 * k(e.clientX, r.left, r.width)); };
const tiltOff = () => { removeEventListener('deviceorientation', sensor); Ink.hold(HOLD, 0); Ink.letGo(); setTilt(''); };
const tiltOn = async () => {
  if (mouse) { setTilt('on'); return level(); }
  try { const D = window.DeviceOrientationEvent; if (D && D.requestPermission && await D.requestPermission() !== 'granted') throw 0; } catch { return setTilt('no'); }
  Ink.letGo(); addEventListener('deviceorientation', sensor);
  const first = await Promise.race([new Promise(r => addEventListener('deviceorientation', e => r(e.beta != null), {once:true})), new Promise(r => setTimeout(r, 1000))]); // a browser may grant access and send nothing
  first ? setTilt('on') : (removeEventListener('deviceorientation', sensor), setTilt('no'));
};
const lean = (x, y) => () => Ink.hold(HOLD + y, x), sway = [lean(-25, 0), 1100, lean(25, 0), 1100, lean(0, -22), 1000, lean(0, 22), 1000, lean(0, 0), 700];

const LAB = [
  [T('App start','Запуск приложения'), [() => { shown = 1; nav({screen:'today'}, {launch:1, script:1}); }]],
  [T('App start in the evening','Запуск вечером'), [() => { nav({screen:'today-few'}, {launch:1, script:1}); }]],
  [T('After a session: half','После сессии: половина'), [cut('today'), 500, to('today-half')]],
  [T('After a session: almost done','После сессии: почти всё'), [cut('today-half', .5), 500, to('today-few')]],
  [T('All done for today','На сегодня всё'), [cut('today-few', .125), 500, to('today-done')]],
  [T('Correct','Верно'), [cut('review-q'), 600, to('review-ok')]],
  [T('Mistake','Ошибка'), [cut('review-q'), 600, to('review-bad')]],
  [T('Typo','Опечатка'), [cut('type-filled'), 600, to('type-typo')]],
  [T('I don’t know','Не знаю'), [cut('review-q'), 600, to('review-idk')]],
  [T('Next question','Следующий вопрос'), [cut('review-ok'), 700, to('recall-q')]],
  [T('Press the big button','Нажатие большой кнопки'), [cut('today'), 400, pressIt('.btn.p'), 260, () => Ink.release()]],
  [T('Touch the blot','Касание кляксы'), [cut('today'), 400, () => { const c = document.querySelector('.main .char'), r = c.getBoundingClientRect(); Ink.poke(c, r.left + r.width * .85, r.top + r.height * .3); }]],
  [T('Tilt the phone','Наклон телефона'), [cut('today'), level, 500, ...sway]],
  [T('Tilt on a question','Наклон на вопросе'), [cut('review-q'), level, 500, ...sway]],
  [T('Tilt while the blot shrinks','Наклон, пока клякса уменьшается'), [cut('today'), level, 400, lean(-25, 0), 700, to('today-half'), 600, lean(25, 0), 1100, lean(0, 0), 700]],
  [T('Interrupt: five screens in a row','Прервать: пять экранов подряд'), [cut('review-q'), 500, to('review-ok'), 170, to('recall-q'), 170, to('recall-bad'), 170, to('listen-q'), 170, to('listen-ok')]]
];
const labPanel = () => `<aside class="lab"><h2>${T('Motion','Анимации')}</h2><p>${T('Press a button. The phone also works by touch.','Нажмите кнопку. Телефон рядом тоже живой: его можно нажимать.')}</p>
  <div class="cues">${LAB.map(([n], i) => `<button data-lab="${i}">${n}</button>`).join('')}</div>
  <div class="opts2"><div role="group" aria-label="${T('Speed','Скорость')}">${[[1,T('Normal','Обычно')],[.25,T('4× slower','В 4 раза медленнее')],[.1,T('10× slower','В 10 раз медленнее')]].map(([v, t]) => `<button data-rate="${v}" aria-pressed="${v === 1}">${t}</button>`).join('')}</div>
  <button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшение движения')}</button></div>
  <p class="meter" aria-live="off"></p></aside>`;
const meter = () => { const m = document.querySelector('.meter'), s = Ink.stats(), f = v => v.toFixed(2).replace('.', ru ? ',' : '.'); m.textContent = T(`App work per frame, without the graphics chip: ${f(s.avg)} ms on average, 95% under ${f(s.p95)} ms, the longest is ${f(s.max)} ms. The limit for 120 fps is 8 ms. This screen shows ${Math.round(s.fps)} fps.`, `Работа программы на один кадр, без видеочипа: в среднем ${f(s.avg)} мс, 95% кадров быстрее ${f(s.p95)} мс, самый долгий ${f(s.max)} мс. Предел для 120 кадров в секунду — 8 мс. Этот экран показывает ${Math.round(s.fps)} кадров в секунду.`); };

// a gallery draws the controls of a screen when it comes near
const near = new IntersectionObserver(l => l.forEach(e => { if (e.isIntersecting) { near.unobserve(e.target); Flow.enter(e.target, {still:1}); } }), {rootMargin:'300px'});
const soundState = () => document.querySelectorAll('.phone [data-tone]').forEach(b => b.setAttribute('aria-checked', b.dataset.tone === Sound.set));

Ink.still = less.matches || own(); less.onchange = () => calm(less.matches || own());
// switching in the middle of a movement: everything goes to its final state at once
// the page has to read it before a screen is drawn, so the choice lives in the tab
const setBefore = v => { BEFORE = v; sessionStorage.setItem('before', v ? 1 : ''); document.querySelectorAll('[data-before]').forEach(b => b.setAttribute('aria-pressed', !!b.dataset.before === v)); };
function calm(on) { anims.forEach(a => a.finish()); document.querySelectorAll('.num,.late1').forEach(n => n.style.opacity = ''); Ink.still = on; root.toggleAttribute('data-still', on); Flow.wake(); const b = document.querySelector('button[data-still]'); if (b) b.setAttribute('aria-pressed', on); tiltButton(); }
root.toggleAttribute('data-still', Ink.still);
document.body.innerHTML = `<nav class="viewer" aria-label="${T('Prototype viewer','Просмотр прототипа')}">${viewer()}</nav>` + (all ? `<div class="gal">${LIST.map((s,i)=>`${i&&LIST[i-1].g===s.g?'':`<h2>${s.g}</h2>`}<figure id="${s.id}"><figcaption><a href="${url({view:'',screen:s.id})}">${s.name}</a> <span>${s.id}</span></figcaption>${s.f()}</figure>`).join('')}</div>` : lab ? `<div class="bench">${render()}${labPanel()}</div>` : `<div class="bench"><p class="first169">${T('Press the scenes under the phone and listen. The picture shakes where your phone will vibrate.','Нажимайте сцены под телефоном и слушайте. Картинка вздрагивает там, где телефон будет вибрировать.')}</p>${render()}${statesPanel()}</div>`);
soundState();
bars(document);
if (all) { Ink.gallery(document); document.fonts.ready.then(() => document.querySelectorAll('.gal .phone').forEach(p => near.observe(p))); if (q.get('screen')) document.getElementById(one.id).scrollIntoView(); }
else { Flow.enter(document.querySelector('.phone')); document.fonts.ready.then(() => { Flow.leave(); document.querySelectorAll('.phone canvas.flow').forEach(c => c.remove()); Flow.enter(document.querySelector('.phone')); }); // drops flow together when the app starts, not when the viewer panel reloads the page
  const quiet = sessionStorage.getItem('quiet'); sessionStorage.removeItem('quiet'); if (DAY[one.id]) shown = share(one.id);
  open_(document.querySelector('.phone'), DAY[one.id] && !quiet && !Ink.still);
  onpopstate = () => { ++run; q = new URLSearchParams(location.search); show({cut:1}); };
}
tiltButton(); if (!all) marks(); if (!all) { addEventListener('pointermove', overMouse); document.documentElement.addEventListener('pointerleave', () => { if (mouse && tilt === 'on' && demo !== run) Ink.hold(HOLD, 0); }); if (tilt && !mouse) tiltOn(); }
if (lab) setInterval(meter, 1000);
// the card changes in place, so the list does not jump; only the end draws the whole screen, because of the blot
if (!all) setInterval(() => {
  const slot = document.querySelector('.phone [data-dl]'); if (!job || job.end || one.id !== 'dl' || !slot) return;
  const s = jobAt(); if (s.n >= N4) return show({script:1, cut:1});
  const kind = s.left ? 'wait' : 'run'; if (slot.dataset.kind !== kind) { slot.dataset.kind = kind; slot.querySelector('[data-live]').innerHTML = s.left ? inWait(s.n, N4, s.left) : inRun(s.n, N4); Flow.leave(); Flow.enter(document.querySelector('.phone')); }
  const [full, now] = slot.querySelectorAll('.bar i'), left = slot.querySelector('[data-left]'); full.style.width = s.n / N4 * 100 + '%'; now.style.width = Math.min(STEP, N4 - s.n) / N4 * 100 + '%'; Flow.wake();
  slot.querySelector('.bar').setAttribute('aria-valuenow', s.n); slot.querySelector('.bar').setAttribute('aria-valuetext', ofAll(s.n, N4)); slot.querySelector('[data-n]').textContent = ofAll(s.n, N4) + '.'; if (left) left.textContent = clock(s.left);
}, 200);

document.addEventListener('input', e => {
  if (e.target.matches('[data-filter]')) { const p = e.target.closest('.phone'), t = e.target.value.trim().toLowerCase(), g = e.target.nextElementSibling; let n = 0; g.querySelectorAll('[data-name]').forEach(b => { b.hidden = !b.dataset.name.toLowerCase().includes(t); n += !b.hidden; }); g.hidden = !n; p.querySelector('[data-none]').hidden = !!n; return; }
  const sh = e.target.closest('.sheet'); if (sh) sh.dataset.edited = 1; if (!e.target.matches('[data-typed]')) return; const b = e.target.closest('.phone').querySelector('[data-check]'), on = !!e.target.value.trim(); b.disabled = !on; b.classList.toggle('p', on); b.classList.toggle('off', !on); });
document.addEventListener('keydown', e => { if ((e.key === 'Enter' || e.key === ' ') && e.target.matches('mark')) { e.preventDefault(); return e.target.click(); } if (e.key === 'Enter' && e.target.matches('[data-typed]')) e.target.closest('.phone').querySelector('[data-check]').click(); });
document.addEventListener('pointerdown', e => {
  if (all) return; Flow.touch(e.clientX, e.clientY); const b = e.target.closest(Flow.on ? '.phone :is(.btn.p,.btn.s,button.op,.say)' : '.phone:not(.work) .btn.p'), c = e.target.closest('.main,.char');
  if (b) Ink.press(b, e.clientX, e.clientY); else if (c) { Ink.poke(c.matches('.char') ? c : c.querySelector('.char'), e.clientX, e.clientY); if (!Ink.still) Feel.scene('touch'); }
});
for (const n of ['pointerup','pointercancel']) document.addEventListener(n, () => Ink.release());
document.addEventListener('click', e => {
  const v = e.target.closest('.viewer a');
  if (v) {
    if (v.dataset.step && !all) { e.preventDefault(); ++run; return nav({screen:v.dataset.step}, {step:v.dataset.step}); }
    sessionStorage.setItem('quiet', 1);
    if (all && v.dataset.key) { // keep the place in the gallery: remember the current screen or the first visible one
      const f = [document.getElementById(one.id), ...document.querySelectorAll('figure')].find(f => { const r = f.getBoundingClientRect(); return r.bottom > innerHeight / 2 && r.top < innerHeight; });
      if (scrollY > 200 && f) { e.preventDefault(); location = url({screen:f.id, [v.dataset.key]:v.dataset.v}); }
    }
    return;
  }
  if (e.target.closest('.phone')) demoAt = -1;
  const mor = e.target.closest('[data-more]'); if (mor) { const c = mor.closest('.scroll'); return void c.scrollTo({top:c.scrollHeight, behavior:Ink.still ? 'auto' : 'smooth'}); }
  if (e.target.closest('[data-tilt]')) return void (tilt === 'on' ? tiltOff() : tiltOn());
  const loud = e.target.closest('[data-sounds]'); // turning sounds on plays one at once
  if (loud) { Sound.on = loud.getAttribute('aria-checked') !== 'true'; loud.setAttribute('aria-checked', Sound.on); Flow.wake(); Sound.scene(Sound.on ? 'good' : ''); return soundState(); }
  const tone = e.target.closest('[data-tone]'); // the choice is heard at once, the chosen one too
  if (tone) { document.querySelectorAll('.ink0').forEach(x => x.classList.remove('ink0')); if (Flow.on && tone.getAttribute('aria-checked') !== 'true') tone.classList.add('ink0'); Sound.set = tone.dataset.tone; Sound.scene('good'); return soundState(); }
  const card95 = e.target.closest('[data-opt]');
  if (card95) { choose(card95); const v = card95.dataset.opt; if (LENS[v]) LEN = v; else if (NAMEK[v]) KIND = v; card95.closest('.phone').querySelector('[data-kindgo]').dataset.go = goNew(); return; }
  const trb = e.target.closest('[data-tr]'); if (trb) return translate(trb);
  const word = e.target.closest('[data-word]'); if (word) { const p = word.closest('.phone'); p.querySelectorAll('mark.on').forEach(x => x.classList.remove('on')); word.classList.add('on'); p.insertAdjacentHTML('beforeend', wordSheet((word.closest('[data-w5]') ? W5 : W)[word.dataset.word], textOf(p))); const o = p.lastElementChild; o.dataset.live = 1; o.querySelector('[data-shut]').focus({preventScroll:true}); return; }
  const shut = e.target.closest('[data-shut]') || e.target.matches('.ov[data-live]') && e.target; if (shut && shut.closest('.ov').dataset.live) { const p = shut.closest('.phone'), was = p.querySelector('mark.on'); shut.closest('.ov').remove(); was.classList.remove('on'); return was.focus({preventScroll:true}); }
  const hushed = e.target.closest('[data-hush]'); if (hushed) { const p = hushed.closest('.phone'); hushed.closest('.pl').remove(); p.querySelector('.scroll').onscroll(); return; }
  const voice = e.target.closest('[data-say]'); if (voice && !all) return Sound.speak(voice.dataset.say);
  const calmer = e.target.closest('[data-calm]');
  if (calmer) { const on = calmer.getAttribute('aria-checked') !== 'true'; calmer.setAttribute('aria-checked', on); sessionStorage.setItem('calm', on ? 1 : ''); return calm(on || less.matches); }
  if (e.target.closest('[data-sysback]')) { // the system Back closes the top layer first, then the screen
    const p = e.target.closest('.phone'), o = [...p.querySelectorAll('.ov')].pop(), t = o ? o.querySelector('[data-shut]') || o.querySelector('.nav [data-go]') || [...o.querySelectorAll('.btn.q[data-go]')].pop() : p.querySelector('.nav [data-go]');
    return t ? t.click() : all || history.back();
  }
  const l = e.target.closest('.lab button:not([data-go])');
  if (l) {
    if (l.dataset.lab) { Ink.reset(); if (innerWidth <= 860) document.querySelector('.bench').scrollIntoView(); return void script(LAB[l.dataset.lab][1]); }
    if (l.dataset.rate) { Ink.rate = +l.dataset.rate; anims.forEach(a => a.playbackRate = Ink.rate); document.querySelectorAll('[data-rate]').forEach(b => b.setAttribute('aria-pressed', b === l)); return; }
    if (l.dataset.demo) { const [, , screen, play] = DEMOS[demoAt = +l.dataset.demo]; job = null; have = 7; shown = 1; if (innerWidth <= 860) document.querySelector('.bench').scrollIntoView(); return void script([() => nav({screen}, {cut:1}), ...(play ? play() : [])]); }
    if (l.dataset.set) return nav({screen:/^[cl][qrl]-/.test(one.id) ? one.id : 'lq-ok', [l.dataset.set]:l.dataset.v}, {step:0});
    if (l.dataset.before != null) { setBefore(!!l.dataset.before); return show({script:1, cut:1}); }
    if (l.matches('[data-slow]')) { Ink.rate = Ink.rate === 1 ? .25 : 1; anims.forEach(a => a.playbackRate = Ink.rate); return l.setAttribute('aria-pressed', Ink.rate !== 1); }
    ++run; return calm(!Ink.still);
  }
  const c = e.target.closest('[data-check]');
  if (c) return all ? document.getElementById(c.dataset.check + '-typo').scrollIntoView({behavior:'smooth'}) : (++run, nav({screen:c.dataset.check + '-q', typed:c.closest('.phone').querySelector('[data-typed]').value}));
  const b = e.target.closest('[data-go]'); if (!b) return;
  if (!/^(text|dlg|ser)/.test(b.dataset.go)) TRON = 0;
  if (/^(text-new|ser-new-more)$/.test(b.dataset.go)) { KIND = 'text'; LEN = 'short'; } if (b.dataset.go === 'ser-new') { KIND = 'text'; LEN = 'series'; }
  if (b.dataset.rec && !all) record(b.dataset.rec);
  if (!all) { // the live download
        if (b.matches('[data-dl-cancel]')) { have = job ? jobAt().n : 42; job = null; }
    if (b.dataset.go === 'dl-gone') { job = null; have = N4; }
    if (b.dataset.dlStart) { job = {from:+b.dataset.dlStart, t0:Date.now()}; return nav({screen:'dl'}); }
  }
  const goal = b.dataset.dirty && b.closest('.sheet').dataset.edited ? b.dataset.dirty : b.dataset.go, fig = all && document.getElementById(goal);
  if (fig) return fig.scrollIntoView({behavior:'smooth',inline:'center'});
  if (all) return void (location = url({view:'', screen:goal}));
  if (b.dataset.pick) { sessionStorage.setItem(b.dataset.pick, b.dataset.name); MODEL = picked('m', REC[0]); VMODEL = picked('vm', VREC[0]); }
  const me = ++run; if (!b.dataset.via) return nav({screen:goal, ...(b.dataset.pick121 ? {pick:b.dataset.pick121} : {})});
  nav({screen:b.dataset.via}); setTimeout(() => { if (run !== me || one.id !== b.dataset.via) return; nav({screen:goal}, {script:1}); if (b.matches('[data-again]')) Sound.speak(W[0][0]); }, 1100); // the list takes a moment
});
// self-check: every link leads to a real screen, ids are unique, the blot only gets smaller
document.querySelectorAll('[data-go]').forEach(b => console.assert(S.some(s => s.id === b.dataset.go), 'dead link', b.dataset.go));
console.assert(new Set(S.map(s => s.id)).size === S.length, 'duplicate screen id');
console.assert(blotScale(share('today')) === blotScale(share('today-200')) && blotScale(.5) > blotScale(.125) && blotScale(.125) > blotScale(0) && share('today-added') === share('today-half'), 'blot scale');
