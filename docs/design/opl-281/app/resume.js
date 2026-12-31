/* ---------- OPL-263: go on from where the reading stopped, a word that sounds when it is tapped, the question about several words at once ----------
   "Continue" takes the place of "Go to current line": one is there only while nothing sounds, the other only while a line sounds. */
P.play = '<path d="M8.5 5.6v12.8L18.5 12z"/>';
const P263 = [T('1. The main path','1. Главный сценарий'), T('2. The text: Continue','2. Экран текста: «Продолжить»'), T('3. The card of a word','3. Карточка слова'), T('4. The question about several words','4. Вопрос о нескольких словах'), T('5. Consent and voice settings','5. Согласие и настройки голоса'), T('6. Stories and series','6. Рассказы и серии'), T('7. The longest data and right to left','7. Самые длинные данные и письмо справа налево')];
const GOON = T('Continue','Продолжить'), GOONL = T('Continue reading','Продолжить чтение'), FROM0 = T('Play from the start','Озвучить с начала'), START0 = T('From the start','С начала');
// while there is a place to go on from, the speaker says in words that it starts anew; when that does not fit, the icon stays alone, like the label of a back button
const sayFrom = `<button class="nb from0" data-play204 aria-label="${FROM0}">${I('say')}<span>${START0}</span></button>`;
const PILL263 = `<button class="cur go" data-resume inert aria-hidden="true" aria-label="${GOONL}">${I('play')}<span>${GOON}</span></button>`;
const SAY0 = sayFrom, SAYT = `<button class="ib" data-play204 aria-label="${READT}">${I('say')}</button>`;
const goBtn = () => `<div class="gap">${B('p',GOON,null,'play').replace('<button', `<button data-resume aria-label="${GOONL}"`)}</div>`;
// the card: ws = the words under one mark, o.cont = the reading was stopped, o.st = wait or a reason, o.none = nothing can read
const card263 = (ws, o = {}) => `<div class="ov pass"><div class="sheet" role="dialog" aria-label="${ws[0][0]}">${ws.map((w, i) => `<div class="row2${i ? ' gap' : ''}" style="align-items:center;flex-wrap:nowrap"><p class="wl" style="flex:1;min-width:0" dir="auto">${w[0]}</p>${o.none ? '' : withVO(o.st && !i ? {w:() => w[0], st:o.st} : null, () => SAY(w[0]))()}${i ? '' : IB('x',T('Close','Закрыть')).replace('<button','<button data-shut')}</div>${TR(w[1])}`).join('')}${o.cont ? goBtn() : ''}</div></div>`;
const ASK263 = () => `<div class="ov" data-ask="1"><div class="sheet" role="dialog" aria-modal="true" aria-label="${T('Send several words at once?','Отправлять несколько слов сразу?')}"><p class="t">${T('Send several words at&nbsp;once?','Отправлять несколько слов&nbsp;сразу?')}</p>
  <p class="gap2">${T('This word has no recording yet. Other words of the lesson can go to Google with it, up to 15 in all. That is one request, so the limit lasts longer.','У этого слова ещё нет записи. Вместе с ним в Google могут уйти и другие слова параграфа, всего до 15. Это один запрос, поэтому лимита хватит на большее.')}</p>
  ${io('ok',T('What is sent','Что уходит'),[T('Words of the lesson without a recording, up to 15 at a time','Слова параграфа без записи, до 15 за один раз'),T('The language: Bahasa Indonesia','Язык: Bahasa Indonesia'),T('An instruction to read aloud','Инструкция, как прочитать')])}
  ${io('x',T('What is not sent','Что не уходит'),[T('Translations and notes','Перевод и заметки'),T('The text where you tapped the word','Текст, в котором вы нажали на слово'),T('The lesson name and your progress','Название параграфа и ваш прогресс')])}
  <p class="gap">${T('This is only about words you tap in texts. In review, exercises and the word list, words still go one at a time. We ask once.','Это только о словах, на которые вы нажимаете в текстах. В повторении, упражнениях и списке слова по-прежнему уходят по одному. Спрашиваем один раз.')}</p>
  <div class="gap">${B('p',T('Yes, up to 15 words','Да, до 15 слов')).replace('<button','<button data-yes')}</div><div class="gap2">${B('s',T('No, one at a time','Нет, по одному')).replace('<button','<button data-no')}</div></div></div>`;

