/* ---------- OPL-169: what the hand feels and what the ear hears together with the blots.
   FEEL is the whole table of the vibration: [ms from the first frame of the scene, touch, strength 0..1]. To change the vibration, change these numbers only.
   soft: round and wide, like a finger in ink. crisp: short and clear, like a tap on wood ---------- */
const JOY = [[0,'crisp',.6],[120,'crisp',.75],[250,'crisp',1]], later = (list, ms) => list.map(([t, ...a]) => [t + ms, ...a]);
const FEEL = {
  launch:[[335,'soft',.25],[410,'soft',.25],[485,'soft',.3],[550,'soft',.3],[620,'soft',.65]], // drops join, the last one closes the shape
  more:[[335,'soft',.25],[410,'soft',.32],[485,'soft',.4],[550,'soft',.48],[620,'soft',.6]],   // one rise: every touch is stronger
  session:[[470,'soft',.5],[600,'soft',.4],[730,'soft',.32],[860,'soft',.25]],                 // drops reach the ground
  day:later(JOY, 800), perfect:later(JOY, 20),                                                // jump, way up, landing
  good:[[20,'crisp',.6]], typo:[[20,'crisp',.3]], bad:[[20,'soft',.8]],
  grew:[[640,'crisp',.4]],                                                                   // added to "good" when the drop reaches the mark of the level
  wait:[[0,'crisp',.8]], voiced:[[20,'crisp',.6]], stopped:[[0,'crisp',.8]],
  touch:[[0,'soft',.3]], sample:[[20,'crisp',.6]]
};
// Reduce Motion: one short touch at once. None: nothing moves on the screen either
const FEEL_STILL = {launch:[], grew:[], touch:[], more:[[0,'soft',.6]], session:[[0,'soft',.5]], day:[[0,'crisp',1]], perfect:[[0,'crisp',1]], good:[[0,'crisp',.6]], typo:[[0,'crisp',.3]], bad:[[0,'soft',.8]], voiced:[[0,'crisp',.6]]};
// a phone that can only switch the motor on and off: one signal, [ms from the first frame, length in ms]. The length replaces the strength
const FEEL_WEAK = {launch:[620,30], more:[620,30], session:[470,25], day:[800,100], perfect:[20,100], good:[20,30], typo:[20,20], bad:[20,60], grew:[640,20], wait:[0,40], voiced:[20,30], stopped:[0,40], touch:[0,20], sample:[20,30]};

const Feel = (() => {
  let timers = [], until = 0, last = 'launch', t0 = 0, plan = [], weak = sessionStorage.getItem('weak') === '1';
  const of = name => name === 'good+' ? [...Feel.of('good'), ...Feel.of('grew')] : weak
    ? (Ink.still ? (FEEL_STILL[name] || FEEL[name]).length ? [[0, 'on', FEEL_WEAK[name][1]]] : [] : [[FEEL_WEAK[name][0], 'on', FEEL_WEAK[name][1]]])
    : Ink.still && FEEL_STILL[name] || FEEL[name];
  // a browser on an iPhone cannot vibrate, so the picture of the phone starts. An Android browser gives the one signal of a weak phone
  const beat = ([, kind, k]) => {
    const p = document.querySelector('.bench .phone'), a = kind === 'on' ? .2 + k / 125 : k, d = 2 + a * 11, wide = kind === 'soft';
    if (p) p.animate([{transform:'none'}, {transform:`translateX(${wide ? d * .7 : d}px)`}, {transform:`translateX(${-d * .7}px)`}, {transform:'none'}], {duration:wide ? 130 : 80});
  };
  return {
    of, get weak() { return weak; }, set weak(v) { weak = v; sessionStorage.setItem('weak', v ? 1 : ''); },
    get on() { return sessionStorage.getItem('novibro') !== '1'; }, set on(v) { sessionStorage.setItem('novibro', v ? '' : '1'); if (!v) this.scene(''); },
    get last() { return last; }, pick(name) { this.scene(''); last = name; t0 = -1e9; track(); }, get t() { return (performance.now() - t0) * Ink.rate; },
    // a new scene cancels what has not started yet. The touch of a finger is the weakest and gives way
    scene(name) {
      if (name === 'touch' && performance.now() < until) return;
      timers.forEach(clearTimeout); timers = []; until = 0; if (!name) return;
      last = name; t0 = performance.now(); track();
      if (!this.on) return;
      plan = of(name); plan.forEach((b, i) => timers.push(setTimeout(() => beat(b), b[0] / Ink.rate)));
      if (plan.length) until = t0 + (plan[plan.length - 1][0] + 80) / Ink.rate;
      const w = name === 'good+' ? ['good','grew'] : [name]; if (navigator.vibrate && navigator.userActivation?.hasBeenActive && plan.length) w.forEach(n => { const [at, ms] = FEEL_WEAK[n]; if (!Ink.still || n !== 'grew') timers.push(setTimeout(() => navigator.vibrate(ms), Ink.still ? 0 : at / Ink.rate)); });
    }
  };
})();

