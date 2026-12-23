// The viewer panel writes these: ?screen=<id> &view=all (gallery) | motion (motion lab) &theme=light|dark &lang=en &scale=1.5 (Dynamic Type)
let q = new URLSearchParams(location.search); const ru = q.get('lang') !== 'en';
const T = (en, r) => ru ? r : en;
const P = {
  sun:'<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4"/>',
  book:'<path d="M12 6c-2-1.5-5-2-8-2v14c3 0 6 .5 8 2 2-1.5 5-2 8-2V4c-3 0-6 .5-8 2zM12 6v14"/>',
  gear:'<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
  cam:'<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
  pic:'<path d="M4 5h16v14H4zM4 16l5-5 4 4 2-2 5 5"/><circle cx="15.5" cy="9" r="1"/>',
  pen:'<path d="m4 20 1-4L16 5l3 3L8 19zM14 7l3 3"/>', say:'<path d="M4 10v4h3l5 4V6l-5 4zM15.5 9a4 4 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"/>',
  ok:'<path d="m5 12.5 4.5 4.5L19 7.5"/>', x:'<path d="M6 6l12 12M18 6 6 18"/>', r:'<path d="m9 5 7 7-7 7"/>', l:'<path d="m15 5-7 7 7 7"/>',
  plus:'<path d="M12 5v14M5 12h14"/>', bin:'<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5"/>', crop:'<path d="M7 2v15h15M2 7h15v15"/>',
  drag:'<path d="M5 9h14M5 15h14"/>', find:'<circle cx="11" cy="11" r="6"/><path d="m16 16 4 4"/>', warn:'<path d="M12 4 2.5 20h19zM12 10v4M12 17v.01"/>',
  more:'<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>',
  lock:'<path d="M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3"/>', text:'<path d="M5 6h14M5 10h14M5 14h14M5 18h8"/>', up:'<path d="M12 15V4M8 8l4-4 4 4M5 13v7h14v-7"/>', down:'<path d="M12 4v11M8 11l4 4 4-4M5 16v4h14v-4"/>'
};
const I = (n, c='') => `<svg class="i ${c}" viewBox="0 0 24 24" aria-hidden="true">${P[n]}</svg>`;
const go = id => id ? ` data-go="${id}"` : '';
const B = (k, label, to, ic) => `<button class="btn ${k}"${go(to)}>${ic ? I(ic) : ''}${label}</button>`;
const IB = (ic, label, to) => `<button class="ib" aria-label="${label}"${go(to)}>${I(ic)}</button>`;
const SAY = w => IB('say', T('Play: ','Озвучить: ') + w);
const nb = (label, to, b) => `<button class="nb ${b?'b':''}"${go(to)}>${label}</button>`;
const back = (label, to) => nb(I('l') + label, to);
const li = (main, o={}) => `<button class="li ${o.c||''} ${o.v!=null?'kv':''}"${go(o.to)}>${o.ic?I(o.ic,'ti'):''}<span class="g">${main}</span>${o.v!=null?`<span class="v">${o.v}</span>`:''}${o.end||(o.to?I('r'):'')}</button>`;
const two = (a, b) => `<span class="hl">${a}</span><br><span class="sub">${b}</span>`;
const note = (k, ic, s) => `<div class="note ${k}">${I(ic)}<span>${s}</span></div>`;
const field = (l, v, o={}) => `<label class="field ${o.err?'err':''}"><span>${l}</span><input class="${o.w?'w':''}" dir="auto" value="${v}" placeholder="${o.ph||''}">${o.err?`<span class="bad">${o.err}</span>`:''}</label>`;
const TR = (o, big) => `<span class="tr ${big?'big':''}">${Object.entries(o).map(([k,v])=>`<b>${k}</b><span dir="auto">${v}</span>`).join('')}</span>`;
const KBD = `<div class="kbd" aria-hidden="true">${['qwertyuiop','asdfghjkl','zxcvbnm'].map((r, i) => `<div>${i===2?'<i class="fn">⇧</i>':''}${[...r].map(k=>`<i>${k}</i>`).join('')}${i===2?'<i class="fn">⌫</i>':''}</div>`).join('')}<div><i class="fn">123</i><i class="sp1">spasi</i><i class="fn">-</i></div></div>`;

/* ---------- blots: slots only, ink.js draws the characters into them ---------- */
const blob = (who, mood = '', cue = '') => `<span class="char" aria-hidden="true" data-who="${who}" data-mood="${mood}" data-cue="${cue}"></span>`;
const duo = (m = '') => `<div class="duo">${blob('blot', m)}${blob('pink', m)}</div>`;
// The Today blot. left = cards still to do / cards the day started with, 1..0. Size here, shape and face in Ink.day
const blotScale = left => lerp(.44, 1, left);
const dayBlot = (left, out) => `<span class="char" aria-hidden="true" data-who="blot" data-left="${left}" data-out="${out ? 1 : ''}"></span>`;
const tabs = on => `<nav class="tabs" aria-label="${T('Sections','Разделы')}">${[['sun',T('Today','Сегодня'),'today'],['book',T('Lessons','Параграфы'),'lessons'],['gear',T('Settings','Настройки'),'settings']].map((t,i)=>`<button ${i===on?'class="on" aria-current="page"':''}${go(t[2])}>${I(t[0])}${t[1]}</button>`).join('')}</nav>`;
const STATUS = '<div class="status" aria-hidden="true"><span>9:41</span><i></i></div>', HOME = '<div class="home" aria-hidden="true"></div>';
// o.work: a working screen, calm and without characters. o.res: answer panel. o.tone: colours the bottom bar like the panel
const page = o => `<div class="phone ${o.work?'work':''}"><div class="scroll"><header class="top">${STATUS}${o.bar||(o.nav===false?'':`<div class="nav"><span>${o.left||''}</span>${o.title?`<h1>${o.title}</h1>`:`<span class="late" aria-hidden="true" dir="auto">${o.large||''}</span>`}<span>${o.right||''}</span></div>`)}</header>
<main>${o.large?`<h1 class="lt" dir="auto">${o.large}</h1>`:''}${o.body}${o.tab!=null&&o.foot?`<div class="gap">${o.foot}</div>`:''}</main>${o.res||''}<div class="dock ${o.tab!=null?'tabbed':''} ${o.tone||''}">${o.tab!=null?tabs(o.tab):o.foot?`<footer>${o.foot}</footer>`:''}${o.kbd?KBD:''}${HOME}</div></div>${o.over||''}</div>`;
const sheet = s => `<div class="ov"><div class="sheet" role="dialog" aria-modal="true" aria-label="${(s.match(/<(?:p class="t"|h1)>([^<]+)/) || [])[1] || ''}">${s}</div></div>`;
const alert_ = (t, s, b) => `<div class="ov mid"><div class="alert" role="alertdialog" aria-modal="true" aria-label="${t}"><p class="hl">${t}</p><p class="sub gap2">${s}</p><div class="gap2">${b}</div></div></div>`;
const empty = (t, s, art = duo()) => `<div class="mid0">${art}<p class="t">${t}</p><p class="sub">${s}</p></div>`;
const paper = n => `<div class="paper"><b>${['Hujan di pasar','Kosakata','Latihan','Percakapan'][n]}</b><hr><hr><hr>payung — umbrella<br>jendela — window<br>terlambat — late<hr><hr><hr><hr>berangkat — to leave<br>langit — sky<hr><hr><hr></div>`;
let L3 = T('Lesson 3. Weather','Урок 3. Погода'), TITLE = 'Payung di dekat jendela', NOTE0 = T('only about people','только о людях'), NOTE = NOTE0;
const L2 = T('Lesson 2. At the market','Урок 2. На рынке'), L1 = T('Lesson 1. My home','Урок 1. Мой дом');
let W = [['payung',{RU:'зонт',EN:'umbrella'}],['hujan',{RU:'дождь',EN:'rain'}],['berangkat',{RU:'отправляться',EN:'to depart'}],['terlambat',{RU:'опаздывать',EN:'late'}],['jendela',{RU:'окно',EN:'window'}],['langit',{RU:'небо',EN:'sky'}],['kehujanan',{RU:'попасть под дождь',EN:'to get caught in the rain'}]];
const wrow = (w, o={}) => `<div class="li ${o.c||''}"><button class="g"${go(o.to||'word-edit')}><span class="w" dir="auto">${w[0]}</span>${TR(w[1])}${o.tag||''}</button>${o.end||SAY(w[0])}</div>`;
const card = (main, o={}) => `<button class="les"${go(o.to)}><span class="g">${main}</span>${o.n!=null?`<b class="badge">${o.n}</b>`:I('r')}</button>`;
const wcard = (w, o={}) => `<div class="les"><span class="g"><button${go(o.to||'word-edit')}><span class="w" dir="auto">${w[0]}</span>${TR(w[1])}</button></span>${SAY(w[0])}</div>`;
const PROV = 'Example AI', MODEL = 'model-1';
const cancel = to => nb(T('Cancel','Отмена'), to);
const S = [];
const add = (g, id, name, f) => S.push({g, id, name, f});