/* ---------- screens ---------- */
// o.rest: the line where the reading stopped. o.away: where the page stands. The first dialogue has no translation open
const txt263 = (o = {}) => { const {rest, over = '', away, ...r} = o; let h = dlg204(r); if (rest != null) h = h.replace('data-text="fl"', `data-text="fl" data-rest="${rest}"${away != null ? ` data-stand="${away}"` : ''}`).replace(/<button class="ib" aria-label="[^"]*" data-go="fl-play">.*?<\/button>/, SAY0);
  else h = h.replace(/<button class="ib" aria-label="[^"]*" data-go="fl-play">.*?<\/button>/, SAYT);
  return h.replace(/(<div class="dock [^>]*>)/, `$1${PILL263}`).replace(/<\/div>$/, `${over}</div>`); };
const a263 = (g, id, name, f) => add(P263[g], id, name, f), on263 = (i, f) => () => f().replace(new RegExp(`<mark class="" role="button" tabindex="0" data-word="${i}">`), `<mark class="on" role="button" tabindex="0" data-word="${i}">`);
const stopped = (i, o, r = {}) => on263(i, () => txt263({rest:4, over:card263([W[i]], {cont:1, ...o}), ...r})), quiet263 = (i, o) => on263(i, () => txt263({over:card263([W[i]], o)}));
a263(0,'rs',T('Press the speaker, then a highlighted word','Нажмите динамик, потом выделенное слово'), () => txt263());
a263(0,'rs-play',T('The fifth line sounds','Звучит пятая реплика'), () => txt263({at:4}));
a263(0,'rs-word',T('A word was tapped: it sounds, the reading has stopped','Нажали на слово: оно звучит, чтение остановлено'), stopped(4));
a263(0,'rs-stop',T('The card is closed: Continue is on the page','Карточку закрыли: «Продолжить» на экране'), () => txt263({rest:4}));
a263(1,'go-line',T('Sounds, scrolled away: the button back to the line','Звучит, отлистали: кнопка «К звучащей реплике»'), () => dlg204({at:2, away:'end'}));
a263(1,'go-away',T('Stopped, scrolled away: the same place, Continue','Остановлено, отлистали: на том же месте «Продолжить»'), () => txt263({rest:2, away:'end'}));
a263(1,'go-draft',T('Not saved: two rows of buttons','Не сохранён: два ряда кнопок'), () => txt263({rest:4, draft:1, phone:1}));
a263(1,'go-wait',T('Preparing the recording: no Continue','Готовим запись: «Продолжить» нет'), () => txt263({st:'wait', card:card204(waitCard('dlg'))}));
a263(1,'go-fail',T('Stopped, with the reason why Google did not read','Остановлено, видна причина, почему читал не Google'), () => txt263({rest:4, phone:1, card:whyCard('net')}));
a263(1,'go-tr',T('With the translation','С переводом'), () => txt263({rest:4, tr:1}));
a263(2,'cd',T('Nothing was read: no Continue','Чтения не было: «Продолжить» нет'), quiet263(0));
a263(2,'cd-load',T('The voice is loading, up to 4 seconds','Голос загружается, до 4 секунд'), stopped(4, {st:'wait'}));
a263(2,'cd-sound',T('Sounds: a recording or the phone’s voice, the card is the same','Звучит: запись или голос телефона, карточка одинаковая'), stopped(4));
a263(2,'cd-why',T('Not heard: a short reason, the longest','Не прозвучало: короткая причина, самая длинная'), stopped(4, {st:'model'}));
a263(2,'cd-why2',T('Not heard, nothing was read','Не прозвучало, чтения не было'), quiet263(0, {st:'limit'}));
a263(2,'cd-none',T('No voice at all: no speaker','Голоса нет совсем: нет и динамика'), on263(0, () => txt263({over:card263([W[0]], {none:1})}).replace(SAYT, '')));
a263(2,'cd-two',T('Two words under one mark: the first one sounds','Два слова под одним выделением: звучит первое'), on263(4, () => txt263({rest:4, over:card263([W[4], [W[4][0], {RU:'окно на экране', EN:'window on a screen'}]], {cont:1})})));
a263(3,'bq',T('Over the card, before the first words go','Поверх карточки, до первой отправки'), on263(4, () => txt263({rest:4, over:card263([W[4]], {cont:1}) + ASK263()})));
const SENDS = [T('Words go to Google one at a time, when you listen to them. All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Слова уходят в Google по одному, когда вы их слушаете. Все слова параграфа без записи — только когда вы нажмёте «Скачать озвучку» и подтвердите это.'), T('Words go to Google when you listen to them: usually one at a time, and up to 15 words of the lesson at once when you tap a word in a text. All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Слова уходят в Google, когда вы их слушаете: обычно по одному, а по нажатию на слово в тексте до 15 слов параграфа сразу. Все слова параграфа без записи — только когда вы нажмёте «Скачать озвучку» и подтвердите это.')];
const set263 = many => voice({gem:1, key:1, ok:1, tx:1}).replace(SENDS[0], SENDS[many ? 1 : 0]);
const row263 = on => set263(on).replace(SENDS[on ? 1 : 0], on ? T('All other words go one at a time, when you listen to them. All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Остальные слова уходят по одному, когда вы их слушаете. Все слова параграфа без записи — только когда вы нажмёте «Скачать озвучку» и подтвердите это.') : SENDS[0]).replace('</button></div><p class="foot', `</button><button class="li" role="switch" aria-checked="${!!on}"${go(on ? 'vs-off' : 'vs-on')}><span class="g">${two(T('Several words at once','Несколько слов сразу'), on ? T('When you tap a word in a text, up to 15 words of the lesson go','По нажатию на слово в тексте уходит до 15 слов параграфа') : T('When you tap a word in a text, only that word goes','По нажатию на слово в тексте уходит только оно'))}</span><i class="sw"></i></button></div><p class="foot`);
const consent263 = () => page({work:1, title:T('Google Gemini voice','Голос Google Gemini'), body:`<p class="lead">${T('The words you listen to will go to Google without asking each time, usually one at a time.','Слова, которые вы слушаете, будут уходить в Google без отдельного вопроса, обычно по одному.')}</p><p class="gap2">${T('When you tap a word in a text, other words of the lesson without a recording go with it, up to 15 in all. That is one request, so the limit lasts longer.','Когда вы нажмёте на слово в тексте, вместе с ним уйдут и другие слова параграфа без записи, всего до 15. Это один запрос, поэтому лимита хватит на большее.')}</p><p class="gap2">${T('All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Все слова параграфа без записи уйдут, только если вы сами нажмёте «Скачать озвучку» и подтвердите это.')}</p>
  ${io('ok',T('What is sent','Что уходит'),[T(`The word or phrase you listen to: <b dir="auto">${W[0][0]}</b>`,`Слово или выражение, которое вы слушаете: <b dir="auto">${W[0][0]}</b>`),T('When you tap in a text: up to 15 words of the lesson at a time','По нажатию в тексте: до 15 слов параграфа за один раз'),T('The language: Bahasa Indonesia','Язык: Bahasa Indonesia'),T('An instruction to read aloud','Инструкция, как прочитать')])}
  ${io('x',T('What is not sent','Что не уходит'),[T('Translations and notes','Перевод и заметки'),T('The text where you tapped the word','Текст, в котором вы нажали на слово'),T('The lesson name','Название параграфа'),T('Your progress','Ваш прогресс')])}
  <p class="gap">${T('Recordings stay on the phone. A word that has one is not sent again unless you ask. You can turn this voice off in settings at any time.','Записи хранятся на телефоне. Слово с записью второй раз не уходит, если вы сами не попросите. Голос можно выключить в настройках в любой момент.')}</p>
  <div class="gap">${note('w0','warn',GTERMS)}</div><div class="end">${B('p',T('Turn on','Включить'),'vs-yes')}${B('q',T('Cancel','Отмена'),'voice')}</div>`});
swap('voice-consent', P263[4], consent263, T('Turning Google on after the update','Включают Google после обновления'));
a263(4,'vs-yes',T('Settings: agreed, or turned on after the update','Настройки: согласились или включили после обновления'), () => set263(1));
a263(4,'vs-no',T('Settings: refused, the text as now','Настройки: отказались, текст как сейчас'), () => set263(0));
a263(4,'vs-on',T('For your decision: a switch','На ваше решение: переключатель'), () => row263(1));
a263(4,'vs-off',T('The same switch, off','Тот же переключатель, выключен'), () => row263(0));
const st263 = o => { let h = read('text', {saved:1, say:'st-play', stop:'st-rec', ...o}).replace(/(<div class="dock)([^>]*>)/, `$1 has204$2${o.rest ? PILL263 : ''}`); if (o.rest) h = h.replace('data-text="text"', 'data-text="text" data-rest="0" data-stand="0"').replace(/<button class="ib"[^>]*data-go="st-play">.*?<\/button>/, SAY0.replace('data-play204','data-go="st-play"')); return h.replace(/data-end="[\w-]+"/, 'data-end="st-idle"'); };
a263(5,'st-idle',T('A story, nothing sounds','Рассказ, ничего не звучит'), () => st263({}));
a263(5,'st-play',T('A story in Google’s voice sounds','Рассказ звучит голосом Google'), () => st263({st:'play', google:1}));
a263(5,'st-rec',T('Stopped: Continue, about 3 seconds earlier','Остановлен: «Продолжить», примерно на 3 секунды раньше'), () => st263({rest:1}));
a263(5,'st-phone',T('A story in the phone’s voice, stopped: no Continue','Рассказ голосом телефона, остановлен: «Продолжить» нет'), () => st263({}));
a263(5,'st-phone-word',T('The same, a word was tapped','То же, нажали на слово'), on263(5, () => st263({}).replace(/<\/div>$/, card263([W[5]]) + '</div>')));
a263(5,'sr-stop',T('A series of dialogues that is not saved: the second part','Серия диалогов, не сохранена: вторая часть'), () => S.find(s => s.id === 'serd-draft').f().replace(/data-text="[\w-]+"/, 'data-text="fl" data-voice="phone" data-rest="7"').replace(/<button data-say="[^"]*"[^>]*>.*?<\/button>/, SAY0).replace(/<div class="dock ([^>]*>)/, `<div class="dock has204 $1${PILL204}${PILL263}`));
a263(6,'ex-80',T('80 characters, four languages','80 символов, четыре языка'), () => txt263({rest:4, over:card263([[phrase80, {RU:phraseRu80, EN:phrase80En, DE:'ein großer Regenschirm, der immer neben der Tür steht, damit ihn niemand vergisst', FR:'un grand parapluie toujours posé près de la porte pour ne pas l’oublier dehors'}]], {cont:1})}));
a263(6,'ex-40',T('One word of 40 letters, loading','Одно слово из 40 букв, загружается'), () => txt263({rest:4, over:card263([[word40, {RU:wordRu40, EN:word40En}]], {cont:1, st:'wait'})}));
a263(6,'ex-rtl',T('Right to left: Continue','Справа налево: «Продолжить»'), withData({RTL:1, NM:['ليلى','سامر']}, () => txt263({rest:6, lines:null, rtl:1})));
a263(6,'ex-rtl-card',T('Right to left: the card','Справа налево: карточка'), withData({RTL:1, NM:['ليلى','سامر']}, () => txt263({rest:6, lines:null, rtl:1, over:card263([['مظلة', {RU:'зонт', EN:'umbrella'}]], {cont:1})})));
a263(6,'ex-line',T('Lines of 80 characters and one word of 40 letters','Реплики из 80 символов и слово из 40 букв'), () => txt263({rest:1, tr:1, lines:EDGE204()}));

/* ---------- the place where the reading stopped ---------- */
const Rest = (() => {
  let at = null, turn = 0, flight = null, asked = true, mode = 'batch'; const got = new Set();
  const pill = c => c.querySelector('.cur.go');
  const show = c => { const b = pill(c); if (!b || at == null) return; const d = b.parentElement, line = d.querySelector('.cur:not(.go)'); if (line) line.classList.remove('on'); b.classList.add('on'); b.inert = false; b.setAttribute('aria-hidden', false); d.classList.add('way'); d.style.setProperty('--cur', b.offsetHeight + 'px'); c.querySelector('main').style.paddingBottom = `${b.offsetHeight + 20}px`;
    const say = c.querySelector('[data-play204]'); if (say && !say.matches('.from0')) { const f = document.activeElement === say; say.outerHTML = sayFrom; if (f) c.querySelector('[data-play204]').focus(); } mark(c); fits(c); };
  // the line it goes on from keeps its frame, without the face: nobody speaks
  const mark = c => c.querySelectorAll('.rep').forEach((e, i) => e.classList.toggle('rest', i === at));
  const fits = c => { const b = c.querySelector('.from0'); if (b) { b.classList.remove('slim'); b.classList.toggle('slim', b.scrollWidth > b.parentElement.parentElement.clientWidth * .4); } };
  const hide = c => { const b = pill(c); if (!b) return; b.classList.remove('on'); b.inert = true; b.setAttribute('aria-hidden', true); b.parentElement.classList.remove('way'); if (at == null) mark(c); };
  const place = c => { const t = c.querySelector('[data-rest]'); if (!t) return; at = +t.dataset.rest; const l = c.querySelectorAll('.rep')[at], stand = t.dataset.stand, top = c.querySelector('.top').offsetHeight;
    mark(c); fits(c); if (!c.parentElement.querySelector('.ov')) show(c); c.scrollTop = stand === 'end' ? c.scrollHeight : stand ? +stand : l ? l.getBoundingClientRect().top - c.getBoundingClientRect().top - top - (c.clientHeight - top - c.querySelector('.dock').offsetHeight) * .2 : 0; };
  const go = p => { const c = p.querySelector('.scroll'), from = at; close(p, 1); at = null; hide(c); if (!c.querySelector('.rep')) return nav({screen:'st-play'}, {script:1});
    const say = c.querySelector('.nav [data-play204]'); if (say) say.outerHTML = STOP204; Follow.start(c, from); const l = c.querySelectorAll('.rep')[from]; if (l) { l.tabIndex = -1; l.focus({preventScroll:true}); } };
  // the speaker in the card: as usual, with the ring, or with a reason
  const face = (p, w, st) => { const b = p.querySelector('.ov.pass .sheet .sayw,.ov.pass .sheet .ib:not([data-shut])'); if (b) { b.outerHTML = withVO(st ? {w:() => w, st} : null, () => SAY(w))(); Flow.wake(); } };
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const word = async (p, w) => { const me = ++turn, mine = () => me === turn && p.isConnected && p.querySelector('.ov.pass'); Sound.quiet(); if (mode === 'none') return; if (mode === 'have' || got.has(w)) { face(p, w); return Sound.speak(w); }
    if (!asked) { p.insertAdjacentHTML('beforeend', ASK263()); p.querySelector('[data-yes]').focus({preventScroll:true}); return p.dataset.word = w; }
    face(p, w, 'wait');
    if (mode === 'fail') { await sleep(1100); if (!mine()) return; face(p, w, 'net'); await sleep(2600); if (mine()) face(p, w); return; }
    flight ||= sleep(mode === 'slow' ? 8000 : 1900).then(() => { W.forEach(x => got.add(x[0])); flight = null; });
    await Promise.race([flight, sleep(4000)]); if (!mine()) return; face(p, w); Sound.speak(w); };
  const put = mark, open = (p, mark) => { const c = p.querySelector('.scroll'), w = W[mark.dataset.word];
    const story = p.querySelector('[data-read]'); if (story) { at = story.dataset.read === 'google' ? 0 : null; delete story.dataset.read; const s = c.querySelector('.nav>:last-child .nb'); if (s) s.outerHTML = at == null ? IB('say', READT, 'st-play') : sayFrom.replace('data-play204','data-go="st-play"'); if (!pill(c) && at != null) c.querySelector('.dock').insertAdjacentHTML('afterbegin', PILL263); }
    close(p, 1); hide(c); put(c); mark.classList.add('on'); p.insertAdjacentHTML('beforeend', card263([w], {cont:at != null, none:mode === 'none'}));
    const sheet = p.querySelector('.ov.pass .sheet'), over = mark.getBoundingClientRect().bottom + 16 - sheet.getBoundingClientRect().top; if (over > 0) c.scrollTop += over; // the word stays above its card
    const say = at != null && c.querySelector('.nav .ib[data-play204]'); if (say) say.outerHTML = sayFrom; fits(c); sheet.querySelector('[data-shut]').focus({preventScroll:true}); word(p, w[0]); };
  const close = (p, silent) => { const o = p.querySelector('.ov.pass'), m = p.querySelector('mark.on'); if (!o) return; turn++; Sound.quiet(); o.remove(); if (m) { m.classList.remove('on'); if (!silent) m.focus({preventScroll:true}); } if (!silent) show(p.querySelector('.scroll')); };
  const answer = (p, yes) => { p.querySelector('[data-ask]').remove(); if (yes != null) asked = true; const w = p.dataset.word || W[4][0]; const s = p.querySelector('.ov.pass [data-shut]'); if (s) s.focus({preventScroll:true}); yes == null ? Sound.speak(w) : word(p, w); };
  return {place, show, hide, go, open, close, word, answer, stop(i) { at = i; }, get at() { return at; }, get mode() { return mode; }, set mode(m) { mode = m; got.clear(); flight = null; turn++; }, get asked() { return asked; }, set asked(v) { asked = v; got.clear(); flight = null; }};
})();
document.addEventListener('click', e => {
  const lab = e.target.closest('[data-snd263],[data-ask263]');
  if (lab) { e.stopImmediatePropagation(); if (lab.dataset.snd263) Rest.mode = lab.dataset.snd263; else { Rest.asked = lab.dataset.ask263 === '1'; if (!Rest.asked && Rest.mode === 'have') Rest.mode = 'batch'; } return void document.querySelectorAll('[data-snd263],[data-ask263]').forEach(b => b.setAttribute('aria-pressed', b.dataset.snd263 ? b.dataset.snd263 === Rest.mode : (b.dataset.ask263 === '1') === Rest.asked)); }
  if (all) return; const p = e.target.closest('.phone'); if (!p) return; const hit = s => e.target.closest(s), done = f => { e.stopImmediatePropagation(); f(); };
  if (hit('[data-yes]')) return done(() => Rest.answer(p, 1)); if (hit('[data-no]')) return done(() => Rest.answer(p, 0));
  if (e.target.matches('[data-ask]')) return done(() => Rest.answer(p));
  if (hit('[data-resume]')) return done(() => Rest.go(p));
  const m = hit('.read [data-word]'); if (m && m.closest('.phone').querySelector('[data-text]')) return done(() => Rest.open(p, m));
  const card = p.querySelector('.ov.pass'); if (!card) return;
  if (hit('[data-shut]') || !hit('.sheet')) return done(() => Rest.close(p));
  const say = hit('[data-say]'); if (say) return done(() => Rest.word(p, say.dataset.say));
}, true);
const seg263 = (t, key, l, now) => `<h3>${t}</h3><div class="seg121" role="group" aria-label="${t}">${l.map(([v, n]) => `<button data-${key}="${v}" aria-pressed="${v === now}">${n}</button>`).join('')}</div>`;
const inside263 = () => `<h2>${T('Continue and the sound of a word','«Продолжить» и звук слова')}</h2><p>${T('Press the speaker on the phone. While the dialogue sounds, tap a highlighted word, then press Continue.','Нажмите на телефоне динамик. Пока диалог звучит, нажмите на выделенное слово, потом «Продолжить».')}</p>
  ${seg263(T('A tapped word','Слово по нажатию'), 'snd263', [['batch',T('No recording: 2 seconds','Записи нет: 2 секунды')],['have',T('Has a recording','Запись есть')],['slow',T('Longer than 4 seconds','Дольше 4 секунд')],['fail',T('Failure, no voice on the phone','Сбой, голоса телефона нет')],['none',T('No voice at all','Голоса нет совсем')]], Rest.mode)}
  ${seg263(T('Google was on before the update','Google включён до обновления'), 'ask263', [['0',T('Ask on the next tap','Спросить при нажатии')],['1',T('Already answered','Уже ответили')]], Rest.asked ? '1' : '0')}
  ${P263.map((t, i) => listB(t, S.filter(s => s.g === P263[i]).map(s => [s.id, SHORT263[s.id] || s.name]))).join('')}`;
const SHORT263 = {rs:T('Start','Начало'), 'rs-play':T('Sounds','Звучит'), 'rs-word':T('A word','Слово'), 'rs-stop':T('Stopped','Остановлено'), 'go-line':T('Back to the line','К реплике'), 'go-away':T('Scrolled away','Отлистали'), 'go-draft':T('Not saved','Не сохранён'), 'go-wait':T('Preparing','Готовим запись'), 'go-fail':T('With a reason','С причиной'), 'go-tr':T('Translation','Перевод'), cd:T('No reading','Без чтения'), 'cd-load':T('Loading','Загружается'), 'cd-sound':T('Sounds','Звучит'), 'cd-why':T('Reason','Причина'), 'cd-why2':T('Reason, no reading','Причина, без чтения'), 'cd-none':T('No voice','Нет голоса'), 'cd-two':T('Two words','Два слова'), bq:T('The question','Вопрос'), 'voice-consent':T('Consent','Согласие'), 'vs-yes':T('Agreed','Согласились'), 'vs-no':T('Refused','Отказались'), 'vs-on':T('Switch','Переключатель'), 'vs-off':T('Switch, off','Выключен'), 'st-idle':T('Story','Рассказ'), 'st-play':T('Sounds','Звучит'), 'st-rec':T('Google, stopped','Google, остановлен'), 'st-phone':T('Phone, stopped','Телефон, остановлен'), 'st-phone-word':T('Phone, a word','Телефон, слово'), 'sr-stop':T('Series','Серия'), 'ex-80':T('80 characters','80 символов'), 'ex-40':T('40 letters','40 букв'), 'ex-rtl':T('Right to left','Справа налево'), 'ex-rtl-card':T('Its card','Карточка'), 'ex-line':T('Long lines','Длинные реплики')};