/* ---------- the strip: movement, sound and vibration of one scene on the same time ---------- */
const ms = n => `${n}\u00a0${T('ms','мс')}`;
// what the eye sees: moments measured in the prototype, ms
const SEEN = {launch:[340,395,440,475,525,575,620], more:[320,402,485,502,620], session:[471,608,750,862], day:[380,517,667,771,1054], perfect:[271], good:[271], 'good+':[271,640], typo:[280], bad:[420], voiced:[271]};
const SCENE = {
  launch:[T('App start','Запуск'), T('Four light touches while the drops join. The last one is stronger: the blot is whole.','Четыре лёгких касания, пока капли собираются. Последнее заметнее: клякса целая.')],
  more:[T('More cards','Ещё карточки'), T('The same sound. The touches grow stronger with every drop and feel like one rise.','Тот же звук. Каждое касание сильнее прежнего, вместе они — одно нарастание.')],
  session:[T('After a session','После занятия'), T('A touch with every drop, weaker and weaker.','Касание с каждой каплей, всё слабее.')],
  day:[T('All done for today','На сегодня всё'), T('Three clear touches: the jump, the way up, the landing. The strongest of all.','Три чётких касания: прыжок, полёт, приземление. Самая заметная вибрация.')],
  good:[T('Correct','Верно'), T('One short light tap with the hop.','Одно короткое лёгкое касание вместе с прыжком.')],
  typo:[T('Typo','Опечатка'), T('The same tap, half as strong.','То же касание, вдвое слабее.')],
  bad:[T('Mistake','Ошибка'), T('One soft, round touch: the blot spreads.','Одно мягкое, округлое касание: клякса растекается.')],
  'good+':[T('The word grew','Слово подросло'), T('“Correct”, then a second light tap when the drop reaches the mark.','«Верно», затем второе лёгкое касание, когда капля долетела до знака.')],
  perfect:[T('No mistakes','Без ошибок'), T('An exercise without mistakes feels like “All done for today”.','Упражнение без ошибок ощущается как «На сегодня всё».')],
  wait:[T('AI has finished','ИИ закончил'), T('One clear tap, without a sound. The same when it has failed.','Одно чёткое касание без звука. Если не получилось, такое же.')],
  voiced:[T('Audio downloaded','Озвучка скачана'), T('Like “Correct”, without a sound.','Как «Верно», без звука.')],
  stopped:[T('Audio stopped','Озвучка остановилась'), T('Like the end of a wait: something has to be decided.','Как конец ожидания: нужно решить, что дальше.')],
  touch:[T('A finger on the blot','Палец на кляксе'), T('One very light touch, without a sound. Holding or moving the finger adds nothing.','Одно очень лёгкое касание без звука. Держать или вести палец — повторов нет.')],
  sample:[T('Vibration turned on','Вибрацию включили'), T('A sample, the same as “Correct”.','Проба, такая же, как «Верно».')]
};
const heardIn = name => (Ink.still && Sound.STILL[name] || Sound.PLAN[{'good+':'good'}[name] || name] || []);
const lane = name => {
  const W = 360, sounds = heardIn(name).map(([f, at]) => [at, Sound.wave(f)]), touches = Feel.on ? Feel.of(name) : [], end = Math.max(1200, ...sounds.map(([at, b]) => at + (b ? b.duration * 1000 : 0) + 60)), x = t => 6 + t / end * (W - 12);
  let wave = ''; for (const [at, b] of sounds) if (b && Sound.on) { const d = b.getChannelData(0), n = Math.round(b.duration * 1000 / end * (W - 12) / 2.5), step = d.length / n | 0; for (let i = 0; i < n; i++) { let m = 0; for (let j = i * step; j < (i + 1) * step; j += 8) m = Math.max(m, Math.abs(d[j])); const h = Math.max(.6, m * 34); wave += `M${(x(at) + i * 2.5).toFixed(1)} ${(47 - h).toFixed(1)}v${(h * 2).toFixed(1)}`; } }
  const seen = Ink.still ? [] : SEEN[name] || [], bar = ([t, k, a]) => k === 'on' ? `<rect x="${x(t)}" y="73" width="${Math.max(3, a / end * (W - 12))}" height="26" rx="1"/>` : `<rect x="${x(t) - (k === 'soft' ? 5 : 1.75)}" y="${99 - 26 * a}" width="${k === 'soft' ? 10 : 3.5}" height="${26 * a}" rx="${k === 'soft' ? Math.min(5, 13 * a) : 1}"/>`;
  const grid = []; for (let t = 0; t < end; t += end > 1500 ? 500 : 200) grid.push(`<path class="gl" d="M${x(t)} 4V103"/><text x="${x(t) + (t ? 0 : -4)}" y="116"${t ? ' text-anchor="middle"' : ''}>${t}</text>`);
  return `<svg viewBox="0 0 ${W} 120" data-lane="${name}" data-end="${end}" role="img" aria-label="${SCENE[name][0]}. ${T('Vibration','Вибрация')}: ${touches.map(([t]) => ms(t)).join(', ') || T('none','нет')}">${grid.join('')}${seen.map(t => `<circle cx="${x(t)}" cy="14" r="5"/>`).join('')}<path class="wv" d="${wave}"/><g class="hp">${touches.map(bar).join('')}</g><path class="head" d="M0 0V103" visibility="hidden"/></svg>`;
};
const both = n => n === 'launch' || n === 'more'; // one file on two scenes: they stand together
const inTrack = () => { const n = Feel.last, list = both(n) ? ['launch','more'] : [n]; return `${list.map(k => `<p class="ln"><b>${SCENE[k][0]}</b>${k === n ? ' ' + SCENE[k][1] : ''}</p>${lane(k)}`).join('')}<p class="key"><i class="k1"></i>${T('movement','движение')} <i class="k2"></i>${T('sound','звук')} <i class="k3"></i>${T('vibration','вибрация')} · ${T('ms','мс')}</p>`; };
let headRun = 0;
const track = () => { const e = document.querySelector('.track'); if (!e) return; e.innerHTML = inTrack(); cancelAnimationFrame(headRun);
  const l = e.querySelector(`[data-lane="${Feel.last}"]`), h = l.querySelector('.head'), end = +l.dataset.end, go = () => { const t = Feel.t; if (t > end || !l.isConnected) return h.setAttribute('visibility', 'hidden'); h.setAttribute('visibility', 'visible'); h.setAttribute('transform', `translate(${6 + t / end * 348} 0)`); headRun = requestAnimationFrame(go); }; if (Feel.t < end) go();
  document.querySelectorAll('[data-scene]').forEach(b => b.setAttribute('aria-pressed', b.dataset.scene === Feel.last)); };