/* ---------- First run ---------- */
const langs = [['Bahasa Indonesia','id'],['Deutsch','de'],['English','en'],['Español','es'],['Français','fr'],['ქართული','ka'],['日本語','ja'],['العربية','ar'],['Türkçe','tr']];
const search = () => `<input class="inp" type="search" aria-label="${T('Search languages','Поиск языка')}" placeholder="${T('Name or code','Название или код')}">`;
const FR = 'First run';
const langList = sel => search() + `<div class="grp gap2">${langs.filter(l=>sel||l[1]!=='id'&&l[1]!=='en').map(l=>li(`<span dir="auto">${l[0]}</span>`,{v:l[1],to:sel?'':'hints',end:l[1]===sel?I('ok','ti'):' '})).join('')}</div>`;
add(FR,'start-language','Language to learn', () => page({work:1, nav:false, large:T('What language are you learning?','Какой язык вы учите?'),
  body:langList('id'), foot:B('p',T('Next','Дальше'),'start-hints')}));
const hintRows = del => `<div class="li"><span class="g">${two('Русский',T('Main: shown first in review','Основной: с него спрашиваем в повторении'))}</span>${del?IB('bin',T('Remove Russian','Удалить: русский'),'hint-delete'):''}${I('drag')}</div><div class="li"><span class="g hl">English</span>${del?IB('bin',T('Remove English','Удалить: английский'),'hint-delete'):''}${I('drag')}</div>`;
add(FR,'start-hints','Hint languages', () => page({work:1, left:back(T('Back','Назад'),'start-language'), large:T('Translate into','На какие языки переводить?'),
  body:`<p class="sub">${T('Drag to change the order. The first language is the main one.','Порядок меняется перетаскиванием. Первый язык — основной.')}</p><div class="grp gap">${hintRows(true)}</div>${B('q',T('Add a language','Добавить язык'),'hint-add',"plus")}`, foot:B('p',T('Next','Дальше'),'start-key')}));
const keyForm = (v, err) => `<div class="grp">${li(T('Provider','Провайдер'),{v:PROV,to:'ai'})}${li(T('Model','Модель'),{v:MODEL,to:'ai'})}</div>${field(T('API key','Ключ API'),v,{ph:T('Paste the key','Вставьте ключ'),err})}`;
add(FR,'start-key','AI key, optional', () => page({work:1, left:back(T('Back','Назад'),'start-hints'), large:T('Your AI key','Ваш ключ ИИ'),
  body:`<p>${T('AI reads words from textbook photos and writes short texts. It needs your own provider key.','ИИ находит слова на фото учебника и пишет короткие тексты. Для этого нужен ваш ключ провайдера.')}</p><div class="gap">${keyForm('')}</div><p class="foot gap2">${T('The key stays in this iPhone’s Keychain. You can add words by hand without it.','Ключ хранится в Связке ключей этого iPhone. Вводить слова вручную можно и без него.')}</p>`,
  foot:B('p',T('Check and save','Проверить и сохранить'),'today-empty')+B('q',T('Skip for now','Пока пропустить'),'today-empty')}));

/* ---------- Today ---------- */
const TD='Today';
const plural = (n, one, few, many) => n % 10 === 1 && n % 100 !== 11 ? one : n % 10 > 1 && n % 10 < 5 && (n % 100 < 12 || n % 100 > 14) ? few : many;
const cards = n => T(n === 1 ? 'card' : 'cards', plural(n, 'карточка', 'карточки', 'карточек'));
// The steps of a day: cards left / cards the day started with. The viewer panel switches them
const DAY = {today:[24,24], 'today-half':[12,24], 'today-few':[3,24], 'today-done':[0,24], 'today-200':[200,200], 'today-added':[29,41,.5]};
// the third number is the lowest share already reached today: the blot never grows back
const share = id => Math.min(DAY[id][0] / DAY[id][1], DAY[id][2] ?? 1);
const BIG = +q.get('scale') > 1.2; // large system text: the number never fits inside
const pool = (left, n) => {
  const inside = left >= .75 && n < 1000 && !BIG, num = n ? `<p class="num ${inside?'in':'out'}">${n}<small>${cards(n)}</small></p>` : '', m = left ? '' : 'good';
  return `<div class="pool" style="--kin:${lerp(.68,1,left)}"><div class="p1"${left?'':' style="bottom:auto;top:120px"'}>${blob('pink', m)}</div><div class="p2">${blob('amber', m)}</div><div class="main" style="--k:${blotScale(left)}">${dayBlot(left, !inside)}${inside?num:''}</div>${inside?'':num}${n?'':`<p class="t late1" style="margin-top:20px">${T('All done for today','На сегодня всё')}</p><p class="sub late1 gap2">${T('24 cards reviewed. Tomorrow: 17.','Повторили 24 карточки. Завтра — 17.')}</p>`}</div>`;
};
const H1 = `<h1 class="lt ctr">${T('Today','Сегодня')}</h1>`;
const today = (id, rows, fresh) => page({nav:false, tab:0, body:`${H1}${pool(share(id), DAY[id][0])}${DAY[id][0] ? B('p',T('Review','Повторять'),'review-q')+(fresh?`<p class="sub ctr gap2">${T(`${fresh} of them are new`,`Из них новых: ${fresh}`)}</p>`:'') : ''}
  <h2>${DAY[id][0] ? T('Review one lesson','Повторить один параграф') : T('Practice before class','Потренироваться перед уроком')}</h2>${[L3,L2,L1].slice(0, rows.length).map((l, i) => card(`<span class="hl" dir="auto">${l}</span>`, DAY[id][0] ? {n:rows[i], to:'review-q'} : {to:'exercises'})).join('')}`});
add(TD,'today','Start of the day: everything ahead', () => today('today',[14,7,3],8));
add(TD,'today-half','Half done', () => today('today-half',[7,3,2],4));
add(TD,'today-few','Almost done', () => today('today-few',[3]));
add(TD,'today-done','All done', () => today('today-done',[0,0,0]));
add(TD,'today-added','A lesson was added at midday: more cards, the blot does not grow', () => today('today-added',[17,7,5],20));
add(TD,'today-200','Start of the day after a break: 200 cards, the same blot', () => today('today-200',[126,58,16],20));
add(TD,'today-empty','No lessons yet', () => page({nav:false, tab:0, body:H1+empty(T('Start with a page from your textbook','Начните со страницы учебника'),T('Take a photo of a lesson. Its words will be ready to review in a couple of minutes.','Сфотографируйте параграф, и через пару минут его слова можно будет повторять.')), foot:B('p',T('Take a photo','Сфотографировать'),'photos','cam')+B('q',T('Enter words by hand','Ввести слова вручную'),'manual')}));
add(TD,'today-one-word','Too few words to review', () => page({nav:false, tab:0, body:H1+empty(T('Add at least one more word','Добавьте ещё хотя бы одно слово'),T('Answer options need at least two words with different translations.','Чтобы получились варианты ответа, нужны хотя бы два слова с разным переводом.')), foot:B('p',T('Add a word','Добавить слово'),'word-edit','plus')}));

/* ---------- Lessons ---------- */
const LS='Lessons', plusB = IB('plus',T('New lesson','Новый параграф'),'new');
const lessons = over => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), over,
  body:`<div class="grp" style="margin-bottom:12px">${li(two(T('Draft','Черновик'),T('3 photos, not sent yet','3 фото, ещё не отправлены')),{ic:'pic',to:'photos'})}</div>${card(two(L3,T('17 words, 2 texts','17 слов, 2 текста')),{to:'lesson'})}${card(two(L2,T('23 words','23 слова')),{to:'lesson'})}${card(two(L1,T('15 words, 1 text','15 слов, 1 текст')),{to:'lesson'})}`});
