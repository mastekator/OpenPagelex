/* ---------- OPL-210: a hint when the chosen model is not a recommended one. Only for texts ---------- */
const P210 = [T('1. Choosing a model','1. Выбор модели'), T('2. The new text','2. Новый текст'), T('3. The ready text','3. Готовый текст'), T('4. Edge cases','4. Крайние случаи')];
const LITE = 'gemini-3.5-flash-lite', live210 = !q.get('view');
const mn = m => `<b dir="ltr">${m.length > 24 || SCALE > 1.3 ? m : m.replace(/-/g, '\u2011')}</b>`; // left to right in any language; a name up to 24 characters stays in one line; a longer one, or any with larger text, breaks after a hyphen first
let WROTE = (live210 && sessionStorage.getItem('wrote')) || LITE; // the model the draft came from. The app keeps it in the screen, not in the database
const plate = (html, btn) => `<section class="note mh" aria-label="${T('About the model','О модели')}">${I('pen')}<div class="g"><p>${html}</p>${btn || ''}</div></section>`;
const chooseB = back => B('q go',CHOOSE + I('r'),back + '-model').replace('<button',`<button data-via="${back}-load"`);
// before sending. rec: the first recommended model of the chosen provider
const hintNew = (rec = REC) => rec.includes(MODEL) ? '' : plate(T(
  `With ${mn(MODEL)}, the text may make less sense. We recommend ${mn(rec[0])}, but it can take a few minutes.`,
  `С моделью ${mn(MODEL)} текст может выйти менее связным. Советуем ${mn(rec[0])}, но ждать, возможно, придётся несколько минут.`), chooseB('hn'));
// under a text that is not saved yet
const hintDraft = (rec = REC) => MODEL !== WROTE ? plate(T(
  `${mn(MODEL)} is chosen now. Press “Rewrite” and it will write a new text instead of this one.`,
  `Теперь выбрана модель ${mn(MODEL)}. Нажмите «Заново», и она напишет новый текст вместо этого.`)).replace('<section','<section role="status"') : rec.includes(WROTE) ? '' : plate(T(
  `This text was written by ${mn(WROTE)}. It may make more sense with ${mn(rec[0])}, but that can take a few minutes.`,
  `Текст написала модель ${mn(WROTE)}. С ${mn(rec[0])} он может выйти связнее, но ждать, возможно, придётся несколько минут.`), chooseB('hd'));

