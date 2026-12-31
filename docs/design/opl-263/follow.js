/* ---------- OPL-204: the line of a dialogue that sounds now, the page that follows it, and the way back to it ----------
   One rule decides everything: is the sounding line seen between the top bar and the bottom buttons, at least 24 points of it?
   Yes: the page follows. No: the page stays, and the button "Go to current line" leads back. Rules and sizes are in README.md. */
const P204 = [T('1. The dialogue sounds','1. Диалог звучит'), T('2. You scrolled away','2. Отлистали'), T('3. Next to the cards','3. Рядом с карточками'), T('4. Translation and series','4. Перевод и серия'), T('5. Edge cases','5. Крайние случаи')];
const LINES204 = () => [...LINES(),
  [1,'Baiklah. Kalau teman-teman tertawa, aku bilang ini payungmu.','Ладно. Если друзья будут смеяться, скажу, что это твой зонт.'],
  [0,'Boleh. Bilang juga, kakakmu tidak pernah kehujanan.','Можно. Ещё скажи, что твоя сестра никогда не мокнет.'],
  [1,'Ya.','Да.'],
  [0,`Tunggu! ${m(4).replace('>j','>J')} di kamarmu masih terbuka.`,'Подожди! Окно в твоей комнате ещё открыто.'],
  [1,'Tidak mungkin. Tadi sudah aku tutup.','Не может быть. Я его уже закрыл.'],
  [0,'Kalau begitu, kenapa buku-bukumu basah?','Тогда почему твои книги мокрые?'],
  [1,`Aduh! Sekarang aku benar-benar ${m(3)}.`,'Ой! Вот теперь я точно опоздал.']];
const TALL204 = () => [...LINES().slice(0, 3), [1, Array(5).fill(`Aku sudah mencari ${m(0)} itu di kamar, di dapur, di dekat pintu dan di bawah meja, tetapi yang kutemukan hanya sepatu lama dan seekor kucing yang sedang tidur.`).join(' '), Array(5).fill('Я уже искал этот зонт в комнате, на кухне, у двери и под столом, но нашёл только старые ботинки и спящую кошку.').join(' ')], ...LINES().slice(4)];
const EDGE204 = () => [[0, phrase80[0].toUpperCase() + phrase80.slice(1), phraseRu80], [1, word40, wordRu40], [0, `${m(0)} ${m(1)} ${m(3)}`, 'зонт дождь опаздывать'], [1, 'Ya.', 'Да.'], [0, 'Tidak.', 'Нет.'], [1, 'Ya!', 'Да!'], ...LINES()];
const RTL204 = () => [...LINES(), ...LINES(), ...LINES()];

