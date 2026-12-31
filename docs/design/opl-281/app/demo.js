/* OPL-267: this earlier prototype plays the app inside the site mockup. On the real site the demo is the app itself.
   Eight cards, Indonesian with English and German, a draft to check, and one message for everything a browser demo cannot do. */
history.pushState = history.replaceState.bind(history); // Back in the browser leaves the demo, never a screen of it
const EN_DE = {payung:['umbrella','Regenschirm'], hujan:['rain','Regen'], berangkat:['to depart','abfahren'], terlambat:['late','zu spät'], jendela:['window','Fenster'], langit:['sky','Himmel'], kehujanan:['to get caught in the rain','in den Regen kommen'], jaket:['jacket','Jacke'], stasiun:['station','Bahnhof'], taksi:['taxi','Taxi'], dingin:['cold','kalt'], musik:['music','Musik']};
const enDe = w => [w, Object.defineProperty({EN:EN_DE[w][0], DE:EN_DE[w][1]}, 'RU', {value:EN_DE[w][0]})]; // RU stays readable for the old screens, but is never listed
W.forEach((w, i) => W[i] = enDe(w[0])); W.push(enDe('jaket'));
const C8 = Object.keys(EN_DE).map(enDe), at8 = w => C8.findIndex(c => c[0] === w);
[['q','jaket','payung langit musik'], ['q','hujan','jendela dingin jaket'], ['listen','stasiun','taksi hujan langit'], ['recall','payung','jendela terlambat jaket'], ['q','kehujanan','terlambat payung dingin'], ['listen','musik','stasiun jaket hujan'], ['recall','taksi','langit berangkat hujan'], ['q','langit','hujan stasiun jendela']].forEach(([dir, w, no], i) => {
  const id = `c${i + 1}`; DIR[id] = {...DIR[dir], n:i + 1, m:8, right:at8(w), wrong:no.split(' ').map(at8), next:i < 7 ? `c${i + 2}-q` : 'today-done'};
  [['q'], ['ok','good'], ['bad','bad'], ['idk','idk']].forEach(([k, r]) => add('Demo', `${id}-${k}`, id, withW(C8, () => choice(id, r))));
});
Object.assign(DAY, {today:[8,8], 'today-half':[4,8], 'today-few':[1,8], 'today-done':[0,8]});
const FIX = [['24 cards reviewed','8 cards reviewed'], ['3 photos, not sent yet','8 words to check'], ['data-go="photos"','data-go="check"'], ['18 words','8 words'], ['Save 17 words','Save 7 words'], ['Русский, English','English, Deutsch'], ['8 of them are new','3 of them are new'], ['data-go="review-q"','data-go="c1-q"'], ['data-go="lq-q"','data-go="c1-q"'], ['value="Lesson 3. Weather"','value="Lesson 4. After the rain"'], ['Посмотри на небо! Совсем тёмное.','Look at the sky! It is so dark.'], ['Ничего. Я уже опаздываю, надо выходить.','Never mind. I am already late, I have to go now.'], ['Возьми зонт! А то попадёшь под дождь.','Take an umbrella! You will get caught in the rain.'], ['А где зонт?','Where is the umbrella?'], ['Там, у окна.','Over there, by the window.'], ['Но этот зонт маленький и розовый!','But this umbrella is small and pink!'], ['Дождю всё равно, какого он цвета.','The rain does not care about the colour.'], ['data-go="dlg"','data-go="rs"']];
S.forEach(s => { const f = s.f; s.f = (...a) => FIX.reduce((h, [x, y]) => h.replaceAll(x, y), f(...a)); });
// the demo has one lesson and one draft
const list8 = S.find(s => s.id === 'lessons'), all8 = list8.f;
const DRAFT8 = `<button class="les" data-go="check" style="margin-bottom:8px"><span class="g"><span class="hl">Draft. Lesson 4. After the rain</span><br><span class="sub">8 words to check</span></span>${I('r')}</button>`;
list8.f = () => all8().replace(/<button class="les lc" data-go="(?!lesson")[\s\S]*?<\/button>/g, '').replace('<button class="les lc" data-go="lesson"', DRAFT8 + '$&');
for (const id of ['today','today-half','today-few','today-done']) { const s = S.find(s => s.id === id), f = s.f; s.f = () => f().replace(/<button class="les"[^>]*><span class="g"><span class="hl" dir="auto">(?!Lesson 3)[\s\S]*?<\/button>/g, ''); }
// one message for the camera, photos and PDF, a new text, AI and voice settings, the backup and the settings of the phone
const NOT_HERE = /^(new|photos|picker|src-|text-new|ser-new|ai|voice|vs-|model|vmodel|free-key|export|import|hints|locked|dl|re$|manual)/;
const inApp = () => `<div class="ov" data-inapp><div class="sheet" role="dialog" aria-modal="true" aria-labelledby="ia"><div style="width:88px;margin:0 auto">${blob('blot')}</div><p class="t center gap2" id="ia">This part is in the app</p><p class="gap2 center">Photos, files, AI and phone settings don’t work in the browser demo. Install OpenPagelex to use them.</p><div class="gap">${B('p','Install the app').replace('<button','<button data-install')}</div><div class="gap2">${B('s','Back to the demo').replace('<button','<button data-stay')}</div></div></div>`;
let from8 = null;
const stay8 = () => { document.querySelector('[data-inapp]')?.remove(); document.querySelectorAll('.phone>[inert]').forEach(x => x.inert = false); from8?.focus({preventScroll:true}); };
document.addEventListener('click', e => {
  const b = e.target.closest('[data-go]');
  if (b && NOT_HERE.test(b.dataset.go)) { e.stopImmediatePropagation(); from8 = b; const p = b.closest('.phone'); p.insertAdjacentHTML('beforeend', inApp()); Ink.enter(p); [...p.children].forEach(x => x.inert = !x.matches('[data-inapp]')); const d = p.querySelector('[data-inapp] .sheet'); d.tabIndex = -1; return d.focus({preventScroll:true}); }
  if (e.target.closest('[data-stay]') || e.target.matches('[data-inapp]')) { e.stopImmediatePropagation(); return stay8(); }
  if (e.target.closest('[data-install]')) { e.stopImmediatePropagation(); parent.postMessage('install', '*'); stay8(); }
}, true);
document.addEventListener('keydown', e => { if (e.key !== 'Escape') return; if (document.querySelector('[data-inapp]')) return stay8(); if (!document.querySelector('.ov')) parent.postMessage('leave', '*'); });
addEventListener('load', () => parent.postMessage('ready', '*'));
addEventListener('message', e => { if (e.data === 'show-in-app') document.querySelector('[data-go=settings]')?.click(), setTimeout(() => document.querySelector('[data-go^=export],[data-go^=ai]').click(), 300); });