const goto210 = (s, m) => Object.entries(m).reduce((a, [x, y]) => a.replaceAll(`data-go="${x}"`, `data-go="${y}"`), s);
const new210 = rec => newText(1, KIND, LEN).replace(/<p>.*?<\/p>/, p => hintNew(rec) || p).replace(/data-go="(text|dlg)-send"/, 'data-go="h-send"').replace('data-go="lesson-texts"','data-go="ser-texts"');
const kind210 = () => LEN === 'series' ? T('a series of 4 parts','серия из 4 частей') : LENL[LEN];
const send210 = from => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${T(`${N5} words with translations`,`${N5} слов с переводом`)}</h2><div class="grp">${W5.slice(0,5).map(w=>`<div class="li" style="min-height:44px;padding:8px 0"><span class="g w">${w[0]}</span><span class="v">${w[1].RU}</span></div>`).join('')}</div>${B('q',T(`Show all ${N5}`,`Показать все ${N5}`))}<h2 style="margin-top:8px">${T('Kind and length','Вид и длина')}</h2><p>${NAMEK[KIND]}, ${kind210()}</p><h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский</p>`), foot:sendFoot('h-writing', from)});
const writing210 = () => page({body:empty(LEN === 'series' ? T('Writing a series','Пишем серию') : KIND === 'dlg' ? T('Writing a dialogue','Пишем диалог') : T('Writing a story','Пишем рассказ'),(LEN === 'series' ? T('4 parts. ','4 части. ') : '') + T('This can take a few minutes.','Это может занять несколько минут.')).replace(/<\/div>$/, `${waitBar(T('Writing','Пишем'),'gap6')}</div>`), foot:B('q',T('Cancel','Отмена'),'hn-live')});
// the made-up result has fewer words when the model is not a recommended one
const draft210 = (o = {}) => { const ser = LEN === 'series', weak = !(o.rec || REC).includes(WROTE), k = KIND;
  const s = ser ? serDraft('hd', k) : read(k, {say:k + '-draft-play', hint:o.hint});
  return goto210(s.replace(/(\d+)( of \d+ words used)/, (_, n, t) => (weak ? ser ? 15 : 7 : n) + t).replace(/(использовано )\d+/, (x, t) => weak ? t + (ser ? 15 : 7) : x)
    .replace(/(<div class="tx"[^>]*>.*?<p class="sub">.*?<\/p>)/s, (x) => x + hintDraft(o.rec)), {[k + '-send']:'h-again', 'ser-again-send':'h-again', 'serd-again-send':'h-again'}); };


// c: {m: chosen model, w: the model of the draft, k: kind, l: length}. A state screen sets them; on the live phone the next screens go on from there, a gallery puts everything back
const withC = (c, f) => () => { const keep = [MODEL, WROTE, KIND, LEN], set = ([m, w, k, l]) => { MODEL = m; WROTE = w; KIND = k; LEN = l; };
  set([c.m || LITE, c.w || LITE, c.k || 'dlg', c.l || 'series']); if (live210) { sessionStorage.setItem('m', MODEL); sessionStorage.setItem('wrote', WROTE); return f(); } try { return f(); } finally { set(keep); } };
const HEL = {m:REC[0]}, add210 = (g, id, name, c, f) => add(P210[g], id, name, c ? withC(c, f) : f);
const auto = c => live210 ? 0 : c, withC0 = (c, f) => live210 ? f : withC(c, f); // on the live phone this screen shows what has been chosen
const model210 = (id, st) => model({st, to:id, back:[id,T('Back','Назад')]});
add210(0,'hn',T('A model outside the recommended ones is chosen','Выбрана модель не из рекомендованных'), {}, () => new210());
add210(0,'hn-load',T('One press leads to the models','Одно нажатие ведёт к моделям'), auto({}), () => model210('hn-live','load'));
add210(0,'hn-model',T('The list has come: the recommended ones are on top','Список пришёл: рекомендованные сверху'), auto({}), () => model210('hn-live'));
add210(0,'hn-ok',T('Back again: kind and length are kept, the hint is gone','Возврат: вид и длина на месте, подсказки нет'), HEL, () => new210());
add210(0,'h-send',T('What will be sent: the model that was chosen','«Что уйдёт в ИИ»: модель, которую выбрали'), auto(HEL), () => send210('hn-live'));
add210(0,'h-writing',T('Writing','Пишем'), auto(HEL), writing210);
add210(1,'hn-story',T('A short story','Короткий рассказ'), {k:'text',l:'short'}, () => new210());
add210(1,'hn-other',T('Another model outside the recommended ones: the hint stays','Выбрали другую, тоже не из рекомендованных: подсказка остаётся'), {m:'gemini-4-neon'}, () => new210());
add210(1,'hn-second',T('The second recommended model: no hint','Вторая рекомендованная: подсказки нет'), {m:REC[1]}, () => new210());
add210(1,'hn-net',T('No internet: the recommended ones can still be chosen','Нет сети: рекомендованные всё равно можно выбрать'), {}, () => model210('hn-live','net'));
add210(2,'hd',T('Written by a model outside the recommended ones','Написала модель не из рекомендованных'), {}, () => draft210());
add210(2,'hd-load',T('Loading the models','Загрузка моделей'), auto({}), () => model210('hd-live','load'));
add210(2,'hd-model',T('Choosing a model','Выбор модели'), auto({}), () => model210('hd-live'));
add210(2,'hd-ok',T('Back again: the draft is in place, “Rewrite” is next','Возврат: черновик на месте, дальше «Заново»'), {...HEL,w:LITE}, () => draft210());
add('A hint about the model: the live phone','hn-live','New text with what has been chosen', withC0(HEL, () => new210()));
add('A hint about the model: the live phone','hd-live','The ready text of the chosen model', withC0({...HEL,w:LITE}, () => draft210()));
add210(2,'h-again',T('Rewrite: what will be sent','«Заново»: что уйдёт в ИИ'), auto(HEL), () => send210('hd-live'));
add210(2,'hd-good',T('Written by the recommended model: no hint','Написала рекомендованная: подсказки нет'), {...HEL,w:REC[0]}, () => draft210());
add210(2,'hd-one',T('One dialogue, together with the hint about the voice','Один диалог, вместе с подсказкой о голосе'), {l:'short'}, () => draft210({hint:1}));
add210(2,'hd-saved',T('Saved: no hint','Сохранён: подсказки нет'), {l:'short'}, () => read('dlg',{saved:1,say:'dlg-ask'}));
// names from other lists: the longest one of a trained model, one without a hyphen, a long recommended one
const GPT = ['gpt-6.2-sol','gpt-6-luna'];
add210(3,'hx-long',T('A model name of 71 characters','Название модели из 71 символа'), {m:FT}, () => new210(GPT));
add210(3,'hx-word',T('40 characters without a hyphen, both names','40 символов без дефиса, оба названия'), {m:NAME40}, () => new210([NAME40.slice(0,-2) + '41']));
add210(3,'hx-draft',T('The ready text: a name of 71 characters','Готовый текст: название из 71 символа'), {m:FT,w:FT}, () => draft210({rec:GPT}));
add210(3,'hx-now',T('Chosen now: a name of 71 characters','Теперь выбрана: название из 71 символа'), {m:FT,w:NAME40}, () => draft210({rec:GPT}));
add210(3,'hx-title',T('A title of 80 characters','Название текста из 80 символов'), {l:'short'}, withData({TITLE:phrase80}, () => draft210()));
add210(3,'hx-rtl',T('Right to left','Справа налево'), {l:'short'}, withData({RTL:1,NM:['ليلى','سامر']}, () => draft210()));

const open210 = (phone, how = {}) => { if (all || how.cut || one.id !== 'h-writing') return; WROTE = MODEL; sessionStorage.setItem('wrote', WROTE); setTimeout(() => one.id === 'h-writing' && nav({screen:'hd-live'}, {script:1}), (REC.includes(MODEL) ? 6000 : 1800) / Ink.rate); };
const inside210 = () => `<h2>${T('A hint about the model','Подсказка о модели')}</h2><p>${T('Change the kind and the length, press “Choose a model”, pick the recommended one and go on to the ready text. The phone is live.','Поменяйте вид и длину, нажмите «Выбрать модель», возьмите рекомендованную и дойдите до готового текста. Телефон живой.')}</p>
  ${listB(P210[1], [['hn',T('With the hint','С подсказкой')],['hn-ok',T('After the choice','После выбора')],['hn-story',T('Short story','Короткий рассказ')],['hn-other',T('Another one, not recommended','Другая, не из рекомендованных')],['hn-net',T('No internet','Нет сети')]])}
  ${listB(P210[2], [['hd',T('With the hint','С подсказкой')],['hd-ok',T('After the choice','После выбора')],['hd-good',T('Recommended','Рекомендованная')],['hd-one',T('One dialogue, two hints','Один диалог, две подсказки')],['hd-saved',T('Saved','Сохранён')]])}
  ${listB(P210[3], [['hx-long',T('71 characters','71 символ')],['hx-word',T('40 without a hyphen','40 без дефиса')],['hx-draft',T('71, ready text','71, готовый текст')],['hx-now',T('71, chosen now','71, теперь выбрана')],['hx-title',T('Long title','Длинное название')],['hx-rtl',T('Right to left','Справа налево')]])}`;
console.assert(FT.length === 71, 'FT', FT.length);