const Follow = (() => {
  const GAP = 12, REST = .2, MS = 500, SEEN = 24; // from the bars; where the line comes to rest, as a share of the free height; how long the page moves
  let turn = 0, now = -1, c = null, hand = 0, flight = 0, dead = 0, down = 0, late = 0;
  const lines = () => [...c.querySelectorAll('.rep')], box = () => c.getBoundingClientRect();
  // the free height: from the top bar to the bottom buttons, in the coordinates of the phone
  const free = () => { const top = c.querySelector('.top').offsetHeight; return {top, bottom:c.clientHeight - c.querySelector('.dock').offsetHeight}; };
  const at = e => { const r = e.getBoundingClientRect(), t = r.top - box().top; return {top:t, bottom:t + r.height, h:r.height}; };
  const seen = e => { const f = free(), a = at(e); return Math.min(a.bottom, f.bottom) - Math.max(a.top, f.top) >= Math.min(SEEN, a.h); };
  const whole = e => { const f = free(), a = at(e); return a.top >= f.top && a.bottom <= f.bottom; };
  // how far the page has to move for this line
  const goal = i => { const all = lines(), f = free(), a = at(all[i]), room = f.bottom - f.top, next = all[i + 1];
    let y = room * REST; const need = a.h + GAP + (next ? at(next).bottom - a.bottom : 0);
    if (y + need > room) y = Math.max(GAP, room - need); // the next line is seen too, when it fits
    if (y + a.h > room - GAP) y = Math.max(GAP, room - GAP - a.h); // a line higher than the screen shows its start
    return Math.max(0, Math.min(c.scrollHeight - c.clientHeight, c.scrollTop + a.top - f.top - y)); };
  const stopFlight = () => { cancelAnimationFrame(flight); flight = 0; };
  const land = () => { const f = goal(now); if (Math.abs(f - c.scrollTop) > 1) c.scrollTop = f; };
  const fly = () => { stopFlight(); const from = c.scrollTop, me = turn; if (Ink.still) { land(); return button(); } const t0 = performance.now(), to = goal(now);
    const step = t => { if (me !== turn) return; const k = Math.min(1, Math.max(0, (t - t0) / MS * Ink.rate)), e = k < .5 ? 4 * k ** 3 : 1 - (2 - 2 * k) ** 3 / 2; c.scrollTop = from + (to - from) * e; if (k < 1) flight = requestAnimationFrame(step); else { flight = 0; button(); } };
    flight = requestAnimationFrame(step); button(); };
  const mark = i => { now = i; lines().forEach((e, n) => e.classList.toggle('now', n === i)); };
  // the button is there exactly while the sounding line is not. The page gets room for it at its end, and gives the room back when nobody sees that
  const button = () => { const b = c.querySelector('.cur:not(.go)'), l = now >= 0 && lines()[now], away = !!l && !flight && !seen(l); if (!b || c.querySelector('.go.on')) return;
    b.classList.toggle('on', away); b.parentElement.classList.toggle('way', away); b.parentElement.style.setProperty('--cur', b.offsetHeight + 'px'); b.inert = !away; b.setAttribute('aria-hidden', !away);
    if (away) b.classList.toggle('dn', at(l).top > free().top);
    const main = c.querySelector('main'), more = b.offsetHeight + 8;
    if (away) main.style.paddingBottom = `${more + GAP}px`; else if (main.style.paddingBottom && c.scrollTop <= c.scrollHeight - c.clientHeight - more) main.style.paddingBottom = ''; };
  const wait = ms => new Promise(r => setTimeout(r, ms / Ink.rate));
  // the browser may have no voice at all: then the length of the line sets the time
  const say = async (e, google) => { const t = e.querySelector('.read').textContent, ms = 700 + t.length * 62; let ok = 0;
    const heard = Sound.read([{t, pitch:google ? e.matches('.r2') ? .6 : 1.35 : 1}], () => ok = 1).then(() => ok || wait(ms)); await Promise.race([Promise.all([heard, wait(ms * .6)]), wait(ms * 2.5)]); };
  const quiet = () => { turn++; stopFlight(); if (c && c.isConnected) { mark(-1); button(); } now = -1; };
  const over = () => { quiet(); const s = c.closest('.phone').querySelector('.nav [data-stop204]'); if (s) { const f = document.activeElement === s; s.outerHTML = IB('say', READT).replace('<button', '<button data-play204'); if (f) c.closest('.phone').querySelector('[data-play204]').focus(); } };
  // where a state opens: the line at its rest, then the page is moved away from it
  const place = (box0) => { const t = box0.querySelector('[data-now]'); if (!t) return; c = box0; hand = 0; mark(+t.dataset.now); if (t.dataset.away !== undefined || +t.dataset.now) land(); if (t.dataset.away) c.scrollTop = t.dataset.away === 'end' ? c.scrollHeight : +t.dataset.away; button(); if (t.dataset.away === 'end') { c.scrollTop = c.scrollHeight; button(); } };
  const start = async (box0, from = 0, moved) => { quiet(); c = box0; const me = ++turn, all = lines(), google = c.querySelector('[data-text]').dataset.voice !== 'phone';
    c.addEventListener('scroll', () => { if (!flight) button(); });
    for (let i = from; i < all.length; i++) {
      const follow = i === from ? !moved : !!flight || seen(all[now]) || seen(all[i]); mark(i); late = 0;
      if (follow && !whole(all[i])) hand ? late = 1 : fly(); else if (follow) stopFlight(); button();
      await say(all[i], google); if (me !== turn) return; await wait(350); if (me !== turn) return;
    }
    over(); };
  // a finger or a wheel: the page moves only by hand until it stands still
  const still = () => { clearTimeout(dead); dead = setTimeout(() => { if (down) return; hand = 0; if (!c || !c.isConnected || now < 0) return; if (late && seen(lines()[now])) fly(); late = 0; button(); }, 160); };
  const grab = e => { if (!c || !c.contains(e.target) || e.target.closest('.top,.dock')) return; hand = 1; if (e.type === 'touchstart') down = 1; if (flight) { stopFlight(); button(); } if (e.type === 'wheel') still(); };
  addEventListener('pointerdown', grab, {passive:true}); addEventListener('touchstart', grab, {passive:true}); addEventListener('wheel', grab, {passive:true, capture:true});
  for (const t of ['touchend','touchcancel']) addEventListener(t, e => { down = e.touches.length; }, {passive:true});
  for (const t of ['pointerup','pointercancel','touchend','touchcancel']) addEventListener(t, still, {passive:true}); addEventListener('scroll', () => hand && still(), {passive:true, capture:true});
  return {start, quiet, over, place, button, goal, seen:() => now < 0 || seen(lines()[now]), get now() { return now; }, get flying() { return !!flight; }, again:fly, back() { hand = 0; fly(); const l = lines()[now]; l.tabIndex = -1; l.focus({preventScroll:true}); }};
})();