/* ---------- "Settings" ---------- */
const P169 = T('Vibration and the sound of the blot','Вибрация и звук кляксы'), add169 = (id, en, r, f) => add(P169, id, T(en, r), f);
add169('vibro','Settings: both are on','Настройки: включено всё', () => settings('', {spot:1}));
add169('vibro-off','Settings: vibration is off','Настройки: вибрация выключена', () => settings('', {spot:1, vibro:false}));
add169('vibro-only','Settings: sounds are off, vibration is on','Настройки: звуки выключены, вибрация включена', () => settings('', {spot:1, sounds:false}));
add169('vibro-none','Settings: the phone cannot vibrate, no switch','Настройки: телефон не умеет вибрировать, переключателя нет', () => settings('', {spot:1, vibro:null}));
const NEW169 = ['today','today-half','today-done','more', ...S.filter(s => s.g === P169).map(s => s.id)];

/* ---------- the panel beside the phone ---------- */
const after = (from, id, name, before) => [cut(from, before), 600, to(id), () => Feel.scene(name)];
const PLAY = () => ({ // a function: cut and to come later, in run.js
  launch:[() => { shown = 1; nav({screen:'today'}, {launch:1, script:1}); }],
  more:[cut('today-done', 0), 700, () => document.querySelector('.phone .morec .btn').click()],
  session:[cut('today'), 600, to('today-half')], day:[cut('today-few', .125), 600, to('today-done')],
  good:[cut('review-q'), 600, to('review-ok')], typo:[cut('type-filled'), 600, to('type-typo')], bad:[cut('review-q'), 600, to('review-bad')], 'good+':[cut('lq-q'), 600, to('lq-ok')],
  perfect:[cut('today'), 400, to('er-clean')], wait:after('reading','check','wait'), voiced:after('dl-run','dl-done','voiced'), stopped:after('dl-run','dl-stop-limit','stopped'),
  touch:[cut('today'), 600, () => { const c = document.querySelector('.phone .main .char'), r = c.getBoundingClientRect(); Ink.poke(c, r.left + r.width * .85, r.top + r.height * .3); Feel.scene('touch'); }],
  sample:[cut('vibro'), 600, () => { const b = document.querySelector('.phone [data-vibro]'); if (b.getAttribute('aria-checked') === 'true') b.click(); }, 600, () => document.querySelector('.phone [data-vibro]').click()]
});
const plays = (t, l) => `<h3>${t}</h3><div class="seg121" role="group" aria-label="${t}">${l.map(n => `<button data-scene="${n}" aria-pressed="${Feel.last === n}">${SCENE[n][0]}</button>`).join('')}</div>`;
const inside = () => `<h2>${P169}</h2><p>${T('Press a scene to hear it. The phone shakes where the app will vibrate: a browser on an iPhone cannot do it.','Нажмите сцену, чтобы её услышать. Телефон вздрагивает там, где приложение будет вибрировать: браузер на iPhone этого не умеет.')}</p>
  <div class="track">${inTrack()}</div>
  ${plays(T('1. Today','1. «Сегодня»'), ['launch','more','session','day','touch'])}
  ${plays(T('2. Answers','2. Ответы'), ['good','typo','bad','good+','perfect'])}
  ${plays(T('3. A long wait','3. Долгое ожидание'), ['wait','voiced','stopped'])}
  ${listB(T('4. Settings','4. Настройки'), [['vibro',T('Both on','Включено всё')],['vibro-off',T('Vibration off','Вибрация выключена')],['vibro-only',T('Sounds off','Звуки выключены')],['vibro-none',T('No vibration in the phone','Телефон без вибрации')]])}
  <h3>${T('Which sound','Какой звук')}</h3><div class="seg121" role="group" aria-label="${T('Which sound','Какой звук')}">${TONES.map(([id, n]) => `<button data-set169="${id}" aria-pressed="${Sound.set === id}">${n}</button>`).join('')}</div>
  <div class="opts2 gapv"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button><button data-weak aria-pressed="${Feel.weak}">${T('Simple Android motor','Слабый Android')}</button></div><button class="again" data-again169>${I('redo')}${T('Again','Ещё раз')}</button>`;