add(LS,'lessons','Lesson list with a draft', () => lessons());
add(LS,'lessons-empty','Empty list', () => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body:empty(T('No lessons yet','Пока нет параграфов'),T('A lesson holds the words from one part of your textbook.','Параграф хранит слова из одного урока учебника.')), foot:B('p',T('New lesson','Новый параграф'),'new')}));
add(LS,'new','New lesson: source', () => lessons(sheet(`<p class="t">${T('New lesson','Новый параграф')}</p><div class="gap2">${li(T('Take a photo','Сделать фото'),{ic:'cam',to:'photos'})}${li(T('Choose from library','Выбрать из галереи'),{ic:'pic',to:'photos'})}${li(T('Enter words by hand','Ввести слова вручную'),{ic:'pen',to:'manual'})}</div>`)));
const seg = n => `<div class="seg gap" role="tablist"><button role="tab" aria-selected="${!n}" class="${n?'':'on'}"${go('lesson')}>${T('Words','Слова')} · ${W.length > 40 ? W.length : 17}</button><button role="tab" aria-selected="${!!n}" class="${n?'on':''}"${go('lesson-texts')}>${T('Texts','Тексты')} · 2</button></div>`;
const lesson = (over) => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), over, large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(0)}<div class="gap2">${W.map(w=>wcard(w)).join('')}</div>`});
add(LS,'lesson','Lesson: words', () => lesson());
add(LS,'lesson-texts','Lesson: texts', () => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(1)}<div class="gap2">${card(`<span class="w">${TITLE}</span><br><span class="sub">${T('Short, 12 of 17 words','Короткий, 12 из 17 слов')}</span>`,{to:'text'})}${card(`<span class="w">Pagi yang terlambat</span><br><span class="sub">${T('Medium, 17 of 17 words','Средний, 17 из 17 слов')}</span>`,{to:'text'})}</div>${B('q',T('New text','Новый текст'),'text-new','plus')}`}));
const editor = (o={}) => sheet(`<div class="nav" style="padding:0">${cancel('lesson')}<h1>${T('Word','Слово')}</h1>${nb(T('Done','Готово'),'lesson',1)}</div>${field('Bahasa Indonesia',W[0][0],{w:1})}${field(T('Russian, main','Русский, основной'),o.miss?'':W[0][1].RU,o.miss?{err:T('Without it, this word is skipped in Recall','Без него слово не попадёт во «Вспоминание»')}:{})}${field('English',W[0][1].EN)}${field(T('Note','Заметка'),'',{ph:T('Optional','Необязательно')})}<p class="foot gap2">${T('Editing does not reset progress.','Правка не сбрасывает прогресс.')}</p>${B('d',T('Delete word','Удалить слово'),'word-delete')}`);
add(LS,'lesson-menu','Lesson actions', () => lesson(sheet(`<p class="t">${L3}</p><div class="gap2">${li(T('Add words from a photo','Добавить по фото'),{ic:'cam',to:'photos'})}${li(T('Add a word','Добавить слово'),{ic:'plus',to:'word-edit'})}${li(T('Rename','Переименовать'),{ic:'pen',to:'lesson'})}</div>${B('d',T('Delete lesson','Удалить параграф'),'lesson-delete')}`)));
add(LS,'lesson-delete','Delete a lesson', () => lesson(alert_(T('Delete this lesson?','Удалить параграф?'),T('Its 17 words, 2 texts and review progress will be deleted.','Удалятся 17 слов, 2 текста и прогресс повторения.'),B('d',T('Delete','Удалить'),'lessons')+B('q',T('Cancel','Отмена'),'lesson'))));
add(LS,'word-edit','Edit a word', () => lesson(editor()));
add(LS,'word-edit-missing','Main translation missing', () => lesson(editor({miss:1})));
add(LS,'word-delete','Delete confirmation', () => lesson(alert_(T(`Delete “${W[0][0]}”?`,`Удалить «${W[0][0]}»?`),T('Its cards and review progress will be deleted too.','Его карточки и прогресс повторения тоже удалятся.'),B('d',T('Delete','Удалить'),'lesson')+B('q',T('Cancel','Отмена'),'lesson'))));
add(LS,'manual','Lesson by hand', () => page({work:1, left:cancel('lessons'), title:T('New lesson','Новый параграф'), body:field(T('Lesson name','Название параграфа'),'',{ph:T('For example, Lesson 4','Например, Урок 4')})+`<h2>${T('Words','Слова')}</h2><p class="sub">${T('Add the first word to save the lesson.','Добавьте первое слово, чтобы сохранить параграф.')}</p>${B('q',T('Add a word','Добавить слово'),'word-edit','plus')}`, foot:B('off',T('Save','Сохранить'))}));

/* ---------- Photo to words ---------- */
const PH='Photo to words';
add(PH,'photos','Photos of the draft', () => page({work:1, left:nb(T('Close','Закрыть'),'lessons'), title:T('Photos','Фото'),
  body:`<p class="sub">${T('Up to 4 photos. Crop them so only the lesson is left.','До 4 фото. Обрежьте лишнее, чтобы остался только параграф.')}</p><div class="shots gap">${[0,1,2].map(n=>`<div class="shot">${paper(n)}<div class="acts">${IB('crop',T('Crop photo ','Обрезать фото ')+(n+1),'crop')}${IB('bin',T('Delete photo ','Удалить фото ')+(n+1))}</div></div>`).join('')}<div><button class="addp"${go('new')}>${I('plus')}${T('Add a photo','Ещё фото')}</button></div></div>`, foot:B('p',T('Next','Дальше'),'ai-first')}));
add(PH,'crop','Crop', () => page({work:1, left:cancel('photos'), title:T('Crop','Обрезка'), right:nb(T('Done','Готово'),'photos',1), body:`<div style="position:relative;margin:auto 0;overflow:hidden">${paper(0).replace('class="paper"','class="paper" style="font-size:17px"')}<div style="position:absolute;inset:7% 5% 22%;border:3px solid var(--pri);box-shadow:0 0 0 400px var(--scrim)"></div></div>`, foot:`<p class="sub center">${T('Drag the corners','Потяните за углы')}</p>`}));
const sendBody = data => `<p>${T(`We will send this to <b>${PROV}</b>, model <b>${MODEL}</b>.`,`Отправим в <b>${PROV}</b>, модель <b>${MODEL}</b>.`)}</p>${data}<p class="sub gap6">${T('The data goes to the provider under its own terms. OpenPagelex has no server of its own.','Данные уйдут провайдеру по его условиям. У OpenPagelex нет своего сервера.')}</p>`;
const sendFoot = (ok, no) => B('p',T('Send','Отправить'),ok)+B('q',T('Cancel','Отмена'),no);
const LG = `<h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский, English</p>`;
const send = over => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), over, body:sendBody(`<h2>${T('3 photos','3 фото')}</h2><div class="thumbs">${[0,1,2].map(paper).join('')}</div>${LG}<h2>${T('Instructions','Инструкция')}</h2><p>${T('Find the words and phrases, translate them and suggest a lesson name.','Найти слова и выражения, перевести их и предложить название параграфа.')}</p>`), foot:sendFoot('reading','photos')});
add(PH,'ai-first','One-time AI notice', () => send(sheet(`<p class="t">${T('Before your first photo','Перед первой отправкой')}</p><p class="gap2">${T('The provider will receive photos of your textbook pages and may keep them under its own rules.','Провайдер получит фото страниц учебника и может хранить их по своим правилам.')}</p><p class="gap2">${T('You will see what is being sent every time.','Каждый раз перед отправкой вы увидите, что именно уходит.')}</p><div class="gap">${B('p',T('Got it','Понятно'),'send')}</div>`)));
add(PH,'send','What will be sent', () => send());
add(PH,'reading','Recognition in progress', () => page({work:1, body:`<div class="mid0"><div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div><p class="t gap6">${T('Finding words in 3 photos','Ищем слова на 3 фото')}</p><p class="sub">${T('This can take a minute. If you leave, the photos stay in the draft.','Это может занять минуту. Если выйти, фото останутся в черновике.')}</p><div class="bar gap6" role="progressbar" aria-label="${T('Finding words','Ищем слова')}"><i class="wait"></i></div></div>`, foot:B('q',T('Cancel','Отмена'),'photos')}));
const tag = (k, ic, s) => `<span class="tagline ${k}">${I(ic)}${s}</span>`;
const check = (top='', over) => page({work:1, over, left:nb(T('Close','Закрыть'),'lessons'), title:T('Check the words','Проверьте слова'),
  body:top+field(T('Lesson name','Название параграфа'),L3)+`<div class="row2 gap" style="align-items:center"><span class="g hl" style="flex:1">${W.length > 40 ? T('52 words','52 слова') : T('18 words','18 слов')}</span>${nb(T('2 to check','Проверить 2'),'check-word',1)}</div><div class="grp">${wrow(W[0])}${wrow(W[6],{tag:tag('warn','warn',T('AI is not sure','ИИ не уверен'))})}${wrow(W[4],{c:'off0',tag:tag('','book',T('Already in “Lesson 1”','Уже есть в «Урок 1»')),end:`<button class="ib" role="switch" aria-checked="false" aria-label="${T('Add anyway','Всё равно добавить')}"><i class="sw"></i></button>`})}${wrow(W[1])}${wrow(W[2])}${wrow(W[3])}${W.slice(7).map(w => wrow(w)).join('')}</div>${B('q',T('Add a word','Добавить слово'),'word-edit','plus')}`, foot:B('p',W.length > 40 ? T('Save 51 words','Сохранить 51 слово') : T('Save 17 words','Сохранить 17 слов'),'lesson')});