const STOP204 = `<button class="nb b" data-stop204>${T('Stop','Стоп')}</button>`;
const PILL204 = `<button class="cur" data-cur inert aria-hidden="true"><svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 20V5M5.5 11.5 12 5l6.5 6.5"/></svg><span>${T('Go to current line','К звучащей реплике')}</span></button>`;
// o.at: the sounding line. o.away: how far the page stands, 'end' for its end. o.live: from which line the voice goes on
const dlg204 = (o = {}) => { const play = o.at != null, html = read('dlg', {saved:!o.draft, say:'fl-play', stop:'fl-on', st:o.st || (play ? 'play' : ''), lines:LINES204(), ...o});
  return html.replace('data-text="dlg"', `data-text="fl" data-voice="${o.phone ? 'phone' : 'google'}"${play ? ` data-now="${o.at}"` : ''}${o.away != null ? ` data-away="${o.away}"` : ''}`).replace(/ data-read="\w+" data-end="[\w-]+"/, '')
    .replace(new RegExp(`<button class="nb b" data-go="fl-on">`), '<button class="nb b" data-stop204>').replace('<div class="dock ', `<div class="dock has204 `).replace(/(<div class="dock [^>]*>)/, `$1${play ? PILL204 : ''}`); };
const card204 = s => s.replace(/data-go="dlg-phone"/, 'data-go="fl-phone"').replace(/data-go="dlg-on"/, 'data-go="fl-on"');
const a204 = (g, id, name, f) => add(P204[g], id, name, f);
a204(0,'fl-on',T('There is a recording: press the speaker','Запись есть: нажмите динамик'), () => dlg204());
a204(0,'fl-play',T('The first line','Первая реплика'), () => dlg204({at:0}));
a204(0,'fl-mid',T('A line in the middle: the one before and the next one are seen','Реплика в середине: видны прошлая и следующая'), () => dlg204({at:7}));
a204(0,'fl-last',T('The last line: whole above the buttons','Последняя реплика: целиком над кнопками'), () => dlg204({at:13}));
a204(0,'fl-phone',T('Not saved, the phone’s voice','Не сохранён, голос телефона'), () => dlg204({at:4, draft:1, phone:1, away:null}));
a204(1,'fl-up',T('The line is above','Реплика выше'), () => dlg204({at:2, away:'end'}));
a204(1,'fl-down',T('The line is below','Реплика ниже'), () => dlg204({at:12, away:0}));
a204(1,'fl-draft',T('Not saved: two rows of buttons','Не сохранён: два ряда кнопок'), () => dlg204({at:12, away:0, draft:1, phone:1}));
a204(2,'fl-wait',T('Preparing: no sound, no button','Готовим запись: звука нет, кнопки нет'), () => dlg204({st:'wait', card:card204(waitCard('dlg'))}));
a204(2,'fl-came',T('The recording came after you scrolled','Запись пришла, а страницу листали'), () => dlg204({at:0, away:'end'}));
a204(2,'fl-fail',T('Failure, the phone reads','Сбой, читает телефон'), () => dlg204({at:12, away:0, phone:1, card:whyCard('net')}));
a204(2,'fl-limit',T('The longest message','Самое длинное сообщение'), () => dlg204({at:12, away:0, phone:1, card:whyCard('limit')}));
a204(3,'fl-tr',T('With the translation','С переводом'), () => dlg204({at:7, tr:1}));
a204(3,'fl-tr-up',T('With the translation, scrolled away','С переводом, отлистали'), () => dlg204({at:2, tr:1, away:'end'}));
a204(3,'fl-tall',T('A line higher than the screen: its start','Реплика выше экрана: видно начало'), () => dlg204({at:3, tr:1, lines:TALL204()}));
const ser204 = (at, away) => S.find(s => s.id === 'serd-draft').f().replace(/data-text="[\w-]+"/, `data-text="fl" data-voice="phone" data-now="${at}"${away != null ? ` data-away="${away}"` : ''}`).replace(/<button data-say="[^"]*"[^>]*>.*?<\/button>/, STOP204).replace(/<div class="dock ([^>]*>)/, `<div class="dock has204 $1${PILL204}`);
a204(3,'fl-ser',T('A series: on to the next part','Серия: переход к следующей части'), () => ser204(2));
a204(3,'fl-ser-up',T('A series, scrolled away','Серия, отлистали'), () => ser204(7, 0));
a204(4,'xl-80',T('A line of 80 characters','Реплика из 80 символов'), withData({NM:['Raden Ajeng Kusumawardhani Prabaningrum Sastroatmodjo','Muhammad Budi Santoso Wijayakusuma']}, () => dlg204({at:0, tr:1, lines:EDGE204()})));
a204(4,'xl-40',T('One word of 40 letters','Одно слово из 40 букв'), withData({NM:['Kusumawardhaniprabaningrumsastroatmodjos','Budi']}, () => dlg204({at:1, tr:1, lines:EDGE204()})));
a204(4,'xl-short',T('Short lines in a row: the page stays','Короткие реплики подряд: страница стоит'), () => dlg204({at:3, lines:EDGE204()}));
a204(4,'xl-rtl',T('Right to left','Справа налево'), withData({RTL:1, NM:['ليلى','سامر']}, () => dlg204({at:6, tr:1, lines:null, rtl:1})));
a204(4,'xl-rtl-up',T('Right to left, scrolled away','Справа налево, отлистали'), withData({RTL:1, NM:['ليلى','سامر']}, () => dlg204({at:2, lines:null, rtl:1, away:'end'})));

document.addEventListener('click', e => {
  if (all) return; const p = e.target.closest('.phone'); if (!p) return; const hit = s => e.target.closest(s), box = p.querySelector('.scroll');
  if (hit('[data-cur]')) return Follow.back();
  if (hit('[data-stop204]')) { const at = Follow.now; Sound.quiet(); Follow.over(); Rest.stop(at); return Rest.show(box); }
  const again = hit('[data-play204]'); if (again) { Rest.stop(null); Rest.hide(box); const card = p.querySelector('.pl.why'); if (card) card.remove(); again.outerHTML = STOP204; p.querySelector('[data-stop204]').focus(); return void Follow.start(box); }
  if (hit('[data-word]') && Follow.now >= 0) { Rest.stop(Follow.now); Sound.quiet(); Follow.over(); } // the card of a word stops the reading, as now
}, true);
const wait204 = p => { const c = p.querySelector('.scroll'), id = one.id; let moved = 0; c.addEventListener('scroll', () => { if (c.scrollTop > 4) moved = 1; }); setTimeout(() => { if (one.id !== id || !c.isConnected) return; const y = c.scrollTop; nav({screen:'fl-play'}, {script:1, moved}); if (moved) document.querySelector('.phone .scroll').scrollTop = y; }, 7000); };
const open204 = (p, how = {}) => { Follow.quiet(); if (one.id === 'fl-wait') return wait204(p); const t = p.querySelector('[data-now]'); if (!t) return; Follow.start(p.querySelector('.scroll'), +t.dataset.now, how.moved || t.dataset.away != null); };
const inside204 = () => `<h2>${T('The line that sounds','Звучащая реплика')}</h2><p>${T('Press the speaker on the phone and just listen. Then scroll away with the wheel or a finger: a button that leads back appears.','Нажмите на телефоне динамик и просто слушайте. Потом отлистайте колесом или пальцем: появится кнопка возврата.')}</p>
  ${listB(P204[0], [['fl-on',T('Start','Начало')],['fl-play',T('First','Первая')],['fl-mid',T('Middle','Середина')],['fl-last',T('Last','Последняя')],['fl-phone',T('Not saved','Не сохранён')]])}
  ${listB(P204[1], [['fl-up',T('Line above','Реплика выше')],['fl-down',T('Line below','Реплика ниже')],['fl-draft',T('Not saved','Не сохранён')]])}
  ${listB(P204[2], [['fl-wait',T('Preparing','Готовим запись')],['fl-came',T('It came, you scrolled','Пришла, а вы листали')],['fl-fail',T('Failure','Сбой')],['fl-limit',T('Long message','Длинный текст')]])}
  ${listB(P204[3], [['fl-tr',T('Translation','Перевод')],['fl-tr-up',T('And scrolled away','И отлистали')],['fl-tall',T('Higher than the screen','Выше экрана')],['fl-ser',T('Series','Серия')],['fl-ser-up',T('Series, scrolled away','Серия, отлистали')]])}
  ${listB(P204[4], [['xl-80',T('80 characters','80 символов')],['xl-40',T('40 letters','40 букв')],['xl-short',T('Short ones','Короткие подряд')],['xl-rtl',T('Right to left','Справа налево')],['xl-rtl-up',T('And scrolled away','И отлистали')]])}
  <div class="opts2 gapv"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`;
console.assert(LINES204().length === 14 && EDGE204()[0][1].length === 80, 'follow');