// the panel is outside the phone, its own presses are handled before the ones of run.js
document.addEventListener('click', e => {
  const b = e.target.closest('.lab button,[data-vibro]'); if (!b || all) return;
  const replay = () => { if (innerWidth <= 860) document.querySelector('.bench').scrollIntoView(); demoAt = -1; script(PLAY()[Feel.last]); };
  if (b.dataset.scene) { e.stopImmediatePropagation(); Feel.pick(b.dataset.scene); return replay(); }
  if (b.dataset.set169) { e.stopImmediatePropagation(); Sound.set = b.dataset.set169; soundState(); panel121(); return replay(); }
  if ('again169' in b.dataset) { e.stopImmediatePropagation(); return replay(); }
  if ('weak' in b.dataset) { e.stopImmediatePropagation(); Feel.weak = !Feel.weak; panel121(); return replay(); }
  if ('vibro' in b.dataset) { e.stopImmediatePropagation(); Feel.on = b.getAttribute('aria-checked') !== 'true'; b.setAttribute('aria-checked', Feel.on); Flow.wake(); if (Feel.on) Feel.scene('sample'); else track(); }
}, true);
// self-check: every scene has numbers for every kind of phone, strengths keep the order the hand has to tell apart
for (const n of Object.keys(FEEL)) console.assert(FEEL_WEAK[n] && FEEL[n].every(([t, k, a]) => t >= 0 && /^(soft|crisp)$/.test(k) && a > 0 && a <= 1), 'FEEL', n);
console.assert(FEEL.typo[0][2] < FEEL.good[0][2] && Math.max(...FEEL.day.map(b => b[2])) === 1 && FEEL_WEAK.typo[1] < FEEL_WEAK.good[1] && FEEL_WEAK.good[1] < FEEL_WEAK.bad[1] && FEEL_WEAK.bad[1] < FEEL_WEAK.day[1], 'order of strengths');