add(PH,'check','Check the result', () => check());
const doubt = (w, why, last) => sheet(`<div class="nav" style="padding:0">${nb(T('Close','Закрыть'),'check')}<h1>${last?T('2 of 2 to check','Проверка 2 из 2'):T('1 of 2 to check','Проверка 1 из 2')}</h1><span></span></div>${why}${field('Bahasa Indonesia',w[0],{w:1})}${field(T('Russian, main','Русский, основной'),w[1].RU)}${field('English',w[1].EN)}<div class="gap">${B('p',last?T('Done','Готово'):T('Next','Дальше'),last?'check':'check-word-2')}</div>${B('d',T('Remove from the list','Убрать из списка'),last?'check':'check-word-2')}`);
add(PH,'check-word','Doubtful words, one by one: AI is not sure', () => check('', doubt(W[6], note('w0','warn',T('AI is not sure it read this word correctly. Compare it with the textbook.','ИИ не уверен, что верно прочитал слово. Сверьте с учебником.')))));
add(PH,'check-word-2','Doubtful words, one by one: already saved', () => check('', doubt(W[4], note('','book',T('Already in “Lesson 1”. It will not be added again unless you turn it on in the list.','Уже есть в «Урок 1». Второй раз не добавится, если не включить его в списке.')), 1)));
add(PH,'check-partial','Partial answer', () => check(note('w0','warn',T('Not everything was recognized. Check against the textbook.','Распознано не всё — проверьте по учебнику.'))));
const fail = (t, s, f) => page({work:1, left:nb(T('Close','Закрыть'),'lessons'), body:`<div class="mid0"><div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div><p class="t gap6">${t}</p><p class="sub">${s}</p></div>`, foot:f});
const kept = T(' Your photos are saved in the draft.',' Фото сохранены в черновике.');
const again = B('p',T('Try again','Повторить'),'reading');
add(PH,'no-words','No words found', () => fail(T('No words found','Не удалось найти слова'),T('Lay the page flat, add light and move closer so the text is larger.','Положите страницу ровно, добавьте света и снимите крупнее.'),B('p',T('Retake','Переснять'),'photos','cam')+B('q',T('Enter by hand','Ввести вручную'),'manual')));
add(PH,'err-offline','No network', () => fail(T('No internet connection','Нет сети'),T('Connect to the internet and try again.','Подключитесь к интернету и повторите.')+kept,again));
add(PH,'err-key','Invalid key', () => fail(T('The key was not accepted','Неверный ключ'),T(`${PROV} rejected the key. Check it in settings.`,`${PROV} не принял ключ. Проверьте его в настройках.`)+kept,B('p',T('Open AI settings','Открыть настройки ИИ'),'ai')+B('q',T('Try again','Повторить'),'reading')));
add(PH,'err-limit','Provider limit', () => fail(T('Provider limit reached','Превышен лимит у провайдера'),T('Wait and try again, or check your balance with the provider.','Повторите позже или проверьте баланс у провайдера.')+kept,again));
add(PH,'err-timeout','Provider did not answer', () => fail(T('The provider did not answer','Провайдер не ответил'),T('Try again in a minute.','Повторите через минуту.')+kept,again));
add(PH,'no-key','No AI key', () => fail(T('An AI key is needed','Нужен ключ ИИ'),T('Add your provider key and the AI will read the words from your photos.','Добавьте ключ провайдера, и ИИ найдёт слова на фото.')+kept,B('p',T('Add a key','Добавить ключ'),'ai')+B('q',T('Enter by hand','Ввести вручную'),'manual')));

/* ---------- Checking a typed word: design document, section 4.2 ---------- */
const norm = s => s.trim().toLowerCase().replace(/[.!?,;:…]+$/, '').replace(/[’‘ʼ`´]/g, "'").replace(/[“”„«»]/g, '"').replace(/[‐‑–—−]/g, '-');
// One-letter slip → where it is in the right word (r) and in the typed one (t), [index, length]; anything else → null
const slip = (right, typed) => {
  const a = [...right], b = [...typed]; let i = 0, j = 0;
  while (i < a.length && i < b.length && a[i] === b[i]) i++;
  while (j < Math.min(a.length, b.length) - i && a[a.length - 1 - j] === b[b.length - 1 - j]) j++;
  const x = a.slice(i, a.length - j).join(''), y = b.slice(i, b.length - j).join(''), n = [[...x].length, [...y].length].join('');
  const kind = {'10':'missing', '01':'extra', '11':'replaced'}[n] || (n === '22' && x === [...y].reverse().join('') ? 'swapped' : null);
  if (!kind) return null;
  const word = a.slice(0, i).join('').match(/[^\s-]*$/)[0] + a.slice(i).join('').match(/^[^\s-]*/)[0];
  const gap = /^[\s-]{1,2}$/.test(x + y); // spaces and hyphens: word length does not matter
  return gap || [...word].length > 3 ? {kind, gap, x, y, r:[i, [...x].length], t:[i, [...y].length]} : null;
};
// 'ok' | 'typo' | 'synonym' | 'bad'
const SYN = 'tingkap'; // invented second word with the same translation
const judge = (right, typed) => { const a = norm(right), b = norm(typed); return a === b ? 'ok' : b === SYN ? 'synonym' : W.some(w => norm(w[0]) === b) ? 'bad' : slip(a, b) ? 'typo' : 'bad'; };
[['jendela','Jendela. ','ok'],['jendela','jendla','typo'],['jendela','jendella','typo'],['jendela','jendila','typo'],['jendela','jendeal','typo'],['jendela','jndla','bad'],['jendela','tingkap','synonym'],
 ['di dekat pintu','di dekt pintu','typo'],['di dekat pintu','da dekat pintu','bad'],['di dekat pintu','didekat pintu','typo'],['di dekat pintu','di dekat-pintu','typo'],['di mana','dimana','typo'],['di mana','di-mana','typo'],['di mana','de mana','bad'],['jalan-jalan','jalanjalan','typo'],['jalan-jalan','jalan jalan','typo'],['jendela','jen dela','typo'],['api','apa','bad'],['jendela','hujan','bad']]
  .forEach(([r, t, want]) => console.assert(judge(r, t) === want, 'judge', r, t, judge(r, t)));

/* ---------- Review ---------- */
const RV='Review';
const esc = s => s.replace(/[&<>"]/g, c => `&#${c.charCodeAt()};`);
const bar = (n, m, to) => `<div class="nav run">${IB('x',T('End session','Закончить'),to)}<div class="bar" role="progressbar" aria-label="${T('Progress','Прогресс')}" aria-valuenow="${n}" aria-valuemax="${m}"><i style="width:${n/m*100}%"></i></div><span class="cnt">${T(`${n} of ${m}`,`${n} из ${m}`)}</span></div>`;
const fit = s => s.length > 45 ? ' l' : s.length > 14 ? ' m' : '';
const big = (s, html) => `<p class="wx${fit(s)}" dir="auto">${html || s}</p>`;
const WAVE = `<svg class="wave" viewBox="0 0 786 26" preserveAspectRatio="none" aria-hidden="true"><path d="M0 27V8C30 0 60 0 95 12S165 26 205 12 290 2 320 12 370 20 393 8C423 0 453 0 488 12S558 26 598 12 683 2 713 12 763 20 786 8V27Z"/></svg>`;
const bubble = (mood, hint, body, end = '') => `<div class="ask">${blob('pink', mood)}<div class="bub"><div><p class="sub">${hint}</p>${body}</div>${end}</div></div>`;
const NOTES = on => !on && NOTE === NOTE0 ? '' : `<p class="sub">${T('Note: ','Заметка: ')}${NOTE}</p>`;
const nextB = to => B('p',T('Next','Дальше'),to);
// the panel under every answer. r: good | bad | idk
const panel_ = (r, title, body, calm) => `<section class="res ${r}">${WAVE}<div class="act">${blob('blot', r === 'idk' || calm ? '' : r, calm ? 'typo' : r)}</div><div role="status"><h2 tabindex="-1">${title}</h2>${body}</div></section>`;
const TITLES = {good:T('Correct!','Верно!'), bad:T('Incorrect','Неверно'), idk:T('Here it is','Вот ответ')};
const wordLine = (w, html) => `<div class="ans">${big(w[0], html)}${SAY(w[0])}</div>`;

const DIR = {
  q: {n:6, right:6, wrong:[3,2,1], next:'recall-q', hint:T('What does this mean?','Что это значит?'), body:w => big(w[0]), end:w => SAY(w[0]), opt:w => Object.values(w[1])[0]},
  recall: {n:7, right:0, wrong:[2,4,3], next:'listen-q', hint:T('How do you say this?','Как это сказать?'), body:w => big(w[1].RU) + `<p class="sub">${Object.values(w[1]).slice(1).map(v => `<span dir="auto">${v}</span>`).join('<br>')}</p>`, opt:w => w[0], show:1},
  listen: {n:8, right:5, wrong:[1,3,2], next:'type-q', hint:T('What does this word mean?','Что значит это слово?'), body:(w, r) => r ? big(w[0]) : `<button class="say gap2" aria-label="${T('Play again','Послушать ещё раз')}">${I('say')}</button>`, end:(w, r) => r ? SAY(w[0]) : '', opt:w => Object.values(w[1])[0]}
};
const choice = (d, r, count = 4) => {
  const D = DIR[d], w = W[D.right], list = [D.wrong[0], D.right, D.wrong[1], D.wrong[2]].slice(0, count), id = d === 'q' ? 'review' : d;
  const o = i => {
    const k = !r ? '' : i === D.right ? 'good' : r === 'bad' && i === D.wrong[0] ? 'bad' : 'dim';
    const t = `<span dir="auto">${D.opt(W[i])}${k === 'bad' ? `<small>${T('Your answer','Ваш ответ')}</small>` : k === 'good' && r !== 'good' ? `<small>${T('Correct answer','Верный ответ')}</small>` : ''}</span>${k === 'good' ? I('ok') : k === 'bad' ? I('x') : ''}`;
    return r ? `<div class="op ${k}">${t}</div>` : `<button class="op"${go(`${id}-${i === D.right ? 'ok' : 'bad'}`)}>${t}</button>`;
  };
  return page({bar:bar(D.n, 24, 'today-half'), tone:r,
    body:bubble(r === 'good' ? r : '', D.hint, D.body(w, r), D.end ? D.end(w, r) : '') + `<div class="opts${list.some(i => D.opt(W[i]).length > 24 || D.opt(W[i]).split(' ').some(x => x.length > 14)) ? ' long' : ''}">${list.map(o).join('')}</div>${r ? '' : `<div class="peek">${blob('blot','')}</div>`}`,
    res:r && panel_(r, TITLES[r], (r === 'good' ? '' : `<p>${T('This word will come back in this session.','Слово ещё вернётся в этом повторении.')}</p>`) + (D.show ? wordLine(w) : '') + TR(w[1]) + NOTES(d === 'q')),
    foot:r ? nextB(D.next) : B('s',T('I don’t know','Не знаю'),`${id}-idk`)});
};
for (const [d, id, name] of [['q','review','Recognize'],['recall','recall','Recall'],['listen','listen','Listen']]) {
  add(RV, `${id}-q`, `${name}: question`, () => choice(d));
  add(RV, `${id}-ok`, `${name}: correct`, () => choice(d, 'good'));
  add(RV, `${id}-bad`, `${name}: mistake`, () => choice(d, 'bad'));
  add(RV, `${id}-idk`, `${name}: I don’t know`, () => choice(d, 'idk'));
}
add(RV,'review-3','Few words: three options', () => choice('q', '', 3));
add(RV,'review-2','Few words: two options', () => choice('q', '', 2));
const STRESS = {RU:'достопримечательность',DE:'Regenschirmständerabdeckung',EN:'a large umbrella that you keep by the door',KA:'დიდი ქოლგა'};
const stress = r => () => { const keep = W; W = [...W]; W[6] = ['مظلة المطر الكبيرة', STRESS]; try { return choice('q', r); } finally { W = keep; } };
add(RV,'review-script','Other script, long words, 4 hint languages', stress());
add(RV,'review-script-bad','The same after a mistake', stress('bad'));

/* typing: review (almost learned words), Spelling and Dictation share one screen */
const TY = {
  type: {n:23, m:24, exit:'today-few', next:'today-done', back:T('It will come back in this session with answer options.','Слово ещё вернётся в этом повторении, уже с вариантами.')},
  spell: {n:9, m:17, exit:'lesson', next:'ex-result'},
  dict: {n:2, m:17, exit:'lesson', next:'ex-result', ear:1}
};
const hit = (s, [i, n], gap) => { const a = [...s]; return esc(a.slice(0, i).join('')) + `<em class="hit${gap && a[i] === ' ' ? ' sp0' : ''}">${gap && a[i] === ' ' ? '&nbsp;' : esc(a.slice(i, i + n).join(''))}</em>` + esc(a.slice(i + n).join('')); };
const why = s => {
  const L = {' ':[T('space','пробела'),T('space','пробел')], '-':[T('hyphen','дефиса'),T('hyphen','дефис')]}, c = esc(s.x + s.y);
  if (s.kind === 'missing') return T(`Missing ${L[c] ? L[c][0] : `letter “${c}”`}`, `Не хватает ${L[c] ? L[c][0] : `буквы «${c}»`}`);
  if (s.kind === 'extra') return T(`Extra ${L[c] ? L[c][1] : `letter “${c}”`}`, L[c] ? `Лишний ${L[c][1]}` : `Лишняя буква «${c}»`);
  if (L[s.x] && L[s.y]) return T(`It should be a ${L[s.x][1]}, not a ${L[s.y][1]}`, `Нужен ${L[s.x][1]}, а не ${L[s.y][1]}`);
  return T(`It should be “${esc(s.x)}”, not “${esc(s.y)}”`, `Нужно «${esc(s.x)}», а не «${esc(s.y)}»`);
};
// r: '' input | syn | good | typo | bad | idk
const typing = (key, r, typed = '') => {
  const K = TY[key], w = W[4], done = r && r !== 'syn', tone = r === 'typo' ? 'good' : r, s = r === 'typo' && slip(norm(w[0]), norm(typed));
  const mood = r === 'good' ? r : '', shown = typed.trim();
  const q = K.ear && !done ? `<button class="say gap2" aria-label="${T('Play again','Послушать ещё раз')}">${I('say')}</button>` : big(w[1].RU) + `<p class="sub">${Object.values(w[1]).slice(1).map(v => `<span dir="auto">${v}</span>`).join('<br>')}</p>`;
  const body = bubble(mood, K.ear ? T('Type what you hear','Введите, что услышали') : T('Type it in Bahasa Indonesia','Введите на Bahasa Indonesia'), q);
  if (!done) return page({bar:bar(K.n, K.m, K.exit), kbd:1,
    body:body + (r === 'syn' ? `<div class="gap" role="status">${note('','ok',T(`<b>${SYN}</b> is also correct, but another word is needed here. Try again.`,`<b>${SYN}</b> — тоже верно, но здесь нужно другое слово. Попробуйте ещё раз.`))}</div>` : '') + `<label class="field"><span>${T('Your answer','Ваш ответ')}</span><input class="w" data-typed value="${esc(typed)}" lang="id" autocapitalize="off" autocorrect="off" autocomplete="off" spellcheck="false" placeholder="${T('Word or phrase','Слово или фраза')}"></label>`,
    foot:`<div class="row2">${B('s',T('I don’t know','Не знаю'),`${key}-idk`)}<button class="btn ${typed ? 'p' : 'off'}" data-check="${key}"${typed ? '' : ' disabled'}>${T('Check','Проверить')}</button></div>`});
  const mine = shown ? `<div class="op typed ${tone}"><span><small>${T('You typed','Вы ввели')}</small><span class="w" dir="auto">${s && s.kind === 'extra' ? hit(shown, s.t, s.gap) : esc(shown)}</span></span></div>` : '';
  return page({bar:bar(K.n, K.m, K.exit), tone, body:body + mine,
    res:panel_(tone, r === 'typo' ? T('Correct, with a typo','Верно, но есть опечатка') : TITLES[r], (s ? `<p>${why(s)}</p>` : r === 'bad' ? `<p>${T('Correct spelling:','Правильно пишется так:')}</p>` : '') + wordLine(w, s && s.kind !== 'extra' ? hit(w[0], s.r, s.gap) : '') + TR(w[1]) + NOTES() + (K.back && (r === 'bad' || r === 'idk') ? `<p class="sub">${K.back}</p>` : ''), r === 'typo'),
    foot:nextB(K.next)});
};
const drop = (s, i) => s.slice(0, i) + s.slice(i + 1);
const typo = { missing:() => drop(W[4][0], W[4][0].length - 3), extra:() => W[4][0].slice(0, -1) + W[4][0].slice(-2), swap:() => { const w = W[4][0]; return w.slice(0, -2) + w.slice(-1) + w.slice(-2, -1); }, wrong:() => W[4][0].slice(0, -3) + 'o' };
const typedScreens = (g, key, name) => {
  add(g, `${key}-q`, `${name}: empty input`, () => typing(key, ''));
  add(g, `${key}-filled`, `${name}: a word typed`, () => typing(key, '', typo.missing()));
  add(g, `${key}-ok`, `${name}: correct`, () => typing(key, 'good', W[4][0]));
  add(g, `${key}-typo`, `${name}: typo, a letter is missing`, () => typing(key, 'typo', typo.missing()));
  if (key === 'type') {
    add(g, 'type-typo-extra', 'Typing: typo, an extra letter', () => typing(key, 'typo', typo.extra()));
    add(g, 'type-typo-swap', 'Typing: typo, two letters swapped', () => typing(key, 'typo', typo.swap()));
    add(g, 'type-typo-space', 'Typing: typo, a missing space in a phrase', withW4(['di dekat pintu', {RU:'возле двери',EN:'by the door'}], () => typing(key, 'typo', 'didekat pintu')));
    add(g, 'type-typo-space-extra', 'Typing: typo, an extra space', withW4(['jendela', {RU:'окно',EN:'window'}], () => typing(key, 'typo', 'jen dela')));
    add(g, 'type-typo-dash-space', 'Typing: typo, a space instead of a hyphen', withW4(['jalan-jalan', {RU:'гулять',EN:'to stroll'}], () => typing(key, 'typo', 'jalan jalan')));
    add(g, 'type-typo-dash', 'Typing: typo, a hyphen instead of a space', withW4(['di mana', {RU:'где',EN:'where'}], () => typing(key, 'typo', 'di-mana')));
    add(g, 'type-typo-hyphen', 'Typing: typo, an extra hyphen', withW4(['berangkat', {RU:'отправляться',EN:'to depart'}], () => typing(key, 'typo', 'ber-angkat')));
  }
  add(g, `${key}-bad`, `${name}: mistake`, () => typing(key, 'bad', typo.wrong()));
  add(g, `${key}-idk`, `${name}: I don’t know`, () => typing(key, 'idk'));
  if (key !== 'dict') add(g, `${key}-synonym`, `${name}: also correct, another word is needed`, () => typing(key, 'syn'));
};
const withW4 = (w, f) => () => { const keep = W; W = [...W]; W[4] = w; try { return f(); } finally { W = keep; } };
typedScreens(RV, 'type', 'Typing');

/* ---------- Exercises ---------- */
const EX='Exercises';
const exOff = (a, b) => `<div class="les off0" aria-disabled="true"><span class="g"><span class="hl">${a}</span><br><span class="sub">${b}</span></span></div>`;
const exlist = (o = {}) => page({left:back(T('Lesson','Параграф'),'lesson'), large:T('Exercises','Упражнения'), body:`<p class="sub" style="margin-bottom:16px">${L3}. ${T('All 17 words in random order. Review dates do not change.','Все 17 слов в случайном порядке. Расписание повторения не меняется.')}</p>${o.noMain?exOff(T('Spelling','Написание'),T('No word here has a Russian translation yet. Add at least one.','Ни у одного слова нет перевода на русский. Добавьте хотя бы один.')):card(two(T('Spelling','Написание'),T('See the translation, type the word','По переводу ввести слово')),{to:'spell-q'})}${o.noVoice?exOff(T('Dictation','Диктант'),T('No voice for Bahasa Indonesia on this iPhone','На iPhone нет голоса для Bahasa Indonesia')):card(two(T('Dictation','Диктант'),T('Listen and type the word','Услышать и ввести слово')),{to:'dict-q'})}${o.noVoice?B('q',T('How to add a voice','Как установить голос'),'no-voice'):''}`});
add(EX,'exercises','Choose an exercise', () => exlist());
add(EX,'exercises-no-voice','Dictation without a voice', () => exlist({noVoice:1}));
add(EX,'exercises-no-main','Spelling without main translations', () => exlist({noMain:1}));
typedScreens(EX, 'spell', 'Spelling');
typedScreens(EX, 'dict', 'Dictation');
const again2 = B('q',T('Start over','Пройти ещё раз'),'spell-q');
add(EX,'ex-result','Result with mistakes', () => page({title:T('Spelling','Написание'), large:T('14 of 17 correct','Верно 14 из 17'), body:`<h2 style="margin-top:0">${T('Mistakes','Ошибки')}</h2>${[4,3,6].map(i=>wcard(W[i])).join('')}`, foot:B('p',T('Finish','Готово'),'lesson')+again2}));
add(EX,'ex-result-all','Result without mistakes', () => page({title:T('Spelling','Написание'), body:`<div class="whole">${empty(T('All 17 words correct','Все 17 слов верно'),T('You are ready for class.','Можно идти на урок.'),`<div class="duo">${blob('blot','good','good')}</div>`)}</div>`, foot:B('p',T('Finish','Готово'),'lesson')+again2}));

/* ---------- Texts ---------- */
const TX='AI texts';
add(TX,'text-new','Length', () => page({work:1, left:cancel('lesson-texts'), title:T('New text','Новый текст'), body:`<p>${T('The AI will write a text using the words from this lesson.','ИИ напишет текст со словами этого параграфа.')}</p><h2>${T('Length','Длина')}</h2><div role="radiogroup"><button class="opt sel" role="radio" aria-checked="true"><span class="g">${two(T('Short','Короткий'),T('About 80 words','Около 80 слов'))}</span>${I('ok','ti')}</button><button class="opt" role="radio" aria-checked="false"><span class="g">${two(T('Medium','Средний'),T('About 200 words','Около 200 слов'))}</span></button></div>`, foot:B('p',T('Next','Дальше'),'text-send')}));
add(TX,'text-send','What will be sent', () => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${T('17 words with translations','17 слов с переводом')}</h2><div class="grp">${W.slice(0,5).map(w=>`<div class="li" style="min-height:44px;padding:8px 0"><span class="g w">${w[0]}</span><span class="v">${w[1].RU}</span></div>`).join('')}</div>${B('q',T('Show all 17','Показать все 17'))}<h2 style="margin-top:8px">${T('Languages and length','Языки и длина')}</h2><p>Bahasa Indonesia → Русский, ${T('short','короткий')}</p>`), foot:sendFoot('text-writing','lesson-texts')}));
add(TX,'text-writing','Writing', () => page({body:empty(T('Writing a text','Пишем текст'),T('This can take a minute.','Это может занять минуту.')).replace(/<\/div>$/, `<div class="bar gap6" role="progressbar" aria-label="${T('Writing a text','Пишем текст')}"><i class="wait"></i></div></div>`), foot:B('q',T('Cancel','Отмена'),'lesson-texts')}));
const m = (w, on) => `<mark class="${on?'on':''}" role="button" tabindex="0"${go('text-word')}>${w}</mark>`;
const story = on => `<p class="read">Pagi ini ${m(W[5][0])} gelap. Rina ${m(W[3][0])} bangun dan lupa membawa ${m(W[0][0],on)}. Ia ${m(W[2][0])} ke pasar dengan sepeda. Di jalan, ${m(W[1][0])} turun dan Rina ${m(W[6][0])}. Seorang nenek membuka ${m(W[4][0])} dan memanggilnya. “Masuk dulu,” kata nenek itu. Mereka minum teh sampai ${m(W[1][0])} berhenti.</p>`;
const text = (o={}) => page({work:1, left:back(T('Texts','Тексты'),'lesson-texts'), right:SAY(T('text','текст')), over:o.over, body:`<h1 class="wl" style="margin-bottom:8px">${TITLE}</h1><p class="sub" style="margin-bottom:16px">${T('12 of 17 words used','Использовано 12 из 17 слов')}</p>${story(o.on)}${o.tr?`<div class="gap6" style="padding-top:16px"><p>Этим утром небо тёмное. Рина проспала и забыла взять зонт. Она отправилась на рынок на велосипеде. По дороге пошёл дождь, и Рина промокла. Бабушка открыла окно и позвала её. «Зайди сначала», — сказала она. Они пили чай, пока дождь не закончился.</p></div>`:''}`,
  foot:o.saved?`<div class="row2">${B('s',o.tr?T('Hide translation','Скрыть перевод'):T('Translation','Перевод'),o.tr?'text':'text-translation')}${B('d',T('Delete','Удалить'),'text-delete')}</div>`:B('p',T('Save to lesson','Сохранить в параграф'),'text')+`<div class="row2">${B('s',T('Translation','Перевод'),'text-translation')}${B('s',T('Rewrite','Заново'),'text-send')}</div>`});
add(TX,'text-draft','New text, not saved', () => text());
add(TX,'text','Saved text', () => text({saved:1}));
add(TX,'text-word','Tap on a word', () => text({saved:1,on:1,over:`<div class="ov" style="background:none"><div class="sheet"><div class="row2" style="align-items:center"><p class="wl" style="flex:1">${W[0][0]}</p>${SAY(W[0][0])}${IB('x',T('Close','Закрыть'),'text')}</div>${TR(W[0][1])}</div></div>`}));
add(TX,'text-delete','Delete a text', () => text({saved:1,over:alert_(T('Delete this text?','Удалить текст?'),T('The words of the lesson will stay.','Слова параграфа останутся.'),B('d',T('Delete','Удалить'),'lesson-texts')+B('q',T('Cancel','Отмена'),'text'))}));
add(TX,'text-translation','Translation', () => text({saved:1,tr:1}));

/* ---------- Settings ---------- */
const ST='Settings';
const settings = over => page({work:1, nav:false, tab:2, over, large:T('Settings','Настройки'), body:`<div class="grp">${li(T('Learning','Изучаемый язык'),{v:'Bahasa Indonesia',to:'locked'})}${li(T('Translations','Языки перевода'),{v:'Русский, English',to:'hints'})}${li(T('App language','Язык приложения'),{v:T('System','Как в системе'),to:'settings'})}</div>
  <h2>${T('Review','Повторение')}</h2><div class="grp">${li(T('New cards per day','Новых карточек в день'),{v:20,to:'settings'})}</div><h2>${T('AI','ИИ')}</h2><div class="grp">${li(T('Provider and key','Провайдер и ключ'),{v:PROV,to:'ai'})}</div>
  <h2>${T('Backup','Резервная копия')}</h2><div class="grp">${li(T('Export to a file','Экспорт в файл'),{ic:'up',to:'settings'})}${li(T('Restore from a file','Восстановить из файла'),{ic:'down',to:'import'})}</div><p class="foot">${T('Last export: December 20. The AI key and photos are not included.','Последний экспорт: 20 декабря. Ключ ИИ и фото в файл не входят.')}</p>`});
add(ST,'settings','Settings', () => settings());
add(ST,'locked','Learning language is locked', () => settings(alert_(T('This language can’t be changed yet','Сейчас этот язык нельзя сменить'),T('You already have lessons in Bahasa Indonesia. The language can only be changed while there are no lessons.','У вас есть параграфы на Bahasa Indonesia. Сменить язык можно, только пока параграфов нет.'),B('q',T('OK','Понятно'),'settings'))));
const hints = over => page({work:1, over, left:back(T('Settings','Настройки'),'settings'), large:T('Translations','Языки перевода'), body:`<div class="grp">${hintRows(true)}</div><p class="foot">${T('The first language is the main one. In a new language, translations start empty and are filled in by hand.','Первый язык — основной. У нового языка переводы пустые, их нужно заполнить вручную.')}</p>${B('q',T('Add a language','Добавить язык'),'hint-add','plus')}`});
add(ST,'hints','Hint languages', () => hints());
add(ST,'hint-add','Add a hint language', () => page({work:1, left:cancel('hints'), title:T('Add a language','Добавить язык'), body:langList()}));
add(ST,'hint-delete','Remove a hint language', () => hints(alert_(T('Remove English?','Удалить английский?'),T('All translations into English will be deleted.','Все переводы на английский удалятся.'),B('d',T('Remove','Удалить'),'hints')+B('q',T('Cancel','Отмена'),'hints'))));
const ai = (o) => page({work:1, left:back(T('Settings','Настройки'),'settings'), large:T('AI','ИИ'), body:keyForm(o.v,o.err)+(o.ok?`<div class="gap">${note('g0','ok',T('The key works','Ключ работает'))}</div>`:'')+`<div class="gap">${B('s',T('Check key','Проверить ключ'))}${B('d',T('Delete key','Удалить ключ'))}</div><p class="foot gap2">${T('The key stays in the Keychain and is sent only to the chosen provider.','Ключ хранится в Связке ключей и уходит только выбранному провайдеру.')}</p>`});
add(ST,'ai','AI key saved and checked', () => ai({v:'•••• 4f7Q',ok:1}));
add(ST,'ai-bad','AI key rejected', () => ai({v:'•••• 4f7Q',err:T('The provider rejected this key. Paste it again.','Провайдер не принял ключ. Вставьте его ещё раз.')}));
add(ST,'import','Restore confirmation', () => settings(sheet(`<p class="t">${T('Replace everything with this copy?','Заменить всё этой копией?')}</p><div class="gap2">${li(T('Copy made','Копия от'),{v:T('December 20, 2026','20 декабря 2026')})}${li(T('Lessons','Параграфы'),{v:3})}${li(T('Words','Слова'),{v:55})}</div><p class="gap">${T('Everything now in the app will be deleted. You can’t undo this.','Всё, что сейчас есть в приложении, удалится. Отменить это нельзя.')}</p><div class="gap">${B('s',T('Save a copy first','Сначала сохранить копию'),'settings','up')}${B('d',T('Replace','Заменить'),'settings')}${B('q',T('Cancel','Отмена'),'settings')}</div>`)));
add(ST,'import-error','Restore failed', () => settings(alert_(T('Can’t open this file','Не получилось открыть файл'),T('It is damaged or is not an OpenPagelex copy. Your data has not changed.','Он повреждён или это не копия OpenPagelex. Ваши данные не изменились.'),B('q',T('Choose another file','Выбрать другой файл'),'import')+B('q',T('Close','Закрыть'),'settings'))));
add(ST,'import-newer','Copy from a newer version', () => settings(alert_(T('This copy needs a newer app','Нужна новая версия приложения'),T('The copy was made in a newer version of OpenPagelex. Update the app and try again. Your data has not changed.','Копия сделана в более новой версии OpenPagelex. Обновите приложение и повторите. Ваши данные не изменились.'),B('q',T('OK','Понятно'),'settings'))));
add(ST,'no-voice','No system voice', () => page({work:1, left:back(T('Back','Назад'),'exercises-no-voice'), large:T('Add a voice','Как установить голос'), body:`<p>${T('This iPhone has no Bahasa Indonesia voice, so Listen cards and Dictation are off.','На iPhone нет голоса для Bahasa Indonesia, поэтому карточки «На слух» и «Диктант» выключены.')}</p><ol class="gap">${[T('Open iPhone Settings.','Откройте Настройки iPhone.'),T('Go to Accessibility and find the spoken content section.','Зайдите в «Универсальный доступ» и найдите раздел озвучивания текста.'),T('Open Voices, choose Bahasa Indonesia and download a voice.','Откройте «Голоса», выберите Bahasa Indonesia и загрузите голос.'),T('Come back here. Audio will turn on by itself.','Вернитесь сюда. Озвучка включится сама.')].map(s=>`<li>${s}</li>`).join('')}</ol>`}));

/* ---------- Edge data: the same screens with the longest texts ---------- */
const word40 = 'mempertanggungjawabkankeberlangsungannya', wordRu40 = 'водогрязеторфопарафинолечебницастроитель', word40En = 'counterinterdisciplinaryrepresentational';
const phrase80 = 'payung besar yang selalu berdiri di dekat pintu agar tidak lupa saat hujan turun', phraseRu80 = 'огромный зонт, который всегда стоит у двери, чтобы не забыть перед летним ливнем', phrase80En = 'a big umbrella that always stands by the door so nobody forgets it when it rains';
const fill = (w, tr) => ({W:W.map((x, i) => i % 4 && i < 4 ? x : [w, tr]), L3:w, TITLE:w, NOTE:tr.RU});
const withData = (d, f) => () => { const keep = [W,L3,TITLE,NOTE]; ({W,L3,TITLE,NOTE} = {W,L3,TITLE,NOTE,...d}); try { return f(); } finally { [W,L3,TITLE,NOTE] = keep; } };
const EDGE = ['today','lessons','lesson','lesson-texts','lesson-menu','word-edit','word-delete','check','review-q','review-ok','review-bad','recall-q','recall-ok','listen-ok','type-filled','type-ok','type-typo','type-typo-extra','type-bad','exercises','ex-result','text-send','text','text-word'].map(id => S.find(s => s.id === id));
for (const [g, id, d] of [['Edge data: 40-letter word','word40',fill(word40,{RU:wordRu40,EN:word40En})],['Edge data: 80-character phrase, 4 hint languages','phrase80',fill(phrase80,{RU:phraseRu80,EN:phrase80En,AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر',JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'})]])
  EDGE.forEach(s => add(g, `${id}-${s.id}`, s.name, withData(d, s.f)));
const W52 = Array.from({length:52}, (_, i) => W[i % W.length]);
for (const id of ['lesson','check']) add('Edge data: 52 words', `long-${id}`, S.find(s => s.id === id).name, withData({W:W52}, S.find(s => s.id === id).f));
[word40,wordRu40,word40En].forEach(w => console.assert(w.length === 40, 'not 40', w.length, w));
[phrase80,phraseRu80,phrase80En].forEach(w => console.assert(w.length === 80, 'not 80', w.length, w));

/* ---------- runtime ---------- */
const root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
const paint = () => root.dataset.theme = q.get('theme') || (dark.matches ? 'dark' : 'light');
paint(); dark.onchange = () => { paint(); Ink.recolor(); };
root.lang = ru ? 'ru' : 'en';
root.style.fontSize = 17 * (+q.get('scale') || 1) + 'px';
const all = q.get('view') === 'all', lab = q.get('view') === 'motion';
const find = () => S.find(s => s.id === q.get('screen')) || S.find(s => s.id === 'today');
let one = find();
const url = o => { const n = new URLSearchParams(q); n.delete('typed'); for (const k in o) o[k] ? n.set(k, o[k]) : n.delete(k); return '?' + n; };
const pick = (label, key, opts) => `<div role="group" aria-label="${label}">${opts.map(([v, t]) => `<a href="${url({[key]:v})}" data-key="${key}" data-v="${v}"${(q.get(key) || '') === v ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const steps = [['today',T('All ahead','Всё впереди')],['today-half',T('Half','Половина')],['today-few',T('Almost done','Почти всё')],['today-done',T('Done','Готово')]];
const viewer = () => `${pick(T('Screens','Экраны'),'view',[['',T('One screen','Один экран')],['all',T('All screens','Все экраны')],['motion',T('Motion','Анимации')]])}${pick(T('Theme','Тема'),'theme',[['','System'],['light','Light'],['dark','Dark']])}${pick(T('Language','Язык'),'lang',[['','RU'],['en','EN']])}${all ? '' : `<div><button data-tilt></button></div>`}${pick(T('Text size','Размер шрифта'),'scale',[['',T('Regular text','Обычный шрифт')],['1.5',T('Large text','Крупный шрифт')]])}<div role="group" aria-label="${T('Blot on Today','Клякса на «Сегодня»')}">${steps.map(([id, t]) => `<a href="${url({view:lab ? 'motion' : '', screen:id})}" data-step="${id}"${!all && one.id === id ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const render = () => { const typed = q.get('typed'), key = one.id.split('-')[0]; if (!typed || !TY[key]) return one.f(); const v = judge(W[4][0], typed); return typing(key, {ok:'good', synonym:'syn'}[v] || v, v === 'synonym' ? '' : typed); };
// bars get their material once something scrolls under them; a long answer opens with the panel in view
const bars = root => root.querySelectorAll('.scroll').forEach(c => {
  c.onscroll = () => { c.classList.toggle('scrolled', c.scrollTop > 4); c.classList.toggle('more', c.scrollTop + c.clientHeight < c.scrollHeight - 4); }; c.onscroll();
  const res = c.querySelector('.res'); if (!res || c.scrollHeight <= c.clientHeight) return; // fits
  c.scrollTop = Math.min(res.offsetTop - c.clientHeight * .3, c.scrollHeight);
});

/* ---------- motion: what happens when a screen opens. Numbers are described in the design page, section "Motion" ---------- */
const EASE = 'cubic-bezier(.16,1,.3,1)', anims = new Set();
const move = (el, frames, duration, o = {}) => { if (!el || Ink.still && !o.soft) return; const a = el.animate(frames, {duration, easing:EASE, fill:'backwards', ...o}); a.playbackRate = Ink.rate; anims.add(a); a.finished.then(() => anims.delete(a), () => anims.delete(a)); return a; };
let shown = 1; // the share the Today blot was last drawn with
const cues = {
  good:c => { c.blot.at(.02, () => { c.blot.hop(330); c.blot.burst(4, 460, -1.2, 1.2, 6); }); if (c.pink) c.pink.at(.08, () => { c.pink.hop(210); c.pink.burst(2, 330, -.8, .8, 6); }); },
  bad:c => { c.blot.set(Ink.POSE.flat); c.blot.at(.42, () => { c.blot.set(Ink.POSE.bad); c.blot.kick(0, 160); }); },
  typo:c => { c.blot.at(.28, () => { c.blot.burst(1, 640, .6, .6, 9); }); }, // one drop is out of place and comes back
  idk:c => c.blot.hop(110)
};
const open_ = (phone, launch) => {
  const pool = phone.querySelector('.pool'), main = pool && pool.querySelector('.main .char'), to = main && +main.dataset.left, num = pool && pool.querySelectorAll('.num,.late1');
  const from = main && shown > to ? blotScale(shown) / blotScale(to) : 1, was = shown;
  if (main) { shown = to; if (from > 1) main.dataset.from = from; if (launch) main.dataset.side = 720; }
  Ink.enter(phone, c => {
    if (main) {
      const b = c.blot; b.settle();
      if (launch) {
        num.forEach(n => n.style.opacity = 0);
        b.at(1.8, () => { b.mount(b.slot); b.hot = 1; }); // the start needs a canvas as large as the screen, the rest does not
        const u = 120 / b.px; b.gather(235 * u, 330 * u, b.pose, () => num.forEach(n => { n.style.opacity = ''; move(n, [{opacity:0, transform:'scale(.8)'}, {opacity:1, transform:'none'}], 260); }));
        [c.pink, c.amber].forEach((x, i) => { x.s = x.size = 0; x.at(.5 + i * .1, () => { x.size = 1; x.sv = 3; x.hot = 1; }); });
        if (!to) { b.drops = b.drops.filter(d => !d.home); b.at(.95, () => b.satellites(true)); }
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
  const old = document.querySelector('body .phone'), was = one, leftBy = old && old.isConnected ? Ink.leave(old) : null, res = old && old.querySelector('.res'), box = old && old.getBoundingClientRect(), tone = res && {top:res.getBoundingClientRect().top - box.top, css:getComputedStyle(res).backgroundColor, wave:WAVE};
  one = find(); document.querySelector('.viewer').innerHTML = viewer(); tiltButton();
  const t = document.createElement('template'); t.innerHTML = render(); const phone = t.content.firstElementChild; old.replaceWith(phone); bars(phone);
  const play = !phone.matches('.work'), same = was.id.split('-')[0] === one.id.split('-')[0];
  open_(phone, o.launch);
  // focus: the result, or the start of the new screen; the viewer keeps its own button
  const spot = o.step ? document.querySelector(`[data-step="${o.step}"]`) : phone.querySelector('.res h2, [data-typed]') || phone.querySelector('h1, .wx, .bub p'); if (spot && !o.script) { if (!spot.matches('a,input')) spot.tabIndex = -1; spot.focus({preventScroll:true}); }
  if (o.launch || o.cut || Ink.still) return;
  // the old answer panel runs down behind the new question; the pressed button sinks after it. Nothing here takes touches
  if (tone && !phone.querySelector('.res')) { const g = document.createElement('div'); g.className = 'ghost'; g.setAttribute('aria-hidden', 'true'); g.style.cssText = `top:${tone.top}px;--rb:${tone.css}`; g.innerHTML = tone.wave; phone.prepend(g); const a = move(g, [{transform:'none'}, {transform:'translateY(100%)'}], 320, {easing:'cubic-bezier(.5,0,.8,.5)', fill:'forwards'}); a.finished.then(() => g.remove(), () => {}); }
  if (leftBy) { const {c, x, y} = leftBy; c.style.left = x + 'px'; c.style.top = y + 'px'; c.className = 'skin gone'; phone.prepend(c); const a = move(c, [{transform:'none', opacity:1}, {transform:'translateY(26px) scale(.72,.5)', opacity:0}], 260, {easing:'ease-in', fill:'forwards'}); a.finished.then(() => c.remove(), () => {}); }
  const panel = phone.querySelector('.res');
  if (panel) { move(panel, [{transform:'translateY(56px)'}, {transform:'none'}], 420); move(panel.querySelector('.wave'), [{transform:'translateX(-50%)'}, {transform:'none'}], 1100); }
  else if (play && !same) phone.querySelectorAll('.bub,.opts,.field').forEach((n, i) => move(n, [{transform:`translate(${i ? 0 : 18}px,${i ? 22 : 0}px)`, opacity:.2}, {transform:'none', opacity:1}], 300 + i * 60));
};
const nav = (o, how = {}) => { history[how.script ? 'replaceState' : 'pushState'](null, '', url({view:lab ? 'motion' : '', ...o})); q = new URLSearchParams(location.search); show(how); };

/* ---------- motion lab ---------- */
let run = 0; // a new button cancels the script of the previous one
const wait = ms => new Promise(r => setTimeout(r, ms / Ink.rate));
const script = async list => { const me = demo = ++run; for (const x of list) { if (me !== run) return; if (typeof x === 'number') await wait(x); else x(); } if (me === run) { demo = -1; Ink.letGo(); } };
const cut = (screen, before = 1) => () => { shown = before; nav({screen}, {cut:1, script:1}); }, to = screen => () => nav({screen}, {script:1});
const pressIt = sel => () => { const b = document.querySelector('.phone ' + sel), r = b.getBoundingClientRect(); Ink.press(b, r.left + r.width * .35, r.top + r.height * .5); };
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

const less = matchMedia('(prefers-reduced-motion:reduce)'); Ink.still = less.matches; less.onchange = () => calm(less.matches);
// switching in the middle of a movement: everything goes to its final state at once
function calm(on) { anims.forEach(a => a.finish()); document.querySelectorAll('.num,.late1').forEach(n => n.style.opacity = ''); Ink.still = on; root.toggleAttribute('data-still', on); const b = document.querySelector('button[data-still]'); if (b) b.setAttribute('aria-pressed', on); tiltButton(); }
root.toggleAttribute('data-still', less.matches);
document.body.innerHTML = `<nav class="viewer" aria-label="${T('Prototype viewer','Просмотр прототипа')}">${viewer()}</nav>` + (all ? `<div class="gal">${S.map((s,i)=>`${i&&S[i-1].g===s.g?'':`<h2>${s.g}</h2>`}<figure id="${s.id}"><figcaption><a href="${url({view:'',screen:s.id})}">${s.name}</a> <span>${s.id}</span></figcaption>${s.f()}</figure>`).join('')}</div>` : lab ? `<div class="bench">${render()}${labPanel()}</div>` : render());
bars(document);
if (all) { Ink.gallery(document); if (q.get('screen')) document.getElementById(one.id).scrollIntoView(); }
else { // drops flow together when the app starts, not when the viewer panel reloads the page
  const quiet = sessionStorage.getItem('quiet'); sessionStorage.removeItem('quiet'); if (DAY[one.id]) shown = share(one.id);
  open_(document.querySelector('.phone'), DAY[one.id] && !quiet && !Ink.still);
  onpopstate = () => { ++run; q = new URLSearchParams(location.search); show({cut:1}); };
}
tiltButton(); if (!all) { addEventListener('pointermove', overMouse); document.documentElement.addEventListener('pointerleave', () => { if (mouse && tilt === 'on' && demo !== run) Ink.hold(HOLD, 0); }); if (tilt && !mouse) tiltOn(); }
if (lab) setInterval(meter, 1000);

document.addEventListener('input', e => { if (!e.target.matches('[data-typed]')) return; const b = e.target.closest('.phone').querySelector('[data-check]'), on = !!e.target.value.trim(); b.disabled = !on; b.classList.toggle('p', on); b.classList.toggle('off', !on); });
document.addEventListener('keydown', e => { if ((e.key === 'Enter' || e.key === ' ') && e.target.matches('mark[data-go]')) { e.preventDefault(); return e.target.click(); } if (e.key === 'Enter' && e.target.matches('[data-typed]')) e.target.closest('.phone').querySelector('[data-check]').click(); });
document.addEventListener('pointerdown', e => {
  if (all) return; const b = e.target.closest('.phone:not(.work) .btn.p'), c = e.target.closest('.main,.char');
  if (b) Ink.press(b, e.clientX, e.clientY); else if (c) Ink.poke(c.matches('.char') ? c : c.querySelector('.char'), e.clientX, e.clientY);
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
  if (e.target.closest('[data-tilt]')) return void (tilt === 'on' ? tiltOff() : tiltOn());
  const l = e.target.closest('.lab button');
  if (l) {
    if (l.dataset.lab) { Ink.reset(); if (innerWidth <= 860) document.querySelector('.bench').scrollIntoView(); return void script(LAB[l.dataset.lab][1]); }
    if (l.dataset.rate) { Ink.rate = +l.dataset.rate; anims.forEach(a => a.playbackRate = Ink.rate); document.querySelectorAll('[data-rate]').forEach(b => b.setAttribute('aria-pressed', b === l)); return; }
    ++run; return calm(!Ink.still);
  }
  const c = e.target.closest('[data-check]');
  if (c) return all ? document.getElementById(c.dataset.check + '-typo').scrollIntoView({behavior:'smooth'}) : (++run, nav({screen:c.dataset.check + '-q', typed:c.closest('.phone').querySelector('[data-typed]').value}));
  const b = e.target.closest('[data-go]'); if (!b) return;
  if (all) return document.getElementById(b.dataset.go).scrollIntoView({behavior:'smooth',inline:'center'});
  ++run; nav({screen:b.dataset.go});
});
// self-check: every link leads to a real screen, ids are unique, the blot only gets smaller
document.querySelectorAll('[data-go]').forEach(b => console.assert(S.some(s => s.id === b.dataset.go), 'dead link', b.dataset.go));
console.assert(new Set(S.map(s => s.id)).size === S.length, 'duplicate screen id');
console.assert(blotScale(share('today')) === blotScale(share('today-200')) && blotScale(.5) > blotScale(.125) && blotScale(.125) > blotScale(0) && share('today-added') === share('today-half'), 'blot scale');
