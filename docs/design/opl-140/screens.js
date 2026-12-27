// The viewer panel writes these: ?screen=<id> &view=all (gallery) | new (gallery of OPL-95) | table (what flows and what does not) | motion (motion lab) &os=android|android3 (three buttons) &theme=light|dark &lang=en &scale=1.5|3.1 (Dynamic Type) &w=320 (narrow phone)
// on a real phone the browser bars take a part of the height: the page gets wider until all 852 points of the drawn phone fit, otherwise the screen would show another layout
if (innerWidth <= 440) document.querySelector('meta[name=viewport]').content = `width=${Math.max(innerWidth, Math.round(innerWidth * 868 / innerHeight))}`;
let q = new URLSearchParams(location.search); const ru = q.get('lang') !== 'en';
const T = (en, r) => ru ? r : en;
const OS = q.get('os') || '', DEV = (ios, android) => OS ? android : ios; // one design, only system words and system bars differ
const P = {
  sun:'<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4"/>',
  book:'<path d="M12 6c-2-1.5-5-2-8-2v14c3 0 6 .5 8 2 2-1.5 5-2 8-2V4c-3 0-6 .5-8 2zM12 6v14"/>',
  gear:'<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
  cam:'<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
  pic:'<path d="M4 5h16v14H4zM4 16l5-5 4 4 2-2 5 5"/><circle cx="15.5" cy="9" r="1"/>',
  pen:'<path d="m4 20 1-4L16 5l3 3L8 19zM14 7l3 3"/>', say:'<path d="M4 10v4h3l5 4V6l-5 4zM15.5 9a4 4 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"/>',
  ok:'<path d="m5 12.5 4.5 4.5L19 7.5"/>', x:'<path d="M6 6l12 12M18 6 6 18"/>', d:'<path d="m5 9 7 7 7-7"/>', r:'<path d="m9 5 7 7-7 7"/>', l:'<path d="m15 5-7 7 7 7"/>',
  plus:'<path d="M12 5v14M5 12h14"/>', bin:'<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5"/>', crop:'<path d="M7 2v15h15M2 7h15v15"/>',
  drag:'<path d="M5 9h14M5 15h14"/>', find:'<circle cx="11" cy="11" r="6"/><path d="m16 16 4 4"/>', warn:'<path d="M12 4 2.5 20h19zM12 10v4M12 17v.01"/>',
  more:'<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>',
  mute:'<path d="M4 10v4h3l5 4V6l-5 4zM16 10l5 5M21 10l-5 5"/>', calm:'<path d="M3 9c3-3 6 3 9 0s6 3 9 0M3 15c3-3 6 3 9 0s6 3 9 0"/>', out:'<path d="M10 5H5v14h14v-5M14 5h5v5M19 5l-9 9"/>',
  lock:'<path d="M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3"/>', text:'<path d="M5 6h14M5 10h14M5 14h14M5 18h8"/>', up:'<path d="M12 15V4M8 8l4-4 4 4M5 13v7h14v-7"/>', redo:'<path d="M19 12a7 7 0 1 1-2.2-5.1M19 4v4.5h-4.5"/>', down:'<path d="M12 4v11M8 11l4 4 4-4M5 16v4h14v-4"/>'
};
const I = (n, c='') => `<svg class="i ${c}" viewBox="0 0 24 24" aria-hidden="true">${P[n]}</svg>`;
const go = id => id ? ` data-go="${id}"` : '';
const B = (k, label, to, ic) => `<button class="btn ${k}"${go(to)}>${ic ? I(ic) : ''}${label}</button>`;
const IB = (ic, label, to) => `<button class="ib" aria-label="${label}"${go(to)}>${I(ic)}</button>`;
// VO: what the voice is doing on this screen. {w: the word, st: 'wait' or the reason of a failure}; null = the voice just works
let VO = null; const withVO = (v, f) => () => { VO = v; try { return f(); } finally { VO = null; } };
const WHY = {net:T('No internet','Нет сети'), limit:T('Gemini limit reached','Лимит Gemini исчерпан'), key:T('Voice key rejected','Неверный ключ голоса'), none:T('Gemini did not answer','Gemini не ответил'), model:T('This voice model doesn’t work','Модель голоса не подходит')};
const SAY = w => { const st = VO && VO.w() === w && VO.st;
  return st === 'wait' ? `<button class="ib busy" aria-busy="true" aria-label="${T('Loading the voice: ','Голос загружается: ')}${w}">${I('say')}</button>`
    : st ? `<span class="sayw">${IB('say', T('Play: ','Озвучить: ') + w)}<span class="pop" role="status">${WHY[st]}</span></span>` : IB('say', T('Play: ','Озвучить: ') + w).replace('<button', `<button data-say="${w}"`); };
const playBtn = w => VO && VO.st === 'wait' ? `<button class="say gap2" aria-busy="true"><span class="busy">${I('say')}</span><span class="hl">${T('Loading the voice','Загружаем голос')}</span></button>` : `<button data-say="${w}" class="say gap2" aria-label="${T('Play again','Послушать ещё раз')}">${I('say')}</button>`;
const nb = (label, to, b) => `<button class="nb ${b?'b':''}"${go(to)}>${label}</button>`;
const back = (label, to) => nb(I('l') + label, to);
const li = (main, o={}) => `<button class="li ${o.c||''} ${o.v!=null?'kv':''}"${go(o.to)}${o.via?` data-via="${o.via}"`:''}>${o.ic?I(o.ic,'ti'):''}<span class="g">${main}</span>${o.v!=null?`<span class="v">${o.v}</span>`:''}${o.end||(o.to?I('r'):'')}</button>`;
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
const NAV3 = OS === 'android3' ? `<div class="nav3"><button data-sysback aria-label="${T('Android Back button','Кнопка «Назад» Android')}"><svg viewBox="0 0 24 24"><path d="M17 5v14L6 12z"/></svg></button><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="6.5"/></svg><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6h12v12H6z"/></svg></div>` : '';
// o.work: a working screen, calm and without characters. o.res: answer panel. o.tone: colours the bottom bar like the panel
const page = o => `<div class="phone ${o.work?'work':''} ${OS?'and':''} ${OS==='android3'?'and3':''}"><div class="scroll"><header class="top">${STATUS}${o.bar||(o.nav===false?'':`<div class="nav"><span>${o.left||''}</span>${o.title?`<h1>${o.title}</h1>`:`<span class="late" aria-hidden="true" dir="auto">${o.large||''}</span>`}<span>${o.right||''}</span></div>`)}</header>
<main>${o.large?`<h1 class="lt" dir="auto">${o.large}</h1>`:''}${o.body}${o.tab!=null&&o.foot?`<div class="gap">${o.foot}</div>`:''}</main>${o.res||''}<div class="dock ${o.tab!=null?'tabbed':''} ${o.tone||''}">${o.tab!=null?tabs(o.tab):o.foot?`<footer>${o.foot}</footer>`:''}${o.more||''}${o.kbd?KBD:''}${HOME}</div></div>${o.over||''}${NAV3}</div>`;
const sheet = s => `<div class="ov"><div class="sheet" role="dialog" aria-modal="true" aria-label="${(s.match(/<(?:p class="t"|h1)>([^<]+)/) || [])[1] || ''}">${s}</div></div>`;
const alert_ = (t, s, b) => `<div class="ov mid"><div class="alert" role="alertdialog" aria-modal="true" aria-label="${t}"><p class="hl">${t}</p><p class="sub gap2">${s}</p><div class="gap2">${b}</div></div></div>`;
const empty = (t, s, art = duo()) => `<div class="mid0">${art}<p class="t">${t}</p><p class="sub">${s}</p></div>`;
const paper = n => `<div class="paper"><b>${['Hujan di pasar','Kosakata','Latihan','Percakapan'][n]}</b><hr><hr><hr>payung — umbrella<br>jendela — window<br>terlambat — late<hr><hr><hr><hr>berangkat — to leave<br>langit — sky<hr><hr><hr></div>`;
let L3 = T('Lesson 3. Weather','Урок 3. Погода'), TITLE = 'Payung di dekat jendela', NOTE0 = T('only about people','только о людях'), NOTE = NOTE0;
const L30 = L3, L4 = T('Lesson 4. On the road','Урок 4. В дороге');
const L2 = T('Lesson 2. At the market','Урок 2. На рынке'), L1 = T('Lesson 1. My home','Урок 1. Мой дом');
let W = [['payung',{RU:'зонт',EN:'umbrella'}],['hujan',{RU:'дождь',EN:'rain'}],['berangkat',{RU:'отправляться',EN:'to depart'}],['terlambat',{RU:'опаздывать',EN:'late'}],['jendela',{RU:'окно',EN:'window'}],['langit',{RU:'небо',EN:'sky'}],['kehujanan',{RU:'попасть под дождь',EN:'to get caught in the rain'}]];
const wrow = (w, o={}) => `<div class="li ${o.c||''}"><button class="g"${go(o.to||'word-edit')}><span class="w" dir="auto">${w[0]}</span>${TR(w[1])}${o.tag||''}</button>${o.end||SAY(w[0])}</div>`;
const card = (main, o={}) => `<button class="les"${go(o.to)}><span class="g">${main}</span>${I('r')}</button>`;
const wcard = (w, o={}) => `<div class="les"><span class="g"><button${go(o.to||'word-edit')}><span class="w" dir="auto">${w[0]}</span>${TR(w[1])}</button></span>${SAY(w[0])}</div>`;
const PROV = 'Google Gemini', REC = ['gemini-helium','gemini-3.8-flash'], VREC = ['gemini-3.8-flash-tts'];
// a model picked in the prototype stays picked while the tab is open; galleries always show the defaults
const picked = (k, d) => !q.get('view') && sessionStorage.getItem(k) || d;
let MODEL = picked('m', REC[0]), VMODEL = picked('vm', VREC[0]);
// the waiting tube. old: the bar the app has today, for "Before"
const waitBar = (label, c = '') => `<div class="bar ${c}" role="progressbar" aria-label="${label}"${Flow.on ? ' data-wait' : ' data-old'}><i class="wait"></i></div>`;
const cancel = to => nb(T('Cancel','Отмена'), to);
const less = matchMedia('(prefers-reduced-motion:reduce)');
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
// Design document, section 5, word for word. Shown next to the key whenever the provider is Google
const FREE = T('On the free plan, Google may use the photos and words you send for its own products.','На бесплатном тарифе Google может использовать отправленные фото и слова для своих продуктов.');
const freeKey = li(T('Where to get a free key','Где взять бесплатный ключ'),{ic:'find',to:'free-key'});
const keyForm = (o = {}) => `<div class="grp">${li(T('Provider','Провайдер'),{v:o.prov||PROV,to:'ai-provider'})}${li(T('Model','Модель'),{v:o.model||MODEL,to:o.mto||(o.v?'model':'model-nokey'),via:o.v&&!o.mto?'model-load':''})}</div>${field(o.prov?T('API key','Ключ API'):T('Google API key','Ключ API Google'),o.v||'',{ph:T('Paste the key','Вставьте ключ'),err:o.err})}${o.ok?`<div class="gap2">${note('g0','ok',T('The key works','Ключ работает'))}</div>`:''}${o.prov?'':`<div class="gap2">${note('w0','warn',FREE)}</div><div class="grp gap2">${freeKey}</div>`}`;
const KEEP = DEV(T('The key stays in this iPhone’s Keychain and is sent only to its provider.','Ключ хранится в Связке ключей этого iPhone и уходит только своему провайдеру.'),T('The key stays in this phone’s secure storage and is sent only to its provider.','Ключ хранится в защищённом хранилище телефона и уходит только своему провайдеру.'));
add(FR,'start-key','AI key, optional', () => page({work:1, left:back(T('Back','Назад'),'start-hints'), large:T('Your AI key','Ваш ключ ИИ'),
  body:`<p>${T('AI reads words from textbook photos and writes short texts. It needs your own key, and a free one is enough.','ИИ находит слова на фото учебника и пишет короткие тексты. Для этого нужен свой ключ, хватит бесплатного.')}</p><div class="gap">${keyForm()}</div><p class="foot gap2">${KEEP} ${T('You can add words by hand without it.','Вводить слова вручную можно и без него.')}</p>`,
  foot:B('p',T('Check and save','Проверить и сохранить'),'today-empty')+B('q',T('Skip for now','Пока пропустить'),'today-empty')}));

/* ---------- Today ---------- */
const TD='Today';
const plural = (n, one, few, many) => n % 10 === 1 && n % 100 !== 11 ? one : n % 10 > 1 && n % 10 < 5 && (n % 100 < 12 || n % 100 > 14) ? few : many;
const cards = n => T(n === 1 ? 'card' : 'cards', plural(n, 'карточка', 'карточки', 'карточек'));
// The steps of a day: cards left / cards the day started with. The viewer panel switches them
const DAY = {today:[24,24], 'today-half':[12,24], 'today-few':[3,24], 'today-done':[0,24], 'today-200':[200,200], 'today-added':[29,41,.5], 'today-deferred':[5,24]};
// the third number is the lowest share already reached today: the blot never grows back
const share = id => Math.min(DAY[id][0] / DAY[id][1], DAY[id][2] ?? 1);
const BIG = +q.get('scale') > 1.2; // large system text: the number never fits inside
const pool = (left, n) => {
  const inside = left >= .75 && n < 1000 && !BIG, num = n ? `<p class="num ${inside?'in':'out'}">${n}<small>${cards(n)}</small></p>` : '', m = left ? '' : 'good';
  return `<div class="pool" style="--kin:${lerp(.68,1,left)}"><div class="p1"${left?'':' style="bottom:auto;top:120px"'}>${blob('pink', m)}</div><div class="p2">${blob('amber', m)}</div><div class="main" style="--k:${blotScale(left)}">${dayBlot(left, !inside)}${inside?num:''}</div>${inside?'':num}${n?'':`<p class="t late1" style="margin-top:20px">${T('All done for today','На сегодня всё')}</p><p class="sub late1 gap2">${T('24 cards reviewed. Tomorrow: 17.','Повторили 24 карточки. Завтра — 17.')}</p>`}</div>`;
};
const H1 = `<h1 class="lt ctr">${T('Today','Сегодня')}</h1>`;
const today = (id, lessons, fresh, extra = '') => page({nav:false, tab:0, body:`${H1}${pool(share(id), DAY[id][0])}${DAY[id][0] ? B('p',T('Review','Повторять'),'review-q')+(fresh?`<p class="sub ctr gap2">${T(`${fresh} of them are new`,`Из них новых: ${fresh}`)}</p>`:'') + extra : ''}
  <h2>${DAY[id][0] ? T('Review one lesson','Повторить один параграф') : T('Practice before class','Потренироваться перед уроком')}</h2>${[L3,L2,L1].slice(0, lessons).map(l => card(`<span class="hl" dir="auto">${l}</span>`, {to:DAY[id][0] ? 'review-q' : 'exercises'})).join('')}`});
add(TD,'today','Start of the day: everything ahead', () => today('today',3,8));
add(TD,'today-half','Half done', () => today('today-half',3,4));
add(TD,'today-few','Almost done', () => today('today-few',1));
add(TD,'today-done','All done', () => today('today-done',3));
add(TD,'today-added','A lesson was added at midday: more cards, the blot does not grow', () => today('today-added',3,20));
add(TD,'today-200','Start of the day after a break: 200 cards, the same blot', () => today('today-200',3,20));
add(TD,'today-deferred','Only postponed Listen cards are left', () => today('today-deferred',2,0,`<p class="sub ctr gap2">${T('Only Listen cards are left: there was no internet last time.','Остались карточки «На слух»: в прошлый раз не было сети.')}</p>`));
add(TD,'today-empty','No lessons yet', () => page({nav:false, tab:0, body:H1+empty(T('Start with a page from your textbook','Начните со страницы учебника'),T('Take a photo of a lesson. Its words will be ready to review in a couple of minutes.','Сфотографируйте параграф, и через пару минут его слова можно будет повторять.')), foot:B('p',T('Take a photo','Сфотографировать'),'photos','cam')+B('q',T('Enter words by hand','Ввести слова вручную'),'manual')}));
add(TD,'today-one-word','Too few words to review', () => page({nav:false, tab:0, body:H1+empty(T('Add at least one more word','Добавьте ещё хотя бы одно слово'),T('Answer options need at least two words with different translations.','Чтобы получились варианты ответа, нужны хотя бы два слова с разным переводом.')), foot:B('p',T('Add a word','Добавить слово'),'word-edit','plus')}));

/* ---------- Lessons ---------- */
const LS='Lessons', plusB = IB('plus',T('New lesson','Новый параграф'),'new');
const lessons = over => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), over,
  body:`<div class="grp" style="margin-bottom:12px">${li(two(T('Draft','Черновик'),T('3 photos, not sent yet','3 фото, ещё не отправлены')),{ic:'pic',to:'photos'})}</div>${card(two(L4,T('120 words','120 слов')),{to:'dl'})}${card(two(L3,T('17 words, 2 texts','17 слов, 2 текста')),{to:'lesson'})}${card(two(L2,T('23 words','23 слова')),{to:'lesson'})}${card(two(L1,T('15 words, 1 text','15 слов, 1 текст')),{to:'lesson'})}`});
add(LS,'lessons','Lesson list with a draft', () => lessons());
add(LS,'lessons-empty','Empty list', () => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body:empty(T('No lessons yet','Пока нет параграфов'),T('A lesson holds the words from one part of your textbook.','Параграф хранит слова из одного урока учебника.')), foot:B('p',T('New lesson','Новый параграф'),'new')}));
add(LS,'new','New lesson: source', () => lessons(sheet(`<p class="t">${T('New lesson','Новый параграф')}</p><div class="gap2">${li(T('Take a photo','Сделать фото'),{ic:'cam',to:'photos'})}${li(T('Choose from library','Выбрать из галереи'),{ic:'pic',to:'photos'})}${li(T('Enter words by hand','Ввести слова вручную'),{ic:'pen',to:'manual'})}</div>`)));
const seg = (n, all) => `<div class="seg gap" role="tablist"><button role="tab" aria-selected="${!n}" class="${n?'':'on'}"${go('lesson')}>${T('Words','Слова')} · ${all || (W.length > 40 ? W.length : 17)}</button><button role="tab" aria-selected="${!!n}" class="${n?'on':''}"${go('lesson-texts')}>${T('Texts','Тексты')} · 2</button></div>`;
const lesson = (over) => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), over, large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(0)}<div class="gap2">${W.map(w=>wcard(w)).join('')}</div>`});
add(LS,'lesson','Lesson: words', () => lesson());
add(LS,'lesson-texts','Lesson: texts', () => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(1)}<div class="gap2">${card(`<span class="w">${TITLE}</span><br><span class="sub">${T('Story, short, 12 of 17 words','Рассказ, короткий, 12 из 17 слов')}</span>`,{to:'text'})}${card(`<span class="w">Payung merah muda</span><br><span class="sub">${T('Dialogue, short, 7 of 17 words','Диалог, короткий, 7 из 17 слов')}</span>`,{to:'dlg'})}</div>${B('q',T('New text','Новый текст'),'text-new','plus')}`}));
const editor = (o={}) => sheet(`<div class="nav" style="padding:0">${cancel(o.to||'lesson').replace('>',' data-dirty="word-leave">')}<h1>${T('Word','Слово')}</h1>${nb(T('Done','Готово'),o.to||'lesson',1)}</div>${o.re?`<div class="termrow">${field('Bahasa Indonesia',W[0][0],{w:1})}${SAY(W[0][0])}</div>${reRow(o)}`:field('Bahasa Indonesia',W[0][0],{w:1})}${field(T('Russian, main','Русский, основной'),o.miss?'':W[0][1].RU,o.miss?{err:T('Without it, this word is skipped in Recall','Без него слово не попадёт во «Вспоминание»')}:{})}${field('English',W[0][1].EN)}${field(T('Note','Заметка'),'',{ph:T('Optional','Необязательно')})}<p class="foot gap2">${T('Editing does not reset progress.','Правка не сбрасывает прогресс.')}</p>${B('d',T('Delete word','Удалить слово'),'word-delete')}`);
add(LS,'lesson-menu','Lesson actions', () => lesson(sheet(`<p class="t">${L3}</p><div class="gap2">${li(T('Add words from a photo','Добавить по фото'),{ic:'cam',to:'photos'})}${li(T('Add a word','Добавить слово'),{ic:'plus',to:'word-edit'})}${li(T('Rename','Переименовать'),{ic:'pen',to:'lesson'})}</div>${B('d',T('Delete lesson','Удалить параграф'),'lesson-delete')}`)));
add(LS,'lesson-delete','Delete a lesson', () => lesson(alert_(T('Delete this lesson?','Удалить параграф?'),T('Its 17 words, 2 texts and review progress will be deleted.','Удалятся 17 слов, 2 текста и прогресс повторения.'),B('d',T('Delete','Удалить'),'lessons')+B('q',T('Cancel','Отмена'),'lesson'))));
add(LS,'word-edit','Edit a word', () => lesson(editor()));
add(LS,'word-edit-missing','Main translation missing', () => lesson(editor({miss:1})));
const leave = (t, s, yes, no, stay, to, here) => alert_(t, s, B('p',yes,to)+B('d',no,to)+B('q',stay,here));
const KEEPING = T('Keep editing','Продолжить правку'), SAVE = T('Save','Сохранить'), DROP = T('Don’t save','Не сохранять');
add(LS,'word-leave','Leaving a word with unsaved edits', () => lesson(editor()+leave(T('Save the changes?','Сохранить изменения?'),T(`You edited “${W[0][0]}”.`,`Вы изменили «${W[0][0]}».`),SAVE,DROP,KEEPING,'lesson','word-edit')));
add(LS,'word-delete','Delete confirmation', () => lesson(alert_(T(`Delete “${W[0][0]}”?`,`Удалить «${W[0][0]}»?`),T('Its cards and review progress will be deleted too.','Его карточки и прогресс повторения тоже удалятся.'),B('d',T('Delete','Удалить'),'lesson')+B('q',T('Cancel','Отмена'),'lesson'))));
const manual = (o = {}) => page({work:1, over:o.over, left:cancel(o.words ? 'manual-leave' : 'lessons'), title:T('New lesson','Новый параграф'), body:field(T('Lesson name','Название параграфа'),o.words?L3:'',{ph:T('For example, Lesson 4','Например, Урок 4')})+`<h2>${T('Words','Слова')}</h2>${o.words?`<div class="grp">${wrow(W[0])}${wrow(W[1])}</div>`:`<p class="sub">${T('Add the first word to save the lesson.','Добавьте первое слово, чтобы сохранить параграф.')}</p>`}${B('q',T('Add a word','Добавить слово'),o.words?'word-edit':'manual-filled','plus')}`, foot:o.words?B('p',T('Save 2 words','Сохранить 2 слова'),'lesson'):B('off',SAVE)});
add(LS,'manual','Lesson by hand', () => manual());
add(LS,'manual-filled','Lesson by hand: two words', () => manual({words:1}));
add(LS,'manual-leave','Leaving a lesson that is not saved', () => manual({words:1,over:leave(T('Save the lesson?','Сохранить параграф?'),T('It has 2 words that are not saved yet.','В нём 2 слова, они ещё не сохранены.'),SAVE,DROP,KEEPING,'lessons','manual-filled')}));
add(LS,'no-camera','iPhone only: no access to the camera', () => lessons(alert_(T('No access to the camera','Нет доступа к камере'),T('Allow the camera for OpenPagelex in iPhone Settings, or choose a photo you already have.','Разрешите OpenPagelex камеру в Настройках iPhone или выберите готовое фото.'),B('p',T('Open Settings','Открыть Настройки'),'no-camera')+B('q',T('Choose from library','Выбрать из галереи'),'photos')+B('q',T('Cancel','Отмена'),'new'))));

/* ---------- Photo to words ---------- */
const PH='Photo to words';
add(PH,'photos','Photos of the draft', () => page({work:1, left:nb(T('Close','Закрыть'),'lessons'), title:T('Photos','Фото'),
  body:`<p class="sub">${T('Up to 4 photos. Crop them so only the lesson is left.','До 4 фото. Обрежьте лишнее, чтобы остался только параграф.')}</p><div class="shots gap">${[0,1,2].map(n=>`<div class="shot">${paper(n)}<div class="acts">${IB('crop',T('Crop photo ','Обрезать фото ')+(n+1),'crop')}${IB('bin',T('Delete photo ','Удалить фото ')+(n+1))}</div></div>`).join('')}<div><button class="addp"${go('new')}>${I('plus')}${T('Add a photo','Ещё фото')}</button></div></div>`, foot:B('p',T('Next','Дальше'),'ai-first')}));
add(PH,'crop','Crop', () => page({work:1, left:cancel('photos'), title:T('Crop','Обрезка'), right:nb(T('Done','Готово'),'photos',1), body:`<div style="position:relative;margin:auto 0;overflow:hidden">${paper(0).replace('class="paper"','class="paper" style="font-size:17px"')}<div style="position:absolute;inset:7% 5% 22%;border:3px solid var(--pri);box-shadow:0 0 0 400px var(--scrim)"></div></div>`, foot:`<p class="sub center">${T('Drag the corners','Потяните за углы')}</p>`}));
const sendBody = data => `<p>${T(`We will send this to <b>${PROV}</b>, model <b>${MODEL}</b>.`,`Отправим в <b>${PROV}</b>, модель <b>${MODEL}</b>.`)}</p>${data}<p class="sub gap6">${T('The data goes to the provider under its own terms. OpenPagelex has no server of its own.','Данные уйдут провайдеру по его условиям. У OpenPagelex нет своего сервера.')}</p>`;
const sendFoot = (ok, no) => B('p',T('Send','Отправить'),ok)+B('q',T('Cancel','Отмена'),no);
const LG = `<h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский, English</p>`;
const send = over => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), over, body:sendBody(`<h2>${T('3 photos','3 фото')}</h2><div class="thumbs">${[0,1,2].map(paper).join('')}</div>${LG}<h2>${T('Instructions','Инструкция')}</h2><p>${T('Find the words and phrases, translate them and suggest a lesson name.','Найти слова и выражения, перевести их и предложить название параграфа.')}</p>`), foot:sendFoot('reading','photos')});
add(PH,'ai-first','One-time AI notice', () => send(sheet(`<p class="t">${T('Before your first photo','Перед первой отправкой')}</p><p class="gap2">${T('The provider will receive photos of your textbook pages and may keep them under its own rules.','Провайдер получит фото страниц учебника и может хранить их по своим правилам.')}</p><p class="gap2">${T('You will see what is being sent every time.','Каждый раз перед отправкой вы увидите, что именно уходит.')}</p><div class="gap">${note('w0','warn',FREE)}</div><div class="gap">${B('p',T('Got it','Понятно'),'send')}</div>`)));
add(PH,'send','What will be sent', () => send());
add(PH,'reading','Recognition in progress', () => page({work:1, body:`<div class="mid0"><div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div><p class="t gap6">${T('Finding words in 3 photos','Ищем слова на 3 фото')}</p><p class="sub">${T('This can take a minute. If you leave, the photos stay in the draft.','Это может занять минуту. Если выйти, фото останутся в черновике.')}</p>${waitBar(T('Finding words','Ищем слова'),'gap6')}</div>`, foot:B('q',T('Cancel','Отмена'),'photos')}));
const tag = (k, ic, s) => `<span class="tagline ${k}">${I(ic)}${s}</span>`;
const check = (top='', over) => page({work:1, over, left:nb(T('Close','Закрыть'),'check-leave'), title:T('Check the words','Проверьте слова'),
  body:top+field(T('Lesson name','Название параграфа'),L3)+`<div class="row2 gap" style="align-items:center"><span class="g hl" style="flex:1">${W.length > 40 ? T('52 words','52 слова') : T('18 words','18 слов')}</span>${nb(T('2 to check','Проверить 2'),'check-word',1)}</div><div class="grp">${wrow(W[0])}${wrow(W[6],{tag:tag('warn','warn',T('AI is not sure','ИИ не уверен'))})}${wrow(W[4],{c:'off0',tag:tag('','book',T('Already in “Lesson 1”','Уже есть в «Урок 1»')),end:`<button class="ib" role="switch" aria-checked="false" aria-label="${T('Add anyway','Всё равно добавить')}"><i class="sw"></i></button>`})}${wrow(W[1])}${wrow(W[2])}${wrow(W[3])}${W.slice(7).map(w => wrow(w)).join('')}</div>${B('q',T('Add a word','Добавить слово'),'word-edit','plus')}`, foot:B('p',W.length > 40 ? T('Save 51 words','Сохранить 51 слово') : T('Save 17 words','Сохранить 17 слов'),'lesson')});
add(PH,'check','Check the result', () => check());
const doubt = (w, why, last) => sheet(`<div class="nav" style="padding:0">${nb(T('Close','Закрыть'),'check')}<h1>${last?T('2 of 2 to check','Проверка 2 из 2'):T('1 of 2 to check','Проверка 1 из 2')}</h1><span></span></div>${why}${field('Bahasa Indonesia',w[0],{w:1})}${field(T('Russian, main','Русский, основной'),w[1].RU)}${field('English',w[1].EN)}<div class="gap">${B('p',last?T('Done','Готово'):T('Next','Дальше'),last?'check':'check-word-2')}</div>${B('d',T('Remove from the list','Убрать из списка'),last?'check':'check-word-2')}`);
add(PH,'check-word','Doubtful words, one by one: AI is not sure', () => check('', doubt(W[6], note('w0','warn',T('AI is not sure it read this word correctly. Compare it with the textbook.','ИИ не уверен, что верно прочитал слово. Сверьте с учебником.')))));
add(PH,'check-word-2','Doubtful words, one by one: already saved', () => check('', doubt(W[4], note('','book',T('Already in “Lesson 1”. It will not be added again unless you turn it on in the list.','Уже есть в «Урок 1». Второй раз не добавится, если не включить его в списке.')), 1)));
add(PH,'check-partial','Partial answer', () => check(note('w0','warn',T('Not everything was recognized. Check against the textbook.','Распознано не всё — проверьте по учебнику.'))));
add(PH,'check-leave','Leaving the word check', () => check('', leave(T('Keep the list for later?','Оставить список на потом?'),T('The 17 words and your edits will stay in the draft. You won’t need to send the photos again.','17 слов и ваши правки останутся в черновике. Отправлять фото заново не придётся.'),T('Keep in the draft','Оставить в черновике'),T('Delete the draft','Удалить черновик'),T('Keep checking','Продолжить проверку'),'lessons','check')));
const fail = (t, s, f, bare) => page({work:1, left:nb(T('Close','Закрыть'),bare?'lesson-texts':'lessons'), body:`<div class="mid0">${bare?'':`<div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div>`}<p class="t gap6">${t}</p><p class="sub">${s}</p></div>`, foot:f});
const kept = T(' Your photos are saved in the draft.',' Фото сохранены в черновике.');
const again = B('p',T('Try again','Повторить'),'reading');
add(PH,'no-words','No words found', () => fail(T('No words found','Не удалось найти слова'),T('Lay the page flat, add light and move closer so the text is larger.','Положите страницу ровно, добавьте света и снимите крупнее.'),B('p',T('Retake','Переснять'),'photos','cam')+B('q',T('Enter by hand','Ввести вручную'),'manual')));
add(PH,'err-offline','No network', () => fail(T('No internet connection','Нет сети'),T('Connect to the internet and try again.','Подключитесь к интернету и повторите.')+kept,again));
add(PH,'err-key','Invalid key', () => fail(T('The key was not accepted','Неверный ключ'),T(`${PROV} rejected the key. Check it in settings.`,`${PROV} не принял ключ. Проверьте его в настройках.`)+kept,B('p',T('Open AI settings','Открыть настройки ИИ'),'ai')+B('q',T('Try again','Повторить'),'reading')));
const LIM = T('Provider limit reached','Превышен лимит у провайдера'), CHOOSE = T('Choose a model','Выбрать модель');
const OTHER = T('This happens on the free plan. Try again later or choose another model: it may have its own limit.','На бесплатном тарифе так бывает. Повторите позже или выберите другую модель: у неё может быть свой лимит.');
const UNFIT = T('This model doesn’t work here','Эта модель не подходит'), id_ = m => `<b dir="ltr">${m}</b>`;
const errModel = m => fail(UNFIT,T(`${id_(m)} can’t handle these photos or is no longer available. Choose another one.`,`${id_(m)} не может обработать эти фото или больше не работает. Выберите другую.`)+kept,B('p',CHOOSE,'model-fix')+B('q',T('Enter by hand','Ввести вручную'),'manual'));
const OLD = 'gemini-3-flash-preview', FT = 'ft:gpt-6-luna-2026-08-12:language-club:lesson-words-second-try:Bq7xT2Lm';
add(PH,'err-model','The model does not work: photos', () => errModel(OLD));
add(PH,'err-limit','Provider limit', () => fail(LIM,OTHER+kept,again+B('q',CHOOSE,'model-fix')+B('q',T('Enter by hand','Ввести вручную'),'manual')));
add(PH,'err-timeout','Provider did not answer', () => fail(T('The provider did not answer','Провайдер не ответил'),T('Try again in a minute.','Повторите через минуту.')+kept,again));
add(PH,'no-key','No AI key', () => fail(T('An AI key is needed','Нужен ключ ИИ'),T('Add a key and the AI will read the words from your photos. A free Google key is enough.','Добавьте ключ, и ИИ найдёт слова на фото. Хватит бесплатного ключа Google.')+kept,B('p',T('Add a key','Добавить ключ'),'ai-empty')+B('q',T('Enter by hand','Ввести вручную'),'manual')));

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
const bar = (n, m, to, done) => `<div class="nav run">${IB('x',T('End session','Закончить'),to)}<div class="bar" role="progressbar" aria-label="${T('Progress','Прогресс')}" aria-valuenow="${n}" aria-valuemax="${m}"><i style="width:${(Flow.on && !done ? n - 1 : n)/m*100}%"></i></div><span class="cnt">${T(`${n} of ${m}`,`${n} из ${m}`)}</span></div>`;
const fit = s => s.length > 45 ? ' l' : s.length > 14 ? ' m' : '';
const big = (s, html) => `<p class="wx${steady && s.length > 24 ? ' l' : fit(s)}" dir="auto">${html || s}</p>`;
const WAVE = `<svg class="wave" viewBox="0 0 786 26" preserveAspectRatio="none" aria-hidden="true"><path d="M0 27V8C30 0 60 0 95 12S165 26 205 12 290 2 320 12 370 20 393 8C423 0 453 0 488 12S558 26 598 12 683 2 713 12 763 20 786 8V27Z"/></svg>`;
const bubble = (mood, hint, body, end = '') => `<div class="ask">${blob('pink', mood)}<div class="bub"><div><p class="sub">${hint}</p>${body}</div>${end}</div></div>`;
const NOTES = on => !on && NOTE === NOTE0 ? '' : `<p class="sub">${T('Note: ','Заметка: ')}${NOTE}</p>`;
const nextB = to => B('p',T('Next','Дальше'),to);
// the panel under every answer. r: good | bad | idk
const panel_ = (r, title, body, calm) => `<section class="res ${r}">${WAVE}<div class="act">${blob('blot', r === 'idk' || calm ? '' : r, calm ? 'typo' : r)}</div><div role="status"><h2 tabindex="-1">${title}</h2>${body}</div></section>`;
// one column (OPL-121): the panel never repeats what stands above it. The question keeps its card, the right answer its row; a screen reader still gets everything, in the old order
// .all: the word and every translation. It is drawn only when the question has left the screen (class "full"), and is always read aloud. .brief: what is not visible above
const slim = (r, w, brief, note, say) => `<section class="res slim ${r}">${WAVE}<div class="act">${blob('blot', r === 'idk' ? '' : r, r)}</div><div role="status"><div class="hd"><h2 tabindex="-1">${TITLES[r]}</h2>${say}${r === 'good' ? '' : `<p class="sub${say ? ' own' : ''}" aria-hidden="true">${T('We’ll ask again','Скоро повторим')}</p><p class="vh">${BACK}</p>`}</div><div class="all">${wordLine(w)}${TR(w[1])}</div>${brief ? `<div class="brief" aria-hidden="true">${brief}</div>` : ''}${note}</div></section>`;
const TITLES = {good:T('Correct!','Верно!'), bad:T('Incorrect','Неверно'), idk:T('Here it is','Вот ответ')};
/* a word inside a sentence (OPL-90). '#' in t marks every place of the word. Ink covers what is not known yet: the word itself or the translation */
const SENMAX = 90, TRPANEL = 1.3; // the longest sentence, a wide letter counts as two; from this text size the translation moves into the panel, no ink is drawn
const GAPINK = `<svg viewBox="0 0 74 30" aria-hidden="true"><path class="base" d="M2 27.5H72"/><path class="blot" d="M14 24C5 23 4 13 12 11 12 3 22 1 27 6 32 0 42 0 45 6 52 1 63 5 60 12 67 15 63 24 55 23 50 26 44 22 38 24 31 27 22 26 14 24z"/><circle class="blot" cx="69.5" cy="8" r="2.6"/></svg>`;
const sentence = (s, w, how, r) => s.t.split('#').map(x => `<span>${esc(x)}</span>`).join(how === 'gap' && !r ? `<span class="gapw" role="img" lang="${ru ? 'ru' : 'en'}" aria-label="${T('missing word','пропуск')}">${GAPINK}</span>` : `<strong class="spot${how === 'gap' ? ' found' : ''}"><span class="vh" lang="${ru ? 'ru' : 'en'}">${T('highlighted: ','выделено: ')}</span>${w[0]}</strong>`);
const SENTR = T('Sentence translation: ','Перевод предложения: ');
const senAsk = (mood, D, w, r, opts) => { const s = D.s, big_ = SCALE > TRPANEL, gap = D.how === 'gap';
  return `<div class="ask sen">${blob('pink', mood)}<div class="cue"><p class="${gap ? 'sub' : 'hl'}">${D.hint}</p>${gap ? `<p class="wx${fit(w[1].RU)}" dir="auto">${w[1].RU}</p><p class="sub">${Object.values(w[1]).slice(1).map(v => `<span dir="auto">${v}</span>`).join('<br>')}</p>` : ''}</div>${gap ? '' : SAY(w[0])}<div class="bub"><div><p class="stn" dir="auto" lang="id">${sentence(s, w, D.how, r)}</p>${!s.tr || big_ || !r && !opts ? '' : r ? `<p class="str" dir="auto"><span${opts ? ' class="dry"' : ''}>${s.tr}</span></p>` : `<p class="str" dir="auto" aria-hidden="true"><span class="wet0">${s.tr}</span></p>`}</div></div></div>`; };
const senTr = s => s && s.tr && SCALE > TRPANEL ? `<p class="gap2">${SENTR}<span dir="auto">${s.tr}</span></p>` : '';
const wordLine = (w, html) => `<div class="ans">${big(w[0], html)}${SAY(w[0])}</div>`;

let steady = 0; // options in one column: Listen keeps the height of its card after the answer
const DIR = {
  q: {n:6, right:6, wrong:[3,2,1], next:'recall-q', hint:T('What does this mean?','Что это значит?'), body:w => big(w[0]), end:w => SAY(w[0]), opt:w => Object.values(w[1])[0]},
  recall: {n:7, right:0, wrong:[2,4,3], next:'listen-q', hint:T('How do you say this?','Как это сказать?'), body:w => big(w[1].RU) + `<p class="sub">${Object.values(w[1]).slice(1).map(v => `<span dir="auto">${v}</span>`).join('<br>')}</p>`, opt:w => w[0], show:1},
  listen: {n:8, right:5, wrong:[1,3,2], next:'type-q', hint:T('What does this word mean?','Что значит это слово?'), body:(w, r) => r === 'skip' ? `<p class="silent">${I('mute')}${WHY[VO.st]}</p>` : steady && !BEFORE && r !== 'skip' ? `<div class="hold${r ? '' : ' ask0'}"><div${r ? ' inert' : ''}>${playBtn(w[0])}</div><div class="said"${r ? '' : ' inert'}>${big(w[0])}${SAY(w[0])}</div></div>` : steady ? `<div class="hold"><div${r ? ' inert' : ''}>${playBtn(w[0])}</div>${r ? big(w[0]) : ''}</div>` : r ? big(w[0]) : playBtn(w[0]), end:(w, r) => r && r !== 'skip' && !steady ? SAY(w[0]) : '', opt:w => Object.values(w[1])[0]}
};
// words that make the options stand in one column. col: translations, colr: the word itself, with the tallest panel; ar: another script
const withW = (words, f) => (...a) => { const keep = W; W = words; try { return f(...a); } finally { W = keep; } };
const COL = [['pelancong',{RU:'путешественник',EN:'traveller'}],['lewat',{RU:'проходить мимо',EN:'to pass by'}],['payung',{RU:'зонт',EN:'umbrella'}],['tamu',{RU:'гость',EN:'guest'}]];
const COLR = [['memperkenalkan',{RU:'представлять друзей',EN:'to introduce'}],['mempertimbangkan',{RU:'обдумывать',EN:'to think over',DE:'überlegen'}],['membaca',{RU:'читать',EN:'to read'}],['menunggu',{RU:'ждать',EN:'to wait'}]];
const COLL = [['menonton hujan',{RU:'сидеть у окна и смотреть, как над рекой медленно собирается большой летний дождь',EN:'to sit by the window'}],['pabrik',{RU:'сельскохозяйственномашиностроительнейший',EN:'an invented long word'}],['payung',{RU:'зонт',EN:'umbrella'}],['tamu',{RU:'гость',EN:'guest'}]];
const COLA = [['محطة القطار المركزية في المدينة',{RU:'вокзал',EN:'station'}],['مظلة المطر الكبيرة',{RU:'большой зонт',EN:'large umbrella'}],['نافذة',{RU:'окно',EN:'window'}],['ضيف',{RU:'гость',EN:'guest'}]];
// OPL-121. Every length in every direction: [word, translations], the first one is the right answer
const LEN121 = {
  one:[['pendatang',{RU:'приезжий',EN:'newcomer'}],['mempertanggungjawabkan',{RU:'отвечать за поступок',EN:'to answer for'}],['pelancong',{RU:'путешественник',EN:'traveller'}],['menunggu',{RU:'ждать',EN:'to wait'}]],
  mix:[['berteduh',{RU:'пережидать дождь под навесом или деревом',EN:'to take shelter from the rain'}],['bergegas',{RU:'торопиться, чтобы успеть на последний автобус',EN:'to hurry'}],['tersesat',{RU:'заблудиться',EN:'to get lost'}],['berkelana sendirian ke luar kota',{RU:'долго странствовать без определённой цели',EN:'to wander'}]],
  two:[['menunggu hujan reda di bawah atap toko',{RU:'ждать под крышей магазина, пока не кончится дождь',EN:'to wait under the roof of a shop until the rain is over'}],['berlari mengejar bus yang sudah berangkat',{RU:'бежать за автобусом, который уже уехал',EN:'to run after a bus that has left'}],['menjemur pakaian basah di halaman belakang',{RU:'сушить мокрую одежду на заднем дворе',EN:'to dry wet clothes in the back yard'}],['menyeberangi jembatan sambil memegang payung',{RU:'переходить мост, держа в руке зонт',EN:'to cross a bridge with an umbrella'}]],
  note:[['menunggu hujan reda',{RU:'ждать под крышей магазина или на остановке, пока на улице не кончится сильный дождь',EN:'to wait until the rain is over',DE:'warten, bis der Regen vorbei ist'}],['mengejar bus yang berangkat',{RU:'бежать за автобусом, который уже уехал',EN:'to run after a bus'}],['menjemur pakaian',{RU:'сушить мокрую одежду на заднем дворе',EN:'to dry clothes'}],['menyeberang',{RU:'переходить',EN:'to cross'}]],
  edge:[['menunggu hujan deras reda di bawah atap toko buku tua dekat jembatan kayu besar ini',{RU:'ждать под крышей старого книжного магазина у моста, пока не кончится сильный ливень',EN:'to wait under the roof of an old bookshop near the bridge until the downpour is over',DE:'Regenschirmständerabdeckungsherstellungen',KA:'დიდი ქოლგა'}],['pertanggungjawabankeberlangsunganhidupnya',{RU:'сельскохозяйственномашиностроительнейший',EN:'an invented long word'}],['payung',{RU:'зонт',EN:'umbrella'}],['tamu',{RU:'гость',EN:'guest'}]],
  rtl:[['انتظار توقف المطر تحت سقف المحل القديم',{RU:'ждать под крышей, пока не кончится дождь',AR:'انتظار نهاية المطر'}],['مظلة المطر الكبيرة',{RU:'большой зонт',AR:'مظلة'}],['نافذة',{RU:'окно',AR:'شباك'}],['ضيف',{RU:'гость',AR:'زائر'}]]
};
const col = {right:1, wrong:[0,2,3]};
Object.assign(DIR, {col:{...DIR.q, ...col, n:6, next:'colr-q'}, colr:{...DIR.recall, ...col, n:7, next:'coll-q'}, coll:{...DIR.q, ...col, n:8, next:'cola-q'}, cola:{...DIR.recall, ...col, n:9, next:'col-q'}});
// the width of the phone in points and the text size, for the two rules of the app: one column if the text is large or a word does not fit
const SCALE = +q.get('scale') || 1, PHONE = +q.get('w') || 393, INNER = PHONE - 32, NARROW = INNER < 2 * 137 * SCALE + 12;
const wide = (() => { const x = document.createElement('canvas').getContext('2d'); return t => { x.font = `600 ${19.04 * SCALE}px -apple-system, system-ui, sans-serif`; return Math.max(...t.split(' ').map(v => x.measureText(v).width)) > (INNER - 12) / 2 - 36; }; })();
let BEFORE = sessionStorage.getItem('before') === '1'; // the column as it is in the app today
const BACK = T('This word will come back in this session.','Слово ещё вернётся в этом повторении.');
for (const [k, from, n, next] of [['cq','q',6,'cr-q'],['cr','recall',7,'cl-q'],['cl','listen',8,'cq-q']]) DIR[k] = {...DIR[from], n, next, right:0, wrong:[1,2,3], c121:1};
const AT = () => Math.min(3, Math.max(0, (+q.get('at') || 4) - 1)), PICK = at => q.get('pick') ? +q.get('pick') : at ? 0 : 3; // the place of the right answer; the wrong one that was pressed
const choice = (d, r, count = 4) => {
  const D = DIR[d], at = AT(), three = [...D.wrong], list = (D.c121 ? (three.splice(at, 0, D.right), three) : [D.wrong[0], D.right, D.wrong[1], D.wrong[2]]).slice(0, count), w = W[D.right], id = d === 'q' ? 'review' : d, wrong = D.c121 ? list[PICK(at)] : D.wrong[0];
  const long = list.some(i => D.opt(W[i]).length > 24 || !NARROW && wide(D.opt(W[i]))), inCol = long || NARROW, fit121 = inCol && !BEFORE && !D.s && r !== 'skip'; steady = inCol && !D.s;
  const o = (i, n) => {
    const k = !r ? '' : r === 'skip' ? 'dim' : i === D.right ? 'good' : r === 'bad' && i === wrong ? 'bad' : 'dim';
    const word = k === 'bad' ? T('Your answer','Ваш ответ') : k === 'good' && r !== 'good' ? T('Correct answer','Верный ответ') : '';
    if (inCol) { // the mark sits on the border, in the space that is there before the answer too
      const tag = k === 'good' || k === 'bad' ? `<span class="mk ${k}">${I(k === 'good' ? 'ok' : 'x')}${word ? `<span>${word}</span>` : `<span class="vh">${T('Correct answer','Верный ответ')}</span>`}</span>` : '', t = `<span dir="auto">${D.opt(W[i])}</span>`;
      return `<div class="row1">${r ? `<div class="op ${k}">${t}</div>${tag}` : `<button class="op"${go(`${id}-${i === D.right ? 'ok' : 'bad'}`)} data-pick121="${n}">${t}</button>`}</div>`;
    }
    const t = `<span dir="auto">${D.opt(W[i])}${k === 'bad' ? `<small>${T('Your answer','Ваш ответ')}</small>` : k === 'good' && r !== 'good' ? `<small>${T('Correct answer','Верный ответ')}</small>` : ''}</span>${k === 'good' ? I('ok') : k === 'bad' ? I('x') : ''}`;
    return r ? `<div class="op ${k}">${t}</div>` : `<button class="op"${go(`${id}-${i === D.right ? 'ok' : 'bad'}`)}>${t}</button>`;
  };
  const skip = r === 'skip', n = skip && VO.n, rest = Object.entries(w[1]).slice(D.show ? 9 : 1), notes = D.c121 ? (q.get('len') === 'note' ? `<p class="sub">${T('Note: ','Заметка: ')}${T('also about waiting at a bus stop when the bus is late','говорят и про ожидание на остановке, когда автобус опаздывает')}</p>` : '') : NOTES(d === 'q' || d.startsWith('col'));
  const compact = fit121 && r && slim(r, w, rest.length ? TR(Object.fromEntries(rest)) : '', notes, D.show ? SAY(w[0]) : '');
  return page({bar:bar(D.n, D.m || 24, skip ? 'today-deferred' : 'today-half', r), tone:skip ? 'idk' : r, more:compact ? `<button class="mor" data-more tabindex="-1" aria-hidden="true"><span>${T('More','Ещё')}${I('d')}</span></button>` : '',
    body:(D.s ? senAsk(r === 'good' ? r : '', D, w, r, 1) : bubble(r === 'good' ? r : '', D.hint, D.body(w, r), D.end ? D.end(w, r) : '')) + `<div class="opts${long ? ' long' : NARROW ? ' low' : ' two'}${inCol ? ' col' : ''}${inCol && BEFORE ? ' was' : ''}">${list.map(o).join('')}</div>${r ? '' : `<div class="peek">${blob('blot','')}</div>`}`,
    res:skip ? panel_('idk', n ? T(`${n} cards for later`,`Отложим ${n} ${plural(n,'карточку','карточки','карточек')}`) : T('Let’s keep it for later','Отложим это слово'), `<p>${n ? T('These words can’t be played right now. You’ll hear them in your next review.','Эти слова сейчас не озвучить. Спросим их на слух в следующем повторении.') : T('This word can’t be played right now. You’ll hear it in your next review.','Это слово сейчас не озвучить. Спросим его на слух в следующем повторении.')}</p><p class="sub">${T('This is not a mistake.','Это не ошибка.')}</p>`) : compact ? compact : r && panel_(r, TITLES[r], (D.s ? (D.show ? wordLine(w) : '') + TR(w[1]) + senTr(D.s) + NOTES() + (r === 'good' ? '' : `<p class="sub">${BACK}</p>`) : (r === 'good' ? '' : `<p>${BACK}</p>`) + (D.show ? wordLine(w) : '') + TR(w[1]) + notes)),
    foot:r ? nextB(D.next) : B('s',T('I don’t know','Не знаю'),`${id}-idk`)});
};
for (const [d, id, name] of [['q','review','Recognize'],['recall','recall','Recall'],['listen','listen','Listen']]) {
  add(RV, `${id}-q`, `${name}: question`, () => choice(d));
  add(RV, `${id}-ok`, `${name}: correct`, () => choice(d, 'good'));
  add(RV, `${id}-bad`, `${name}: mistake`, () => choice(d, 'bad'));
  add(RV, `${id}-idk`, `${name}: I don’t know`, () => choice(d, 'idk'));
}
const FIT121 = 'The answer fits (OPL-121)', withLen = f => () => withW(LEN121[q.get('len')] || LEN121.two, f)();
for (const [d, name] of [['cq','Recognize'],['cr','Recall'],['cl','Listen']]) for (const [k, r, n] of [['q','','question'],['ok','good','correct'],['bad','bad','mistake'],['idk','idk','I don’t know']]) add(FIT121, `${d}-${k}`, `${name}: ${n}`, withLen(() => choice(d, r)));
const CL = 'One column (OPL-111)', NAMES = {col:'Options in one column', colr:'The same, the tallest panel', coll:'80 characters and a word of 40 letters', cola:'Another script, right to left'};
for (const [d, words] of Object.entries({col:COL, colr:COLR, coll:COLL, cola:COLA})) for (const [k, r, name] of [['q','','before the answer'],['ok','good','correct'],['bad','bad','mistake'],['idk','idk','I don’t know']]) add(CL, `${d}-${k}`, `${NAMES[d]}: ${name}`, withW(words, () => choice(d, r)));
const w0 = i => () => W[i][0];
add(RV,'review-wait','Voice: waiting up to 4 seconds, answering is possible', withVO({w:w0(6),st:'wait'}, () => choice('q')));
add(RV,'review-silent','Voice: 🔊 pressed, nothing to play', withVO({w:w0(6),st:'net'}, () => choice('q')));
add(RV,'review-silent-model','Voice: 🔊 pressed, the model does not work', withVO({w:w0(6),st:'model'}, () => choice('q')));
add(RV,'listen-wait','Listen: waiting for the voice', withVO({w:w0(5),st:'wait'}, () => choice('listen')));
add(RV,'listen-skip','Listen: the card is postponed', withVO({w:w0(5),st:'none'}, () => choice('listen','skip')));
add(RV,'listen-skip-many','Listen: all cards without a recording are postponed', withVO({w:w0(5),st:'net',n:5}, () => choice('listen','skip')));
add(LS,'lesson-silent','Voice: 🔊 pressed in the list, nothing to play', withVO({w:w0(1),st:'limit'}, () => lesson()));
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
  const q = K.ear && !done ? playBtn(w[0]) : big(w[1].RU) + `<p class="sub">${Object.values(w[1]).slice(1).map(v => `<span dir="auto">${v}</span>`).join('<br>')}</p>`;
  const body = K.s ? senAsk(mood, {how:'gap', s:K.s, hint:T('Type what’s missing','Введите, что пропущено')}, w, done && r) : bubble(mood, K.ear ? T('Type what you hear','Введите, что услышали') : T('Type it in Bahasa Indonesia','Введите на Bahasa Indonesia'), q);
  if (!done) return page({bar:bar(K.n, K.m, K.exit), kbd:1,
    body:body + (r === 'syn' ? `<div class="gap" role="status">${note('','ok',T(`<b>${SYN}</b> is also correct, but another word is needed here. Try again.`,`<b>${SYN}</b> — тоже верно, но здесь нужно другое слово. Попробуйте ещё раз.`))}</div>` : '') + `<label class="field"><span>${T('Your answer','Ваш ответ')}</span><input class="w" data-typed value="${esc(typed)}" lang="id" autocapitalize="off" autocorrect="off" autocomplete="off" spellcheck="false" placeholder="${T('Word or phrase','Слово или фраза')}"></label>`,
    foot:`<div class="row2">${B('s',T('I don’t know','Не знаю'),`${key}-idk`)}<button class="btn ${typed ? 'p' : 'off'}" data-check="${key}"${typed ? '' : ' disabled'}>${T('Check','Проверить')}</button></div>`});
  const mine = shown ? `<div class="op typed ${tone}"><span><small>${T('You typed','Вы ввели')}</small><span class="w" dir="auto">${s && s.kind === 'extra' ? hit(shown, s.t, s.gap) : esc(shown)}</span></span></div>` : '';
  return page({bar:bar(K.n, K.m, K.exit, 1), tone, body:body + mine,
    res:panel_(tone, r === 'typo' ? T('Correct, with a typo','Верно, но есть опечатка') : TITLES[r], (s ? `<p>${why(s)}</p>` : r === 'bad' ? `<p>${T('Correct spelling:','Правильно пишется так:')}</p>` : '') + wordLine(w, s && s.kind !== 'extra' ? hit(w[0], s.r, s.gap) : '') + TR(w[1]) + senTr(K.s) + NOTES() + (K.back && (r === 'bad' || r === 'idk') ? `<p class="sub">${K.back}</p>` : ''), r === 'typo'),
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
const exlist = (o = {}) => page({left:back(T('Lesson','Параграф'),'lesson'), large:T('Exercises','Упражнения'), body:`<p class="sub" style="margin-bottom:16px">${L3}. ${T('All 17 words in random order. Review dates do not change.','Все 17 слов в случайном порядке. Расписание повторения не меняется.')}</p>${o.noMain?exOff(T('Spelling','Написание'),T('No word here has a Russian translation yet. Add at least one.','Ни у одного слова нет перевода на русский. Добавьте хотя бы один.')):card(two(T('Spelling','Написание'),T('See the translation, type the word','По переводу ввести слово')),{to:'spell-q'})}${o.noVoice?exOff(T('Dictation','Диктант'),T('Nothing can read Bahasa Indonesia aloud yet','Озвучить Bahasa Indonesia пока нечем')):card(two(T('Dictation','Диктант'),T('Listen and type the word','Услышать и ввести слово')),{to:'dict-q'})}${o.noVoice?B('q',T('How to turn on audio','Как включить озвучку'),'no-voice'):''}`});
add(EX,'exercises','Choose an exercise', () => exlist());
add(EX,'exercises-no-voice','Dictation without a voice', () => exlist({noVoice:1}));
add(EX,'exercises-no-main','Spelling without main translations', () => exlist({noMain:1}));
typedScreens(EX, 'spell', 'Spelling');
typedScreens(EX, 'dict', 'Dictation');
const again2 = B('q',T('Start over','Пройти ещё раз'),'spell-q');
add(EX,'ex-result','Result with mistakes', () => page({title:T('Spelling','Написание'), large:T('14 of 17 correct','Верно 14 из 17'), body:`<h2 style="margin-top:0">${T('Mistakes','Ошибки')}</h2>${[4,3,6].map(i=>wcard(W[i])).join('')}`, foot:B('p',T('Finish','Готово'),'lesson')+again2}));
add(EX,'ex-result-all','Result without mistakes', () => page({title:T('Spelling','Написание'), body:`<div class="whole">${empty(T('All 17 words correct','Все 17 слов верно'),T('You are ready for class.','Можно идти на урок.'),`<div class="duo">${blob('blot','good','good')}</div>`)}</div>`, foot:B('p',T('Finish','Готово'),'lesson')+again2}));

add(EX,'dict-wait','Dictation: waiting for the voice', withVO({w:w0(4),st:'wait'}, () => typing('dict','')));
const againD = B('q',T('Start over','Пройти ещё раз'),'dict-q');
add(EX,'dict-skipped','Dictation result: some words were skipped', () => page({title:T('Dictation','Диктант'), large:T('12 of 15 correct','Верно 12 из 15'), body:`<h2 style="margin-top:0">${T('Mistakes','Ошибки')}</h2>${[4,3,6].map(i=>wcard(W[i])).join('')}<h2>${T('2 words skipped','Пропущено 2 слова')}</h2><p class="sub" style="margin:-4px 0 12px">${T('They couldn’t be played: no internet. They are not in the score.','Не получилось озвучить: нет сети. В счёт они не вошли.')}</p>${[1,5].map(i=>wcard(W[i])).join('')}`, foot:B('p',T('Finish','Готово'),'lesson')+againD}));
add(EX,'dict-none','Dictation: no word could be played', () => page({title:T('Dictation','Диктант'), left:IB('l',T('Exercises','Упражнения'),'exercises'), body:empty(T('Dictation needs a voice','Для диктанта нужен голос'),T('None of the words could be played: no internet. Try again when you are online.','Ни одно слово не получилось озвучить: нет сети. Повторите, когда она появится.')), foot:B('p',T('Try again','Повторить'),'dict-q')+B('q',T('Practice spelling instead','Перейти к «Написанию»'),'spell-q')}));

/* ---------- Texts: a story or a dialogue, read by the phone or by Google (OPL-88) ---------- */
const TX='AI texts', DG='AI texts: a dialogue', RDG='Reading aloud: Google';
let NM = ['Rina','Budi'], RTL = 0; // the two people. RTL: the edge screen in another script
// the kind and the length are two choices on one screen; the third length comes with OPL-90
const PIC = {
  text:'<svg class="pic" viewBox="18 0 96 56" aria-hidden="true"><path class="d1" d="M20 5C34 1 66 2 78 5c5 9 4 36 1 45-14 4-46 4-60 0-4-10-4-36 1-45z"/><path class="ln" d="M31 17h35M31 28h35M31 39h20"/></svg>',
  dlg:'<svg class="pic" viewBox="0 0 96 56" aria-hidden="true"><path class="d1" d="M10 5c12-4 38-4 47 0 5 7 5 20 0 26-9 3-23 3-32 2-4 5-9 7-15 7 3-3 4-6 3-9-7-4-8-20-3-26z"/><path class="d2" d="M42 24c12-4 34-3 43 0 5 7 4 18 0 23 0 3 1 5 3 7-6 0-10-2-13-5-10 2-24 2-32-1-5-6-5-18-1-24z"/><path class="ln" d="M20 14h26M54 34h20"/></svg>'
};
const radio = (on, main, o = {}) => `<button class="opt ${o.c||''} ${on?'sel':''}" role="radio" data-opt="${o.v||''}" aria-checked="${!!on}">${o.pic||''}<span class="g">${main}</span>${on?I('ok','ti'):''}</button>`;
let KIND = 'text', LEN = 'short'; // what the viewer has chosen, so the next screens agree with it
const LENS = {short:[T('Short','Короткий'),T('About 80 words','Около 80 слов')], medium:[T('Medium','Средний'),T('About 200 words','Около 200 слов')], series:[T('A series for the whole lesson','Серия на весь параграф'),T('Short parts that share a plot','Короткие части с общим сюжетом')]};
const goNew = () => (LEN === 'series' ? {text:'ser', dlg:'serd'}[KIND] : KIND) + '-send';
const newText = (series, kind = KIND, picked) => { const len = picked || (series ? 'series' : LEN === 'series' ? 'short' : LEN); return page({work:1, left:cancel('lesson-texts'), title:T('New text','Новый текст'), body:`<p>${T('The AI will write a text using the words from this lesson.','ИИ напишет текст со словами этого параграфа.')}</p>
  <h2 id="k0">${T('Kind','Вид')}</h2><div class="kinds" role="radiogroup" aria-labelledby="k0">${radio(kind === 'text',two(T('Story','Рассказ'),T('One narrator','Один рассказчик')),{c:'kind',v:'text',pic:PIC.text})}${radio(kind === 'dlg',two(T('Dialogue','Диалог'),T('A woman and a man','Женщина и мужчина')),{c:'kind',v:'dlg',pic:PIC.dlg})}</div>
  <h2 id="k1">${T('Length','Длина')}</h2><div role="radiogroup" aria-labelledby="k1">${Object.entries(LENS).filter(([k]) => series || k !== 'series').map(([k, l]) => radio(k === len,two(...l),{v:k})).join('')}</div>`, foot:B('p',T('Next','Дальше'),kind + '-send').replace('<button','<button data-kindgo')}); };
add(TX,'text-new','New text: kind and length', () => newText());
add(TX,'text-new-dlg','New text: a dialogue is chosen', () => newText(0,'dlg'));
add(TX,'text-new-series','Together with the series (OPL-90)', () => newText(1,'dlg'));
const NAMEK = {text:T('Story','Рассказ'), dlg:T('Dialogue','Диалог')}, LENL = {short:T('short','короткий'), medium:T('medium','средний'), series:T('a series of a few parts','серия из нескольких частей')};
const m = (i, on) => `<mark class="${on===i?'on':''}" role="button" tabindex="0" data-word="${i}">${W[i][0]}</mark>`;
const story = on => `<p class="read" dir="auto">Pagi ini ${m(5,on)} gelap. Rina ${m(3,on)} bangun dan lupa membawa ${m(0,on)}. Ia ${m(2,on)} ke pasar dengan sepeda. Di jalan, ${m(1,on)} turun dan Rina ${m(6,on)}. Seorang nenek membuka ${m(4,on)} dan memanggilnya. “Masuk dulu,” kata nenek itu. Mereka minum teh sampai ${m(1,on)} berhenti.</p>`;
// [who, reply, its translation]. The translation has the same replies, so it stands inside its reply and the name is written once
const LINES = on => RTL ? [[0,'انظر إلى السماء! إنها مظلمة جدا.','Посмотри на небо! Совсем тёмное.'],[1,'لا بأس. تأخرت، يجب أن أخرج الآن.','Ничего. Я уже опаздываю, надо выходить.'],[0,'خذ مظلة معك!','Возьми с собой зонт!'],[1,'وأين المظلة؟','А где зонт?'],[0,'هناك، بجانب النافذة.','Там, у окна.']] : [
  [0,`Lihat ${m(5,on)}! Gelap sekali.`,'Посмотри на небо! Совсем тёмное.'],
  [1,`Tidak apa-apa. Aku sudah ${m(3,on)}, harus ${m(2,on)} sekarang.`,'Ничего. Я уже опаздываю, надо выходить.'],
  [0,`Bawa ${m(0,on)}! Nanti kamu ${m(6,on)}.`,'Возьми зонт! А то попадёшь под дождь.'],
  [1,`Di mana ${m(0,on)} itu?`,'А где зонт?'],
  [0,`Di sana, di dekat ${m(4,on)}.`,'Там, у окна.'],
  [1,`Tapi ${m(0,on)} ini kecil dan merah muda!`,'Но этот зонт маленький и розовый!'],
  [0,`${m(1,on).replace(/>(.)/, (_, c) => '>' + c.toUpperCase())} tidak peduli warnanya.`,'Дождю всё равно, какого он цвета.']];
// a drop of ink marks the person. Two colours and two shapes; the name is always written
const inkDrop = i => `<svg class="drop d${i+1}" viewBox="0 0 24 24" aria-hidden="true">${i ? '<circle cx="10" cy="14.5" r="7.5"/><circle cx="19" cy="5.5" r="3.4"/>' : '<path d="M12 2c4 5 8 8 8 13a8 7.5 0 0 1-16 0c0-5 4-8 8-13z"/>'}</svg>`;
let TRON = 0; // the translation is open
const dialogue = o => `<ul class="dlg" role="list">${(o.long ? [...LINES().slice(0,6),...LINES().slice(0,6),...LINES()] : LINES(o.on)).map(([i, s, tr]) => `<li class="rep r${i+1}"><p class="who">${inkDrop(i)}<b dir="auto">${NM[i]}</b></p><p class="read" dir="auto">${s}</p><p class="rtr"${TRON||o.tr?'':' hidden'}>${tr}</p></li>`).join('')}</ul>`;
const STORYTR = '<div class="gap6 rtr"><p>Этим утром небо тёмное. Рина проспала и забыла взять зонт. Она отправилась на рынок на велосипеде. По дороге пошёл дождь, и Рина промокла. Бабушка открыла окно и позвала её. «Зайди сначала», — сказала она. Они пили чай, пока дождь не закончился.</p></div>';
const SPK = `<span class="spk" role="img" aria-label="${T('the Read aloud button','кнопку «Прочитать вслух»')}">${I('say')}</span>`;
// the card above the buttons: the recording is being made, or why the phone reads instead of Google
const card0 = (cls, s) => `<div class="pl ${cls}">${s}</div>`; // role=status is on the words, so the buttons are not read out
const waitCard = (k, nosys) => card0('', `<div role="status"><div class="plh"><span class="wd" aria-hidden="true">${inkDrop(0)}${k==="dlg"?inkDrop(1):''}</span><span class="hl g">${T('Preparing the recording','Готовим запись')}</span></div><p class="sub">${T('You can read meanwhile, or leave: the recording will be saved when it is ready.','Текст пока можно читать. Можно и уйти: готовая запись сохранится.')}</p></div><div class="row2">${nosys?'':B('s',T('Use the phone’s voice','Голосом телефона'),k+'-phone')}${B('s',T('Cancel','Отмена'),k+'-on')}</div>`);
const PHONE_ = T('The phone’s voice is reading.','Читает голос телефона.'), AGAIN_ = T(`Press ${SPK} again.`,`Нажмите ${SPK} ещё раз.`);
// [what happened, with the phone's voice, without it, a way to the settings]
const WHYT = {
  net:[T('No internet.','Нет сети.'), PHONE_, T(`Connect and press ${SPK} again.`,`Подключитесь и нажмите ${SPK} ещё раз.`)],
  limit:[T('Google limit reached.','Лимит Google исчерпан.'), PHONE_+' '+T('You can try Google again after 2:35 PM.','Голос Google можно попробовать снова после 14:35.'), T(`Press ${SPK} again after 2:35 PM.`,`Нажмите ${SPK} ещё раз после 14:35.`)],
  key:[T('Google rejected the voice key.','Google не принял ключ голоса.'), PHONE_, '', 1],
  model:[T('This voice model doesn’t work.','Модель голоса не подошла.'), PHONE_, '', 1],
  none:[T('Google did not answer.','Google не ответил.'), PHONE_, AGAIN_],
  cut:[T('The recording arrived incomplete.','Запись пришла не целиком.'), PHONE_, AGAIN_],
  space:[T('No space on the phone.','На телефоне нет места.'), T('Google is reading now, but the recording won’t be saved.','Сейчас читает Google, но запись не сохранится.'), '']
};
const whyCard = (why, nosys) => { const [a, sys, no, set] = WHYT[why]; return card0('why', `<div class="plh">${I('warn')}<p class="g" role="status"><b>${a}</b> ${nosys?no:sys}</p><button class="ib" data-hush aria-label="${T('Hide the message','Скрыть сообщение')}">${I('x')}</button></div>${set?B('q',T('Open voice settings','Открыть настройки голоса'),'voice-texts-fail-'+why):''}`); };
const wordSheet = (w, to) => `<div class="ov" style="background:none"><div class="sheet" role="dialog" aria-modal="true" aria-label="${w[0]}"><div class="row2" style="align-items:center;flex-wrap:nowrap"><p class="wl" style="flex:1;min-width:0" dir="auto">${w[0]}</p>${SAY(w[0])}${IB('x',T('Close','Закрыть'),to).replace('<button','<button data-shut')}</div>${TR(w[1])}</div></div>`;
// st: '' | play | wait. say: where the speaker leads; none = nothing can read it. rec: this press sends the text
const READT = T('Read aloud','Прочитать вслух');
const read = (k, o = {}) => page({work:1, left:back(T('Texts','Тексты'),o.saved?'lesson-texts':k+'-leave'), over:o.over,
  right:o.st === 'play' ? nb(T('Stop','Стоп'),o.stop||k+'-on',1) : o.st === 'wait' ? `<button class="ib busy" aria-busy="true" aria-label="${T('Preparing the recording','Готовим запись')}">${I('say')}</button>` : o.say ? IB('say',READT,o.say) : '',
  body:`<div class="tx" data-text="${k}"${o.st === 'play' ? ` data-read="${o.google?'google':'phone'}" data-end="${o.stop||k+'-on'}"` : ''}><h1 class="wl" dir="auto">${RTL ? 'المظلة بجانب النافذة' : TITLE}</h1><p class="sub">${NAMEK[k]}, ${k === 'dlg' ? T('7 of 17 words used','использовано 7 из 17 слов') : T('12 of 17 words used','использовано 12 из 17 слов')}</p>${o.hint?`<p class="sub hint">${I('say')}<span>${T('Save it, and the Google voice will read it.','Сохраните текст, и его прочитает голос Google.')}</span></p>`:''}</div>${k === 'dlg' ? dialogue(o) : story(o.on) + (TRON||o.tr ? STORYTR : STORYTR.replace('<div','<div hidden'))}`,
  foot:(o.card||'') + (o.saved?`<div class="row2">${trB(o)}${B('d',T('Delete','Удалить'),k+'-delete')}</div>`:B('p',T('Save to lesson','Сохранить в параграф'),k)+`<div class="row2">${trB(o)}${B('s',T('Rewrite','Заново'),k+'-send')}</div>`)});
const TRL = [T('Translation','Перевод'), T('Hide translation','Скрыть перевод')];
const trB = o => `<button class="btn s" data-tr aria-expanded="${!!(TRON||o.tr)}">${TRL[TRON||o.tr?1:0]}</button>`;
// Consent: design document, section 5, the last list. The buttons come after the text on purpose
const askTexts = (ok, no, bk, nosys, rec) => page({work:1, left:back(...bk), title:T('Voice for texts','Голос для текстов'), body:`<p class="lead">${T(`When you press ${SPK} on a text, the whole text will go to Google, without asking each time.`,`Когда вы нажмёте ${SPK} у текста, он целиком уйдёт в Google, без отдельного вопроса.`)}</p><p class="gap2">${T('Google already reads words for you. We ask about texts separately, once.','Слова Google вам уже читает. О текстах спрашиваем отдельно, один раз.')}</p>
  ${io('ok',T('What is sent','Что уходит'),[T('One saved text, all of it','Один сохранённый текст, целиком'),T('For a dialogue, also who says what','В диалоге ещё и кто что говорит'),T('The language: Bahasa Indonesia','Язык: Bahasa Indonesia'),T('An instruction to read it aloud','Инструкция, как его прочитать')])}
  ${io('x',T('What is not sent','Что не уходит'),[T('The translation and the list of words','Перевод и список слов'),T('The names of the text and the lesson','Названия текста и параграфа'),T('Your progress','Ваш прогресс')])}
  <p class="gap">${T('The recording stays on the phone. A text that has one is not sent again. You can turn texts on or off in the voice settings; words will still be read by Google.','Запись хранится на телефоне. Текст с записью второй раз не уходит. Чтение текстов можно включить или выключить в настройках голоса, слова продолжит читать Google.')}</p>
  <div class="gap">${note('w0','warn',GTERMS)}</div><div class="end">${B('p',T('Turn on','Включить'),ok).replace('<button',rec?`<button data-rec="${rec}"`:'<button')}${nosys?B('q',T('Cancel','Отмена'),no):`<div class="gap2">${B('s',T('Use the phone’s voice','Голосом телефона'),no)}</div>`}</div>`});
const sendText = k => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${T('17 words with translations','17 слов с переводом')}</h2><div class="grp">${W.slice(0,5).map(w=>`<div class="li" style="min-height:44px;padding:8px 0"><span class="g w">${w[0]}</span><span class="v">${w[1].RU}</span></div>`).join('')}</div>${B('q',T('Show all 17','Показать все 17'))}<h2 style="margin-top:8px">${T('Kind and length','Вид и длина')}</h2><p>${NAMEK[k]}, ${LENL[LEN]}</p><h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский</p>`), foot:sendFoot(k+'-writing','lesson-texts')});
for (const k of ['text','dlg']) {
  const g = k === 'dlg' ? DG : TX, d = k === 'dlg', saved = o => read(k, {saved:1, say:k+'-play', ...o}), is = d ? 'dialogue' : 'story';
  add(g,k+'-send','What will be sent', () => sendText(k));
  add(g,k+'-writing','Writing', () => page({body:empty(d?T('Writing a dialogue','Пишем диалог'):T('Writing a story','Пишем рассказ'),T('This can take a minute.','Это может занять минуту.')).replace(/<\/div>$/, `${waitBar(T('Writing','Пишем'),'gap6')}</div>`), foot:B('q',T('Cancel','Отмена'),'lesson-texts')}));
  add(g,k+'-draft',`New ${is}, not saved: the phone reads it`, () => read(k,{say:k+'-draft-play'}));
  add(g,k+'-draft-play','Not saved, the phone is reading', () => read(k,{st:'play',stop:k+'-draft'}));
  add(g,k,`Saved ${is}, texts are not decided yet`, () => saved({say:k+'-ask'}));
  add(g,k+'-translation','Translation', () => saved({say:k+'-ask',tr:1}));
  add(g,k+'-word','Tap on a word', () => saved({say:k+'-ask',on:0,over:wordSheet(W[0],k)}));
  add(g,k+'-leave','Leaving a text that is not saved', () => read(k,{say:k+'-draft-play',over:leave(d?T('Save the dialogue?','Сохранить диалог?'):T('Save the text?','Сохранить текст?'),T('If you don’t, it will be lost.','Иначе он пропадёт.'),SAVE,DROP,T('Keep reading','Продолжить чтение'),'lesson-texts',k+'-draft')}));
  add(g,k+'-delete','Delete a text', () => saved({over:alert_(d?T('Delete this dialogue?','Удалить диалог?'):T('Delete this text?','Удалить текст?'),T('Its recording will be deleted too. The words of the lesson will stay.','Запись тоже удалится. Слова параграфа останутся.'),B('d',T('Delete','Удалить'),'lesson-texts')+B('q',T('Cancel','Отмена'),k))}));
  const r = RDG + (d ? '' : ', a story');
  add(r,k+'-ask','The first press: consent for texts', () => askTexts(k+'-wait', k+'-phone', [d?NAMEK.dlg:T('Text','Текст'),k], 0, k));
  add(r,k+'-wait','Preparing the recording', () => saved({st:'wait',card:waitCard(k)}));
  add(r,k+'-play','The recording is playing', () => saved({st:'play',google:1}));
  add(r,k+'-on','There is a recording: plays at once, offline', () => saved());
  add(r,k+'-phone','The phone reads it: chosen by the user', () => saved({st:'play'}));
  for (const why of d ? Object.keys(WHYT) : ['net']) add(r,`${k}-fail-${why}`,`Failure, the phone reads: ${why}`, () => saved({st:'play',google:why==='space',card:whyCard(why)}));
  if (!d) continue;
  add(r,'dlg-draft-on','Not saved, Google reads texts: a hint to save', () => read(k,{say:'dlg-draft-play',hint:1}));
  add(r,'dlg-ask-nosys','Consent, no voice on the phone', () => askTexts('dlg-wait-nosys','dlg-nosys',[NAMEK.dlg,'dlg-nosys'],1));
  add(r,'dlg-nosys','No voice on the phone, texts are not decided yet', () => saved({say:'dlg-ask-nosys'}));
  add(r,'dlg-wait-nosys','Making the recording, no voice on the phone', () => saved({st:'wait',card:waitCard(k,1)}));
  for (const why of Object.keys(WHYT).filter(w => w !== 'space')) add(r,`dlg-fail-${why}-nosys`,`Failure, no voice on the phone: ${why}`, () => saved({say:'dlg-wait-nosys',card:whyCard(why,1)}));
}
add(DG,'dlg-err','The AI mixed up who is speaking', () => fail(T('The dialogue didn’t work out','Диалог не получился'),T('The answer doesn’t make clear who is speaking. Ask the AI to write it again.','Из ответа ИИ не понять, кто говорит. Попросите написать диалог ещё раз.'),B('p',T('Try again','Повторить'),'dlg-writing')+B('q',T('Write a story instead','Написать рассказ'),'text-send'),1));
add(TX,'text-err-limit','Provider limit', () => fail(LIM,OTHER,B('p',T('Try again','Повторить'),'text-writing')+B('q',CHOOSE,'model-fix-text'),1));
add(TX,'text-err-model','The model does not work: texts', () => fail(UNFIT,T(`${id_(OLD)} can’t write this text or is no longer available. Choose another one.`,`${id_(OLD)} не может написать этот текст или больше не работает. Выберите другую.`),B('p',CHOOSE,'model-fix-text'),1));

/* ---------- Words in sentences and a series of texts (OPL-90). Lesson 5 has just been saved ---------- */
const SQ = 'Words in sentences', SR = 'A series of texts', L5 = T('Lesson 5. A day off','Урок 5. Выходной'), N5 = 46, N5IN = 41;
const W5 = [['kucing',{RU:'кошка',EN:'cat'}],['atap',{RU:'крыша',EN:'roof'}],['tangga',{RU:'лестница',EN:'ladder'}],['memanggil',{RU:'звать',EN:'to call'}],['bersembunyi',{RU:'прятаться',EN:'to hide'}],['tetangga',{RU:'сосед',EN:'neighbour'}],['jatuh',{RU:'упасть',EN:'to fall'}],['berani',{RU:'смелый',EN:'brave'}],['ember',{RU:'ведро',EN:'bucket'}],['akhirnya',{RU:'наконец',EN:'at last'}],['lapar',{RU:'голодный',EN:'hungry'}]];
const [KUCING,ATAP,TANGGA,PANGGIL,SEMBUNYI,TETANGGA,JATUH,BERANI,EMBER,AKHIRNYA,LAPAR] = W5.keys();
// [title, words of the lesson in it, sentences, their translation]. {n} is a word of the lesson, {n^} the same with a capital letter
const PARTS = [
  ['Kucing di atas atap', 12, 'Hari ini hari Minggu. Rina mendengar suara kecil dari luar. Seekor {0} duduk di atas {1} dan tidak bisa turun. Rina {3} {0} itu, tetapi ia hanya mengeong.', 'Сегодня воскресенье. Рина слышит тихий голос снаружи. Кошка сидит на крыше и не может спуститься. Рина зовёт её, но та только мяукает.'],
  [`Tangga yang pendek`, 14, 'Rina pergi ke rumah {5}. “Pak, boleh saya pinjam {2}?” Pak Budi membawa {2}, tetapi {2} itu terlalu pendek. {0^} itu {4} di balik antena.', 'Рина идёт к соседу. «Можно одолжить у вас лестницу?» Пак Буди приносит лестницу, но она слишком короткая. Кошка прячется за антенной.'],
  ['Ikan di dalam ember', 11, 'Pak Budi punya ide. Ia mengikat {8} dengan tali dan menaruh ikan di dalamnya. {0^} yang {10} itu mencium bau ikan. Pelan-pelan ia masuk ke dalam {8}.', 'У Пака Буди есть идея. Он привязывает к ведру верёвку и кладёт в него рыбу. Голодная кошка чует запах рыбы. Потихоньку она залезает в ведро.'],
  ['Teman baru', 13, 'Mereka menurunkan {8} dengan hati-hati supaya tidak {6}. “Kamu {7} sekali,” kata Rina. {9^} {0} itu tidur di pangkuannya. Sekarang ia tinggal bersama Rina.', 'Они осторожно опускают ведро, чтобы оно не упало. «Какая ты смелая», — говорит Рина. Наконец кошка засыпает у неё на коленях. Теперь она живёт с Риной.']];
const DPARTS = [
  ['Kucing di atas atap', 9, [[0,'Budi, ada {0} di atas {1}!','Буди, на крыше кошка!'],[1,'Jangan {3} dia terus, nanti ia takut.','Не зови её всё время, она испугается.']]],
  ['Tangga yang pendek', 10, [[1,'Aku punya {2}.','У меня есть лестница.'],[0,'{2^} itu terlalu pendek. Lihat, {0} itu {4}!','Она слишком короткая. Смотри, кошка прячется!']]],
  ['Ikan di dalam ember', 8, [[0,'Dia pasti {10}.','Она наверняка голодная.'],[1,'Taruh ikan di dalam {8}!','Положи рыбу в ведро!']]],
  ['Teman baru', 9, [[1,'Hati-hati, jangan sampai {6}!','Осторожно, чтобы она не упала!'],[0,'{9^}! {0^} ini {7} sekali.','Наконец-то! Какая смелая кошка.']]]];
const cap1 = s => s[0].toUpperCase() + s.slice(1);
const marks5 = s => s.replace(/\{(\d+)(\^?)\}/g, (_, i, c) => `<mark role="button" tabindex="0" data-word="${i}">${c ? cap1(W5[i][0]) : W5[i][0]}</mark>`);
const plain5 = s => s.replace(/\{(\d+)(\^?)\}/g, (_, i, c) => c ? cap1(W5[i][0]) : W5[i][0]);
const partOf = (i, n) => T(`part ${i + 1} of ${n}`,`часть ${i + 1} из ${n}`), Part = (i, n) => cap1(partOf(i, n));
// the number of a part stands in a drop of ink, in the result and in the list
const numDrop = i => `<span class="nd" aria-hidden="true"><svg viewBox="0 0 34 38"><path d="M16 1c4 7 15 11 15 22a14 13.5 0 0 1-28 1C2 14 12 9 16 1z"/></svg><b>${i + 1}</b></span>`;
const partBody = (k, p) => k === 'dlg' ? `<ul class="dlg" role="list">${p[2].map(([i, s, tr]) => `<li class="rep r${i+1}"><p class="who">${inkDrop(i)}<b dir="auto">${NM[i]}</b></p><p class="read" dir="auto">${marks5(s)}</p><p class="rtr"${TRON?'':' hidden'}>${tr}</p></li>`).join('')}</ul>` : `<p class="read" dir="auto">${marks5(p[2])}</p><p class="rtr ptr"${TRON?'':' hidden'}>${p[3]}</p>`;
const say5 = (k, ps) => IB('say',READT).replace('<button', `<button data-say="${esc(ps.map(p => k === 'dlg' ? p[2].map(l => plain5(l[1])).join(' ') : plain5(p[2])).join(' '))}"`);
const used = (n, all = N5) => T(`${n} of ${all} words used`,`использовано ${n} из ${all} слов`), ofWords = n => T(`${n} of ${N5} words`,`${n} из ${N5} слов`);
const partsN = n => T(`${n} parts`,`${n} ${plural(n,'часть','части','частей')}`);
// the result: every part in order, the translation of each part right under it
const serDraft = (id, k, n = 4, over) => { const ps = (k === 'dlg' ? DPARTS : PARTS).slice(0, n); return page({work:1, over, left:back(T('Texts','Тексты'),(k === 'dlg' ? 'serd' : 'ser') + '-leave'), right:say5(k, ps),
  body:`<div class="tx" data-text="${id}" data-w5><h1 class="t">${T('A series','Серия')}: ${partsN(n)}</h1><p class="sub">${NAMEK[k]}, ${used(k === 'dlg' ? 34 : n < 4 ? 33 : N5IN)}</p></div>${ps.map((p, i) => `<section class="part" data-w5 aria-label="${Part(i, n)}"><h2>${numDrop(i)}<span class="vh">${Part(i, n)}. </span><span dir="auto">${p[0]}</span></h2>${partBody(k, p)}</section>`).join('')}`,
  foot:B('p',T('Save all parts','Сохранить все части'),k === 'dlg' ? 'serd-texts' : 'ser-texts') + `<div class="row2">${trB({})}${B('s',T('Rewrite','Заново'),k === 'dlg' ? 'serd-again-send' : 'ser-again-send')}</div>`}); };
// one saved part is an ordinary text; it only knows its number and leads to the next part that is still there
const serPart = (i, over) => page({work:1, over, left:back(T('Texts','Тексты'),'ser-texts'), right:say5('text',[PARTS[i]]),
  body:`<div data-w5><div class="tx" data-text="ser-${i + 1}"><h1 class="wl" dir="auto">${PARTS[i][0]}</h1><p class="sub">${NAMEK.text}, ${partOf(i, 4)}<br>${cap1(used(PARTS[i][1]))}</p></div>${partBody('text', PARTS[i])}</div>${i < 3 ? `<div class="gap6"><button class="les nextp" data-go="ser-${i + 2}">${numDrop(i + 1)}<span class="g"><span class="sub">${T('Next','Дальше')}: ${partOf(i + 1, 4)}</span><br><span class="w" dir="auto">${PARTS[i + 1][0]}</span></span>${I('r')}</button></div>` : ''}`,
  foot:`<div class="row2">${trB({})}${B('d',T('Delete','Удалить'),i === 1 ? 'ser-delete' : 'ser-texts')}</div>`});
const lesson5 = (tab, n, card_, list) => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L3 === L30 ? L5 : L3,
  body:`<div class="row2">${B('p',T('Review 20','Повторять 20'),'sen-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${card_ ? `<div class="gap">${card_}</div>` : ''}<div class="seg gap" role="tablist"><button role="tab" aria-selected="${!tab}" class="${tab?'':'on'}"${go(n ? 'ser-words' : 'l5')}>${T('Words','Слова')} · ${N5}</button><button role="tab" aria-selected="${!!tab}" class="${tab?'on':''}"${go(n ? 'ser-texts' : 'l5-texts')}>${T('Texts','Тексты')} · ${n}</button></div><div class="gap2">${list || (L3 === L30 ? W5 : W).map(w => wcard(w)).join('')}</div>`});
// the offer. It stands once above both tabs; "Not now" removes it from this lesson for good
const PICS = `<svg class="pic pics" viewBox="0 0 120 64" aria-hidden="true"><path class="d1" d="M15 7C34 2 86 2 104 7c6 11 6 38 1 48-20 6-70 6-90 0C9 44 9 18 15 7z"/><path class="ln" d="M26 20h20M88 20h6M26 34h42M26 47h26"/><path class="d3" d="M56 14c7-4 17-4 23-1 3 4 2 10-1 13-7 2-15 2-22 0-3-4-3-9 0-12z"/></svg>`;
const offer = old => `<section class="les off5" aria-labelledby="of0"><div class="ofh">${PICS}<p class="t" id="of0">${T('Words in sentences','Слова в предложениях')}</p></div><p>${old ? T('Review can show words inside sentences from your texts. The texts you already have don’t work for this, so you need a new one.','В повторении слова могут стоять внутри предложений из ваших текстов. Прежние тексты не подходят, нужен новый.') : T('Review can show words inside sentences. To get them, the AI writes short texts with words from this lesson.','В повторении слова могут стоять внутри предложений. Для этого ИИ напишет короткие тексты со словами параграфа.')}</p><div class="row2">${B('s',T('Create texts','Создать тексты'),'ser-new')}${B('q',T('Not now','Не сейчас'),old ? 'lesson-texts' : 'l5-later')}</div></section>`;
const textCard = (i, k = 'text') => { const p = (k === 'dlg' ? DPARTS : PARTS)[i]; return `<button class="les"${go(k === 'dlg' ? 'serd-draft' : `ser-${i + 1}`)}>${numDrop(i)}<span class="g"><span class="w" dir="auto">${L3 === L30 ? p[0] : TITLE}</span><br><span class="sub">${NAMEK[k]}, ${partOf(i, 4)}<br>${ofWords(p[1])}</span></span>${I('r')}</button>`; };
const serList = (l, k) => `<div class="serg" role="group" aria-label="${T('A series','Серия')}">${l.map(i => textCard(i, k)).join('')}</div>`;
const newTextB = to => B('q',T('New text','Новый текст'),to,'plus');
const oldText = () => `<span class="w">${TITLE}</span><br><span class="sub">${T('Story, short, 12 of 17 words','Рассказ, короткий, 12 из 17 слов')}</span>`;
add(SR,'l5','The lesson has just been saved: an offer to create texts', () => lesson5(0,0,offer()));
add(SR,'l5-texts','The same offer above the Texts tab', () => lesson5(1,0,offer(),newTextB('ser-new')));
add(SR,'l5-later','After “Not now”: the offer never comes back', () => lesson5(0,0,''));
add(SR,'l5-old','Only texts saved before: a new one is needed', () => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div><div class="gap">${offer(1)}</div>${seg(1)}<div class="gap2">${card(oldText(),{to:'text'})}${L3 === L30 ? card(`<span class="w">Hujan di pasar</span><br><span class="sub">${T('Story, medium, 14 of 17 words','Рассказ, средний, 14 из 17 слов')}</span>`,{to:'text'}) : ''}</div>${newTextB('ser-new')}`}));
add(SR,'l5-both','Together with the audio of the lesson', () => lesson5(0,0,offer() + `<div class="gap2">${dlIdle(7,N5)}</div>`));
LENS.series[1] = T('4 short parts that share a plot','4 короткие части с общим сюжетом'); // the app knows the number before sending
add(SR,'ser-new','New text: the series is chosen beforehand', () => newText(1,'text').replace('data-go="text-send"','data-go="ser-send"').replace('data-go="lesson-texts"','data-go="l5"'));
add(SR,'ser-new-more','The lesson already has texts: the series is there, but not chosen', () => newText(1,'text','short').replace('data-go="lesson-texts"','data-go="ser-texts"'));
for (const [id, k, from = 'l5', of = id.replace('-again','')] of [['ser','text'],['serd','dlg'],['ser-again','text','ser-draft'],['serd-again','dlg','serd-draft']]) {
  const d = (k === 'dlg' ? ', a dialogue' : '') + (of !== id ? ', Rewrite: Cancel leads back to the draft' : '');
  add(SR,id+'-send','What will be sent'+d, () => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${T(`${N5} words with translations`,`${N5} слов с переводом`)}</h2><div class="grp">${W5.slice(0,5).map(w=>`<div class="li" style="min-height:44px;padding:8px 0"><span class="g w">${w[0]}</span><span class="v">${w[1].RU}</span></div>`).join('')}</div>${B('q',T(`Show all ${N5}`,`Показать все ${N5}`))}<h2 style="margin-top:8px">${T('Kind and length','Вид и длина')}</h2><p>${NAMEK[k]}, ${T('a series of 4 parts','серия из 4 частей')}</p><p class="sub">${T('One request, all parts come together.','Один запрос, все части придут вместе.')}</p><h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский</p>`), foot:sendFoot(id+'-writing',from)}));
  add(SR,id+'-writing','Writing'+d, () => page({body:empty(T('Writing a series','Пишем серию'),T('4 parts. This can take a minute.','4 части. Это может занять минуту.')).replace(/<\/div>$/, `${waitBar(T('Writing','Пишем'),'gap6')}</div>`), foot:B('q',T('Cancel','Отмена'),from)}));
  if (of !== id) continue;
  add(SR,id+'-draft','All parts in one result'+d, () => serDraft(id+'-draft', k));
  add(SR,id+'-leave','Leaving a series that is not saved'+d, () => serDraft(id+'-draft', k, 4, leave(T('Save the series?','Сохранить серию?'),T('If you don’t, all 4 parts will be lost.','Иначе пропадут все 4 части.'),SAVE,DROP,T('Keep reading','Продолжить чтение'),'l5',id+'-draft').replace('data-go="l5"',`data-go="${id}-texts"`)));
}
add(SR,'ser-less','The AI has returned three parts instead of four', () => serDraft('ser-less','text',3));
add(SR,'ser-err','A sentence has no translation: nothing to save', () => fail(T('The text didn’t work out','Текст не получился'),T('The AI’s answer is incomplete. Ask it to write the text again.','Ответ ИИ пришёл не целиком. Попросите написать текст ещё раз.'),B('p',T('Try again','Повторить'),'ser-writing'),1));
add(SR,'ser-texts','Saved: four parts in the list', () => lesson5(1,4,'',serList([0,1,2,3]) + newTextB('ser-new-more')));
add(SR,'serd-texts','Saved: a dialogue', () => lesson5(1,4,'',serList([0,1,2,3],'dlg') + newTextB('ser-new-more')));
add(SR,'ser-texts-3','Part 2 is deleted, the numbers stay; one more text', () => lesson5(1,4,'',serList([0,2,3]) + card(`<span class="w">Pagi di pasar</span><br><span class="sub">${T('Story, short, 9 of 46 words','Рассказ, короткий, 9 из 46 слов')}</span>`,{to:'text'}) + newTextB('ser-new-more')));
add(SR,'ser-words','The lesson has texts: no offer', () => lesson5(0,4,''));
PARTS.forEach((_, i) => add(SR,`ser-${i + 1}`,`A saved part: ${i + 1} of 4`, () => serPart(i)));
add(SR,'ser-delete','Delete one part', () => serPart(1, alert_(T('Delete part 2?','Удалить часть 2?'),T('Its sentences will leave your review. The other parts and the words of the lesson will stay.','Её предложений в повторении больше не будет. Остальные части и слова параграфа останутся.'),B('d',T('Delete','Удалить'),'ser-texts-3')+B('q',T('Cancel','Отмена'),'ser-2'))));

/* questions. t: '#' stands for the word; tr: the translation saved with the sentence */
const HS = w => /\s/.test(w[0].trim()) ? T('What does the highlighted phrase mean?','Что значит выделенное выражение?') : T('What does the highlighted word mean?','Что значит выделенное слово?');
const HG = T('What’s missing?','Что пропущено?');
const SEN = {hide:{t:'Kucing itu # di balik antena.', tr:'Кошка прячется за антенной.'}, roof:{t:'Seekor kucing duduk di atas # dan tidak bisa turun.', tr:'Кошка сидит на крыше и не может спуститься.'}, bucket:{t:'Pelan-pelan ia masuk ke dalam #.', tr:'Потихоньку она залезает в ведро.'},
  twice:{t:'Pak Budi membawa #, tetapi # itu terlalu pendek.', tr:'Пак Буди приносит лестницу, но она слишком короткая.'}, long:{t:'Mereka menurunkan # dengan hati-hati supaya kucing yang lapar itu tidak jatuh lagi.', tr:'Они осторожно опускают ведро, чтобы эта голодная кошка снова не упала.'}};
const ask5 = (id, how, s, right, wrong, n, next, words = W5, count = 4) => { const w = words[right]; DIR[id] = {n, m:20, right, wrong, next, how, s, hint:how === 'gap' ? HG : HS(w), show:how === 'gap', opt:how === 'gap' ? x => x[0] : x => Object.values(x[1])[0]}; return r => withW(words, () => choice(id, r, count))(); };
const four = (g, id, name, f) => [['q','','the question'],['ok','good','correct'],['bad','bad','mistake'],['idk','idk','I don’t know']].forEach(([k, r, n]) => add(g, `${id}-${k}`, `${name}: ${n}`, () => f(r)));
four(SQ,'sen','Recognize', ask5('sen','word',SEN.hide,SEMBUNYI,[PANGGIL,JATUH,BERANI],1,'gap-q'));
four(SQ,'gap','Recall with options', ask5('gap','gap',SEN.roof,ATAP,[EMBER,TANGGA,TETANGGA],2,'gtype-q'));
TY.gtype = {...TY.type, n:3, m:20, exit:'today-few', next:'sen2-q', s:SEN.bucket, w:W5[EMBER]};
for (const [k, r, n, typed] of [['q','','the question',''],['filled','','a word typed','embe'],['ok','good','correct','ember'],['typo','typo','a typo','embr'],['bad','bad','mistake','atap'],['idk','idk','I don’t know','']]) add(SQ, `gtype-${k}`, `Recall with typing: ${n}`, withW4(W5[EMBER], () => typing('gtype', r, typed)));
four(SQ,'sen2','The word stands there twice', ask5('sen2','word',SEN.twice,TANGGA,[ATAP,EMBER,TETANGGA],4,'gap2-q'));
four(SQ,'gap2','Two gaps', ask5('gap2','gap',SEN.twice,TANGGA,[ATAP,EMBER,TETANGGA],5,'plain-q'));
Object.assign(DIR, {plain:{...DIR.q, right:JATUH, wrong:[SEMBUNYI,PANGGIL,LAPAR], n:6, m:20, next:'today-half'}});
four(SQ,'plain','No sentence fits: the question as it is now', r => withW(W5, () => choice('plain', r))());
add(SQ,'sen-wait','Voice: waiting', withVO({w:() => W5[SEMBUNYI][0],st:'wait'}, () => withW(W5, () => choice('sen'))()));
add(SQ,'sen-silent','Voice: 🔊 pressed, nothing to play', withVO({w:() => W5[SEMBUNYI][0],st:'net'}, () => withW(W5, () => choice('sen'))()));
const NOTR = ask5('sennt','word',{...SEN.hide,tr:''},SEMBUNYI,[PANGGIL,JATUH,BERANI],1,'gap-q');
add(SQ,'sennt-ok','The language of the translation was deleted: a sentence without it', () => NOTR('good'));

/* the hardest data */
const SX = 'Edge data: sentences', E = {
  lim:[SEN.long, ['ember',W5[EMBER][1]], W5.slice(0,8)],
  w40:[{t:'Dia # kemarin.', tr:'Вчера он посетил водогрязеторфопарафинолечебницустроитель.'}, ['mempertanggungjawabkankeberlangsungannya',{RU:'водогрязеторфопарафинолечебницастроитель',EN:'counterinterdisciplinaryrepresentational'}], W5.slice(0,8)],
  p80:[{t:'Ada #.', tr:'Там стоит огромный зонт, который всегда ждёт у двери, чтобы его не забыли перед ливнем.'}, ['payung besar yang selalu berdiri di dekat pintu agar tidak lupa saat hujan turun',{RU:'огромный зонт, который всегда стоит у двери, чтобы не забыть перед летним ливнем',EN:'a big umbrella that always stands by the door so nobody forgets it when it rains',AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر',JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'}], W5.slice(0,8)],
  ar:[{t:'جلست القطة فوق # ولم تستطع النزول.', tr:'Кошка села на крышу и не смогла спуститься.'}, ['السطح',{RU:'крыша',EN:'roof'}], [['سلم',{RU:'лестница',EN:'ladder'}],['دلو',{RU:'ведро',EN:'bucket'}],['جار',{RU:'сосед',EN:'neighbour'}]]],
  ja:[{t:'猫が#の上にすわっていて、自分では下におりることができないので、女の子が呼んでいる。', tr:'Кошка сидит на крыше и сама не может спуститься, поэтому девочка её зовёт.'}, ['屋根',{RU:'крыша',EN:'roof'}], [['はしご',{RU:'лестница',EN:'ladder'}],['バケツ',{RU:'ведро',EN:'bucket'}],['となりの人',{RU:'сосед',EN:'neighbour'}]]]};
const ENAME = {lim:'The longest sentence', w40:'40-letter word', p80:'80-character phrase, 4 hint languages', ar:'Another script, right to left', ja:'Wide letters, no spaces'};
for (const [k, [s, w, others]] of Object.entries(E)) { const words = [w, ...others];
  four(SX,'e'+k+'s',ENAME[k]+', recognize', ask5('e'+k+'s','word',s,0,[1,2,3],9,`e${k}g-q`,words));
  four(SX,'e'+k+'g',ENAME[k]+', recall', ask5('e'+k+'g','gap',s,0,[1,2,3],10,`e${k}t-q`,words));
  TY[`e${k}t`] = {...TY.type, s, w, n:11, m:20, next:`e${k}s-q`};
  for (const [a, r] of [['q',''],['bad','bad']]) add(SX, `e${k}t-${a}`, `${ENAME[k]}, typing: ${r ? 'mistake' : 'the question'}`, withW4(w, () => typing(`e${k}t`, r, r ? 'atap' : '')));
}
const senLen = (s, w) => [...s.t.split('#').join(w)].reduce((n, c) => n + (/[\u1100-\u115f\u2e80-\ua4cf\uac00-\ud7a3\uf900-\ufaff\ufe30-\ufe6f\uff00-\uff60]/.test(c) ? 2 : 1), 0);
for (const [k, [s, w]] of Object.entries(E)) console.assert(senLen(s, w[0]) <= SENMAX, 'sentence over the limit', k, senLen(s, w[0]));

/* ---------- Settings ---------- */
const ST='Settings';
// o.calm: the switch, o.phone: the phone itself reduces motion, o.last: the last backup, o.voice: the chosen voice
const TONES = [['drops',T('Drops','Капли')],['notes',T('Notes','Нотки')]];
const own = () => sessionStorage.getItem('calm') === '1';
const settings = (over, o = {}) => page({work:1, nav:false, tab:2, over, large:T('Settings','Настройки'), body:`<div class="grp">${li(T('Learning','Изучаемый язык'),{v:'Bahasa Indonesia',to:'locked'})}${li(T('Translations','Языки перевода'),{v:'Русский, English',to:'hints'})}${li(T('App language','Язык приложения'),{v:T('System','Как в системе'),to:'settings'})}</div>
  <h2>${T('Review','Повторение')}</h2><div class="grp">${li(T('New cards per day','Новых карточек в день'),{v:20,to:'settings'})}</div>
  <h2>${T('AI and voice','ИИ и голос')}</h2><div class="grp">${li(T('Photos and texts','Фото и тексты'),{v:PROV,to:'ai'})}${li(T('Voice','Голос'),{v:o.voice||T('System','Системный'),to:o.voice?'voice-on':'voice'})}</div>
  <h2>${T('Sound and motion','Звук и движение')}</h2><div class="grp"${o.sounds != null ? ' data-spot' : ''}><button class="li" role="switch" aria-checked="${o.sounds ?? Sound.on}" data-sounds><span class="g">${two(T('Sounds','Звуки'),T('After answers and at the end of a session','После ответа и в конце занятия'))}</span><i class="sw"></i></button><div role="radiogroup" aria-label="${T('Which sound','Какой звук')}">${TONES.map(([id, n]) => `<button class="li" role="radio" aria-checked="${Sound.set === id}" data-tone="${id}"><span class="g">${n}</span>${I('ok','ti')}</button>`).join('')}</div></div><p class="foot gap2">${T('In silent mode there are no sounds, but words are still read aloud.','В беззвучном режиме звуков нет, а слова озвучиваются как обычно.')}</p>
  <div class="grp gap"${o.calm != null ? ' data-spot' : ''}><button class="li" role="switch" aria-checked="${o.calm ?? own()}" data-calm><span class="g">${two(T('Reduce motion','Уменьшить движение'),T('Simple animations, no reaction to tilt','Простые анимации, без реакции на наклон'))}</span><i class="sw"></i></button></div>${o.phone || !over && less.matches ? `<div class="gap2" data-phone-calm>${note('','calm',DEV(T('Motion is already reduced in iPhone Settings, so animations stay simple either way.','Движение уже уменьшено в Настройках iPhone. Анимации простые, даже если переключатель выключен.'),T('Animations are already off in the phone’s settings, so they stay simple either way.','Анимация уже отключена в настройках телефона. Она простая, даже если переключатель выключен.')))}</div>` : ''}
  <h2>${T('Backup','Резервная копия')}</h2><div class="grp">${li(T('Save a copy','Сохранить копию'),{ic:'up',to:'export'})}${li(T('Restore from a file','Восстановить из файла'),{ic:'down',to:'import'})}</div>${o.done ? `<div class="gap2" role="status">${note('g0','ok',T('Copy saved','Копия сохранена'))}</div>` : ''}<p class="foot gap2"${o.last ? ' data-spot' : ''}>${o.last || T('Last copy: December 20.','Последняя копия: 20 декабря.')}</p>`});
add(ST,'settings','Settings', () => settings());
add(ST,'locked','Learning language is locked', () => settings(alert_(T('This language can’t be changed yet','Сейчас этот язык нельзя сменить'),T('You already have lessons in Bahasa Indonesia. The language can only be changed while there are no lessons.','У вас есть параграфы на Bahasa Indonesia. Сменить язык можно, только пока параграфов нет.'),B('q',T('OK','Понятно'),'settings'))));
const hints = over => page({work:1, over, left:back(T('Settings','Настройки'),'settings'), large:T('Translations','Языки перевода'), body:`<div class="grp">${hintRows(true)}</div><p class="foot">${T('The first language is the main one. In a new language, translations start empty and are filled in by hand.','Первый язык — основной. У нового языка переводы пустые, их нужно заполнить вручную.')}</p>${B('q',T('Add a language','Добавить язык'),'hint-add','plus')}`});
add(ST,'hints','Hint languages', () => hints());
add(ST,'hint-add','Add a hint language', () => page({work:1, left:cancel('hints'), title:T('Add a language','Добавить язык'), body:langList()}));
add(ST,'hint-delete','Remove a hint language', () => hints(alert_(T('Remove English?','Удалить английский?'),T('All translations into English will be deleted.','Все переводы на английский удалятся.'),B('d',T('Remove','Удалить'),'hints')+B('q',T('Cancel','Отмена'),'hints'))));
const keyBtns = del => `<div class="gap">${B('s',T('Check key','Проверить ключ'))}${B('d',T('Delete key','Удалить ключ'),del)}</div>`;
const ai = (o = {}, over) => page({work:1, over, left:back(T('Settings','Настройки'),'settings'), large:T('AI for photos and texts','ИИ для фото и текстов'), body:keyForm(o)+(o.v?keyBtns('ai-delete'):'')+`<p class="foot gap">${KEEP}</p>`, foot:o.v?'':B('p',T('Check and save','Проверить и сохранить'),'ai')});
const MASK = '•••• 4f7Q', VMASK = '•••• 9kTe';
add(ST,'ai','AI key saved and checked', () => ai({v:MASK,ok:1}));
add(ST,'ai-empty','No key yet: Google is the default', () => ai());
add(ST,'ai-bad','AI key rejected', () => ai({v:MASK,err:T('Google rejected this key. Paste it again.','Google не принял ключ. Вставьте его ещё раз.')}));
add(ST,'ai-delete','Delete the AI key', () => ai({v:MASK,ok:1}, alert_(T('Delete this key?','Удалить этот ключ?'),T('Photos and texts will stop working until you add a new one. The voice key will stay.','Фото и тексты не будут работать, пока вы не добавите новый. Ключ голоса останется.'),B('d',T('Delete','Удалить'),'ai-empty')+B('q',T('Cancel','Отмена'),'ai'))));
add(ST,'ai-other','Another provider: no Google notice', () => ai({prov:'OpenAI',model:'gpt-6.2-sol',mto:'model-openai'}));
const opt = (on, a, b, to) => `<button class="opt ${on?'sel':''}" role="radio" aria-checked="${!!on}"${go(to)}><span class="g">${two(a,b)}</span>${on?I('ok','ti'):''}</button>`;
const ch = (on, a, b, to) => `<button class="li" role="radio" aria-checked="${!!on}"${go(to)}><span class="g">${two(a,b)}</span>${on?I('ok','ti'):''}</button>`;
add(ST,'ai-provider','Provider list, Google first', () => page({work:1, left:back(T('AI','ИИ'),'ai'), large:T('Provider','Провайдер'), body:`<div class="grp" role="radiogroup" aria-label="${T('Provider','Провайдер')}">${ch(1,'Google Gemini',T('A free key is enough','Хватит бесплатного ключа'),'ai')}${ch(0,'Anthropic',T('Needs an Anthropic key','Нужен ключ Anthropic'),'ai-other')}${ch(0,'OpenAI',T('Needs an OpenAI key','Нужен ключ OpenAI'),'ai-other')}</div>`}));
const steps_ = l => `<ol class="gap2">${l.map(s=>`<li>${s}</li>`).join('')}</ol>`;
add(ST,'free-key','Where to get a free key', () => page({work:1, left:back(T('Back','Назад'),'ai-empty'), large:T('A free Google key','Бесплатный ключ Google'), body:`<p>${T('It takes a couple of minutes, no bank card needed.','Это займёт пару минут, банковская карта не нужна.')}</p>${steps_([T('Open Google AI Studio and sign in with a Google account.','Откройте Google AI Studio и войдите в аккаунт Google.'),T('Go to <b>API keys</b> and press <b>Create API key</b>.','Перейдите в раздел <b>API keys</b> и нажмите <b>Create API key</b>.'),T('Copy the key, come back here and paste it.','Скопируйте ключ, вернитесь сюда и вставьте его.')])}<div class="gap">${note('w0','warn',FREE)}</div><p class="foot gap2">${T('Free use has a limit. If it runs out, wait and try again later.','У бесплатного тарифа есть лимит. Если он закончится, подождите и повторите позже.')}</p>`, foot:B('p',T('Open Google AI Studio','Открыть Google AI Studio'),'free-key','out')}));

/* ---------- Voice: the system one or Google Gemini with its own key ---------- */
const VC='Voice';
const LIMIT = T('Google counts the limit per project, not per key. A second key from the same project won’t raise it; you need a key from another project.','Лимит Google считается на проект, а не на ключ. Второй ключ из того же проекта его не увеличит, нужен ключ из другого проекта.');
const vfield = (v, err) => field(T('Google API key for the voice','Ключ API Google для голоса'),v,{ph:T('Paste the key','Вставьте ключ'),err});
// o.gem: Gemini is on, o.model: its model, o.key: a key is stored, o.fail: the last failure, o.nosys: the phone has no voice for the language
const voice = (o = {}, over) => page({work:1, over, left:back(T('Settings','Настройки'),'settings'), large:T('Voice','Голос'), body:`<div class="grp" role="radiogroup" aria-label="${T('Voice','Голос')}">${ch(!o.gem,T('System','Системный'),o.nosys?T('No Bahasa Indonesia voice on this phone','На телефоне нет голоса для Bahasa Indonesia'):T('Works offline and without a key','Работает без сети и без ключа'),o.gem?'voice-off':'voice')}${ch(o.gem,'Google Gemini',T('Sounds more natural. Needs a key and internet','Звучит естественнее. Нужны ключ и интернет'),o.key?'voice-on':'voice-key')}</div>
  ${o.nosys?B('q',T('How to install a voice','Как установить голос'),'no-voice'):''}${o.fail?`<div class="gap" role="status">${note('w0','warn',o.fail)}</div>`:''}${o.gem?`<div class="grp gap${o.fail?'2':''}">${li(T('Model','Модель'),{v:o.model||VMODEL,to:'vmodel',via:'vmodel-load'})}<button class="li" role="switch" aria-checked="${!!o.tx}"${go(o.tx?(o.nosys?'voice-nosys-on':'voice-on'):(o.nosys?'voice-texts-ask-nosys':'voice-texts-ask'))}><span class="g">${two(T('Read texts','Читать тексты'),o.tx?T(`A text goes to Google only when you press ${SPK} on it`,`Текст уходит в Google, только когда вы нажмёте у него ${SPK}`):o.nosys?T('Texts have no voice now: there is none on this phone','Сейчас тексты нечем озвучить: на телефоне нет голоса'):T('Texts are read by the system voice now','Сейчас тексты читает системный голос'))}</span><i class="sw"></i></button></div>`:''}<p class="foot gap${o.gem?'2':''}">${o.gem?T('Words go to Google one at a time, when you listen to them. All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Слова уходят в Google по одному, когда вы их слушаете. Все слова параграфа без записи — только когда вы нажмёте «Скачать озвучку» и подтвердите это.'):o.nosys?T('The phone has nothing to read words and texts with. Google Gemini can do it.','Телефону нечем читать слова и тексты. Это может делать Google Gemini.'):T('The system voice reads both words and texts.','Системный голос читает и слова, и тексты.')}${o.key&&!o.gem?' '+T('The recordings Gemini has made are kept and will be used if you turn it on again.','Готовые записи Gemini сохранены и пригодятся, если включить его снова.'):''}</p>
  ${o.key?`<h2>${T('Key for the voice','Ключ для голоса')}</h2>${vfield(VMASK,o.err)}${o.ok?`<div class="gap2">${note('g0','ok',T('The key works','Ключ работает'))}</div>`:''}${keyBtns(o.nosys?'voice-delete-nosys':o.tx?'voice-texts-delete':'voice-delete')}<p class="foot gap">${LIMIT}</p><p class="foot gap2">${KEEP}</p>`:''}`});
add(VC,'voice','System voice, the default', () => voice());
add(VC,'voice-nosys','The phone has no voice for the language', () => voice({nosys:1}));
const vkey = (v, err) => page({work:1, left:back(T('Voice','Голос'),'voice'), large:T('A key for the voice','Ключ для голоса'), body:`<p>${T('The voice has its own key. The key for photos and texts is not used here, but you can paste the same one.','У голоса свой ключ. Ключ для фото и текстов здесь не используется, но вставить можно и тот же самый.')}</p>${vfield(v,err)}<div class="grp gap2">${freeKey}</div><p class="foot gap">${LIMIT}</p><p class="foot gap2">${KEEP}</p>`, foot:B('p',T('Check and continue','Проверить и продолжить'),'voice-consent')});
add(VC,'voice-key','Turning on, step 1: the key', () => vkey(''));
add(VC,'voice-key-bad','Step 1: the key is rejected', () => vkey(VMASK,T('Google rejected this key. Paste it again.','Google не принял ключ. Вставьте его ещё раз.')));
add(VC,'voice-key-offline','Step 1: no internet', () => vkey(VMASK,T('No internet, the key is not checked. Try again later.','Нет сети, ключ не проверен. Повторите позже.')));
const GTERMS = T('Google processes the data under its own terms. On the free plan, it may use the data for its own products.','Google обрабатывает данные по своим условиям, а на бесплатном тарифе может использовать их для своих продуктов.');
const io = (ic, t, l) => `<h2>${t}</h2><ul class="io ${ic}">${l.map(x=>`<li>${I(ic)}<span>${x}</span></li>`).join('')}</ul>`;
// Consent: design document, section 5. Every line below is one line of its list
add(VC,'voice-consent','Turning on, step 2: consent', () => page({work:1, title:T('Google Gemini voice','Голос Google Gemini'), body:`<p class="lead">${T('The words you listen to will go to Google one at a time, without asking each time.','Слова, которые вы слушаете, будут уходить в Google по одному, без отдельного вопроса.')}</p><p class="gap2">${T('All words of a lesson without a recording go only when you press “Download audio” and confirm it.','Все слова параграфа без записи уйдут, только если вы сами нажмёте «Скачать озвучку» и подтвердите это.')}</p>
  ${io('ok',T('What is sent','Что уходит'),[T(`One word or phrase: <b dir="auto">${W[0][0]}</b>`,`Одно слово или выражение: <b dir="auto">${W[0][0]}</b>`),T('The language: Bahasa Indonesia','Язык: Bahasa Indonesia'),T('An instruction to read it aloud','Инструкция, как его прочитать')])}
  ${io('x',T('What is not sent','Что не уходит'),[T('Translations and notes','Перевод и заметка'),T('The lesson name','Название параграфа'),T('Your progress','Ваш прогресс')])}
  <p class="gap">${T('Recordings stay on the phone. A word that has one is not sent again unless you ask. You can turn this voice off in settings at any time.','Записи хранятся на телефоне. Слово с записью второй раз не уходит, если вы сами не попросите. Голос можно выключить в настройках в любой момент.')}</p>
  <div class="gap">${note('w0','warn',GTERMS)}</div><div class="end">${B('p',T('Turn on','Включить'),'voice-on')}${B('q',T('Cancel','Отмена'),'voice')}</div>`})); // the buttons come after the text on purpose: nobody agrees before the last line is on screen
add(VC,'voice-on','Gemini is on', () => voice({gem:1,key:1,ok:1}));
const sysReads = T('Words without a recording are read by the system voice.','Слова без записи читает системный голос.');
add(VC,'voice-fail-limit','Last failure: the limit', () => voice({gem:1,key:1,fail:`<b>${T('Google limit reached, 2:20 PM.','Лимит Google исчерпан, 14:20.')}</b> ${sysReads} ${T('Next try after 2:35 PM.','Следующая попытка после 14:35.')} ${T('Another model may have its own limit.','У другой модели может быть свой лимит.')}`}));
add(VC,'voice-fail-net','Last failure: no internet', () => voice({gem:1,key:1,fail:`<b>${T('No internet, 2:20 PM.','Не было сети, 14:20.')}</b> ${sysReads}`}));
add(VC,'voice-fail-none','Last failure: no answer', () => voice({gem:1,key:1,fail:`<b>${T('Gemini did not answer, 2:20 PM.','Gemini не ответил, 14:20.')}</b> ${sysReads}`}));
add(VC,'voice-fail-key','Last failure: the key', () => voice({gem:1,key:1,err:T('Google rejected this key. Paste it again.','Google не принял ключ. Вставьте его ещё раз.'),fail:`<b>${T('The key stopped working, 2:20 PM.','Ключ перестал работать, 14:20.')}</b> ${sysReads}`}));
add(VC,'voice-fail-nosys','Failure and no system voice', () => voice({gem:1,key:1,nosys:1,fail:`<b>${T('Google limit reached, 2:20 PM.','Лимит Google исчерпан, 14:20.')}</b> ${T('Words without a recording can’t be played for now.','Слова без записи пока не озвучить.')} ${T('Next try after 2:35 PM.','Следующая попытка после 14:35.')} ${T('Another model may have its own limit.','У другой модели может быть свой лимит.')}`}));
const unfit = r => `<b>${T('This voice model doesn’t work, 2:20 PM.','Модель голоса не подошла, 14:20.')}</b> ${r} ${T('Choose another model.','Выберите другую модель.')}`, VOLD = 'gemini-3.1-flash-tts-preview';
add(VC,'voice-fail-model','Last failure: the model does not work', () => voice({gem:1,key:1,model:VOLD,fail:unfit(sysReads)}));
add(VC,'voice-fail-model-nosys','The model does not work and no system voice', () => voice({gem:1,key:1,model:VOLD,nosys:1,fail:unfit(T('Words without a recording can’t be played for now.','Слова без записи пока не озвучить.'))}));
// OPL-88: the switch, its own consent, the same failures for words and texts
const VT='Voice settings: Read texts', bothRead = T('Words and texts without a recording are read by the system voice.','Слова и тексты без записи читает системный голос.');
add(VT,'voice-texts-ask','Turning the switch on: the same consent', () => askTexts('voice-texts','voice-on',[T('Voice','Голос'),'voice-on']));
add(VT,'voice-texts','Texts are read by Google', () => voice({gem:1,key:1,ok:1,tx:1}));
add(VT,'voice-nosys-on','No voice on the phone, texts are off', () => voice({gem:1,key:1,ok:1,nosys:1}));
add(VT,'voice-texts-ask-nosys','The same consent, no voice on the phone', () => askTexts('voice-texts-nosys','voice-nosys-on',[T('Voice','Голос'),'voice-nosys-on'],1));
add(VT,'voice-texts-nosys','No voice on the phone, texts are on', () => voice({gem:1,key:1,ok:1,nosys:1,tx:1}));
add(VT,'voice-texts-fail-limit','Last failure: the limit is shared', () => voice({gem:1,key:1,tx:1,fail:`<b>${T('Google limit reached, 2:20 PM.','Лимит Google исчерпан, 14:20.')}</b> ${T('It is shared by words and texts.','Он общий для слов и текстов.')} ${bothRead} ${T('Next try after 2:35 PM.','Следующая попытка после 14:35.')}`}));
add(VT,'voice-texts-fail-key','Last failure: the key', () => voice({gem:1,key:1,tx:1,err:T('Google rejected this key. Paste it again.','Google не принял ключ. Вставьте его ещё раз.'),fail:`<b>${T('The key stopped working, 2:20 PM.','Ключ перестал работать, 14:20.')}</b> ${bothRead}`}));
add(VT,'voice-texts-fail-model','Last failure: the model', () => voice({gem:1,key:1,tx:1,model:VOLD,fail:unfit(bothRead)}));
add(VT,'voice-texts-delete','Delete the voice key', () => voice({gem:1,key:1,ok:1,tx:1}, alert_(T('Delete the voice key?','Удалить ключ голоса?'),T('Words and texts will be read by the system voice. To turn Gemini on again, you will need a key and your consent, for texts too. The key for photos and texts will stay.','Слова и тексты будет читать системный голос. Чтобы снова включить Gemini, понадобятся ключ и согласие, для текстов тоже. Ключ для фото и текстов останется.'),B('d',T('Delete','Удалить'),'voice')+B('q',T('Cancel','Отмена'),'voice-texts'))));
add(VC,'voice-off','Switched back to System, the key is kept', () => voice({key:1}));
add(VC,'voice-delete','Delete the voice key', () => voice({gem:1,key:1,ok:1}, alert_(T('Delete the voice key?','Удалить ключ голоса?'),T('Words will be read by the system voice. To turn Gemini on again, you will need a key and your consent. The key for photos and texts will stay.','Слова будет читать системный голос. Чтобы снова включить Gemini, понадобятся ключ и согласие. Ключ для фото и текстов останется.'),B('d',T('Delete','Удалить'),'voice')+B('q',T('Cancel','Отмена'),'voice-on'))));
add(VC,'voice-delete-nosys','Delete the voice key, no system voice', () => voice({gem:1,key:1,ok:1,nosys:1}, alert_(T('Delete the voice key?','Удалить ключ голоса?'),T('This phone has no voice, so Listen cards and Dictation don’t work without Gemini. To turn Gemini on again, you will need a key and your consent. The key for photos and texts will stay.','Голоса на телефоне нет, без Gemini «На слух» и «Диктант» не работают. Чтобы снова включить Gemini, понадобятся ключ и согласие. Ключ для фото и текстов останется.'),B('d',T('Delete','Удалить'),'voice-nosys')+B('q',T('Cancel','Отмена'),'voice-fail-nosys'))));
add(ST,'sounds-off','Sounds are off', () => settings('', {sounds:false}));
add(ST,'motion-on','Reduce motion is on', () => settings('', {calm:true}));
add(ST,'motion-phone','The phone already reduces motion', () => settings('', {calm:false,phone:1}));
add(ST,'export','Backup: what is in the file', () => settings(sheet(`<p class="t">${T('Save a copy','Сохранить копию')}</p>${io('ok',T('In the file','В файле'),[T('Lessons, words and texts','Параграфы, слова и тексты'),T('Review progress','Прогресс повторения'),T('Languages and settings','Языки и настройки')])}${io('x',T('Not in the file','Не входит'),[T('AI keys. Enter them again on another phone','Ключи ИИ. На другом телефоне введите их заново'),T('Photos and voice recordings','Фото и записи голоса')])}<p class="foot gap">${T('The file opens on both iPhone and Android.','Файл открывается и на iPhone, и на Android.')}</p><div class="gap">${B('p',T('Save to files','Сохранить в файлы'),'export-done','down')}<div class="gap2">${B('s',T('Share','Поделиться'),'export-done','up')}</div>${B('q',T('Cancel','Отмена'),'settings')}</div>`)));
add(ST,'export-done','Backup saved', () => settings('', {done:1,last:T('Last copy: today, 2:20 PM.','Последняя копия: сегодня, 14:20.')}));
add(ST,'export-never','No backup yet', () => settings('', {last:T('No copy yet. If you lose the phone, your words will be lost too.','Копии ещё нет. Если телефон потеряется, слова пропадут.')}));
add(ST,'export-error','Backup failed', () => settings(alert_(T('Can’t save the copy','Не получилось сохранить копию'),T('Free up some space on the phone and try again. Your data has not changed.','Освободите место на телефоне и повторите. Ваши данные не изменились.'),B('q',T('Try again','Повторить'),'export')+B('q',T('Close','Закрыть'),'settings'))));
add(ST,'import','Restore confirmation', () => settings(sheet(`<p class="t">${T('Replace everything with this copy?','Заменить всё этой копией?')}</p><div class="gap2">${li(T('Copy made','Копия от'),{v:T('December 20, 2026','20 декабря 2026')})}${li(T('Lessons','Параграфы'),{v:3})}${li(T('Words','Слова'),{v:55})}</div><p class="gap">${T('Everything now in the app will be deleted, including the draft with 3 photos. You can’t undo this.','Всё, что сейчас есть в приложении, удалится, и черновик с 3 фото тоже. Отменить это нельзя.')}</p><div class="gap">${B('s',T('Save a copy first','Сначала сохранить копию'),'export','up')}${B('d',T('Replace','Заменить'),'settings')}${B('q',T('Cancel','Отмена'),'settings')}</div>`)));
add(ST,'import-error','Restore failed', () => settings(alert_(T('Can’t open this file','Не получилось открыть файл'),T('It is damaged or is not an OpenPagelex copy. Your data has not changed.','Он повреждён или это не копия OpenPagelex. Ваши данные не изменились.'),B('q',T('Choose another file','Выбрать другой файл'),'import')+B('q',T('Close','Закрыть'),'settings'))));
add(ST,'import-newer','Copy from a newer version', () => settings(alert_(T('This copy needs a newer app','Нужна новая версия приложения'),T('The copy was made in a newer version of OpenPagelex. Update the app and try again. Your data has not changed.','Копия сделана в более новой версии OpenPagelex. Обновите приложение и повторите. Ваши данные не изменились.'),B('q',T('OK','Понятно'),'settings'))));
/* ---------- Audio of a whole lesson: one card between the buttons and the words ---------- */
const DL='Audio of a lesson', N4 = 120, STEP = 15;
let have = 7, job = null; // the live download of the prototype: words with a recording, {from, t0} while it runs
const wordsRu = n => plural(n,'слово','слова','слов');
const ofAll = (n, all) => T(`${n} of ${all}`,`${n} из ${all}`);
// 50 KB a word: round to 1 MB, below one megabyte to 50 KB
const size = n => n < 20 ? `${n*50} ${T('KB','КБ')}` : `${Math.round(n*50/1000)} ${T('MB','МБ')}`;
// what arrived in batches of up to 15 words and what one by one. For the owner's check on the phone, so also after a stop
const stat = (fit, tried, many, single) => `<p class="foot">${tried?T(`Words in batches: ${many} (${fit} of ${tried} worked), one at a time:&nbsp;${single}.`,`Слов порциями: ${many} (удались ${fit} из ${tried}), по одному:&nbsp;${single}.`):T(`Words one at a time: ${single}.`,`Слов по одному: ${single}.`)}</p>`;
const dlBar = (n, all, now) => `<div class="bar" role="progressbar" aria-label="${T('Audio of the lesson','Озвучка параграфа')}" aria-valuemin="0" aria-valuemax="${all}" aria-valuenow="${n}" aria-valuetext="${ofAll(n,all)}"><i style="width:${n/all*100}%"></i>${now?`<i class="now ${now}" style="width:${Math.min(STEP,all-n)/all*100}%"></i>`:''}</div>`;
const dlCard = (head, body, st) => `<div class="les dl"><div class="dlh"${st?' role="status"':''}>${head}</div>${body}</div>`;
const dlIdle = (n, all, to = 'dl-ask') => `<button class="les"${go(to)}>${I('down','ti')}<span class="g"><span class="hl lnk">${T('Download audio','Скачать озвучку')}</span><br><span class="sub">${T('To study offline.','Для учёбы без сети.')} ${T(`${n}&nbsp;of&nbsp;${all} ready`,`Есть ${n}&nbsp;из&nbsp;${all}`)}</span></span>${I('r')}</button>`;
const dlOther = () => `<button class="les"${go('dl-run')}>${I('down')}<span class="g"><span class="hl">${T('Another lesson is downloading','Скачивается другой параграф')}</span><br><span class="sub">${T(`“<bdi>${L3===L30?L4:L3}</bdi>”, ${ofAll(42,N4)}. This one can go next.`,`«<bdi>${L3===L30?L4:L3}</bdi>», ${ofAll(42,N4)}. Потом можно будет скачать этот.`)}</span></span>${I('r')}</button>`;
const stopBtn = nb(T('Cancel','Отмена'),'dl',1).replace('<button','<button data-dl-cancel');
const clock = s => `0:${String(s).padStart(2,'0')}`;
// the amber blot waits while words arrive and is glad at the end. Only the words beside it change, so it stays alive
const live = inner => `<div class="les dl live"><span class="cheer">${blob('amber')}</span><div class="g" data-live>${inner}</div></div>`;
const inRun = (n, all) => `<div class="dlh"><span class="hl g">${T('Downloading audio','Скачиваем озвучку')}</span>${stopBtn}</div>${dlBar(n,all,'on')}<p class="sub"><b data-n>${ofAll(n,all)}.</b> ${T('You can leave this screen, but keep the app open.','С экрана можно уйти, но не закрывайте приложение.')}</p>`;
const inWait = (n, all, left) => `<div class="dlh"><span class="hl g" role="status">${T('Waiting for Google','Ждём Google')}</span>${stopBtn}</div>${dlBar(n,all,'idle')}<p class="sub"><b data-n>${ofAll(n,all)}.</b> ${T('Limit per minute, going on in','Минутный лимит, продолжим через')} <b data-left class="tn">${clock(left)}</b>. ${T('Keep the app open.','Не закрывайте приложение.')}</p>`;
const dlRun = (n, all) => live(inRun(n, all)), dlWait = (n, all, left) => live(inWait(n, all, left));
const STOP = {
  limit:[T('Google limit reached','Лимит Google исчерпан'),T('Continue later or tomorrow, what is recorded stays.','Продолжите позже или завтра, записанное останется.')],
  net:[T('No internet','Нет сети'),T('Continue when you are back online.','Продолжите, когда она появится.')],
  key:[T('Google rejected the key','Google не принял ключ'),T('Paste it again in the voice settings.','Вставьте его ещё раз в настройках голоса.')],
  model:[T('This voice model doesn’t work','Модель голоса не подходит'),T('Choose another one in the voice settings.','Выберите другую в настройках голоса.')],
  none:[T('Google does not answer','Google не отвечает'),T('Continue a little later.','Продолжите чуть позже.')],
  space:[T('No space left on the phone','На телефоне нет места'),T(`Free up about ${size(78)} and continue.`,`Освободите около ${size(78)} и продолжите.`)]
};
const dlStop = why => dlCard(`${I('warn','warn')}<span class="hl g">${STOP[why][0]}</span>`, `${dlBar(42,N4)}<p class="sub"><b>${ofAll(42,N4)}.</b> ${STOP[why][1]}</p>${/key|model/.test(why)?B('s',T('Open voice settings','Открыть настройки голоса'),'voice-fail-'+why)+B('q',T('Continue','Продолжить'),'dl-ask-more'):B('s',T('Continue','Продолжить'),'dl-ask-more')}${stat(2,3,30,5)}`, 1);
const dlPart = () => dlCard(`${I('warn','warn')}<span class="hl g">${T('Some audio is missing','Скачано не всё')}</span>`, `${dlBar(117,N4)}<p class="sub"><b>${ofAll(117,N4)}.</b> ${T('No answer from Google for:','Google не ответил на слова:')} ${[W[0],W[5],W[4]].map(w => `<bdi>${w[0]}</bdi>`).join(', ')}.</p>${B('s',T('Download the rest','Скачать остальные'),'dl-ask-rest')}${stat(7,8,98,12)}`, 1);
const dlDone = st => `<div class="les dl done"><span class="cheer">${blob('amber','good')}</span><div class="g" role="status"><span class="hl">${T('Audio downloaded','Озвучка скачана')}</span><p class="sub">${T('Every word of this lesson now plays without internet.','Все слова параграфа теперь звучат и без сети.')}</p>${st}</div>${IB('x',T('Close','Закрыть'),'dl-gone')}</div>`;
// a batch takes 1.5 s here and up to two minutes in the app; the minute of waiting is 6 s
const jobAt = () => { const t = (Date.now() - job.t0) / 1500, rest = job.from < 60 && t >= 3 ? t < 7 ? Math.ceil((7 - t) * 1.5) : 0 : -1, k = Math.floor(rest < 0 ? t : rest ? 3 : t - 4); return {n:Math.min(N4, job.from + k * STEP), left:rest > 0 ? rest : 0}; };
const dlLive = () => {
  if (job && jobAt().n >= N4) { const w = N4 - job.from, b = Math.ceil(w / STEP); job = {end:w === 113 ? stat(7,8,98,15) : stat(b,b,w,0)}; have = N4; }
  if (job && job.end) return dlDone(job.end);
  if (!job) return have < N4 ? dlIdle(have,N4) : '';
  const s = jobAt(); return s.left ? dlWait(s.n,N4,s.left) : dlRun(s.n,N4);
};
const lesson4 = (card_, o = {}) => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),''), over:o.over, large:L3===L30?L4:L3,
  body:`<div class="row2">${B('p',T('Review','Повторять'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${card_?`<div class="gap" data-dl>${card_}</div>`:''}${seg(0,o.all||N4)}<div class="gap2">${Array.from({length:o.all||N4},(_,i)=>wcard(W[i%W.length],{to:'re'})).join('')}</div>`});
// n words go to Google, all: words of the lesson. The buttons come after the text on purpose, like in the consent
const ask = (n, all, no = 'dl') => sheet(`<div class="work"><p class="t">${T(`Send ${n}&nbsp;${n===1?'word':'words'} to&nbsp;Google?`,`Отправить в&nbsp;Google ${n}&nbsp;${wordsRu(n)}?`)}</p>
  ${io('ok',T('What is sent','Что уходит'),[n===1?T(`One word or phrase: <b dir="auto">${W[0][0]}</b>`,`Одно слово или выражение: <b dir="auto">${W[0][0]}</b>`):T(`Words without a recording: ${n}, up to ${STEP} at a time`,`Слова без записи: ${n}, до ${STEP} за один раз`),T('The language: Bahasa Indonesia','Язык: Bahasa Indonesia'),T('An instruction to read aloud','Инструкция, как прочитать')])}
  ${io('x',T('What is not sent','Что не уходит'),[T('Translations and notes','Перевод и заметки'),T('The lesson name and your progress','Название параграфа и ваш прогресс'),...(n<all?[T('Words that already have a recording','Слова, у которых уже есть запись')]:[])])}
  <p class="gap">${T(`The recordings will take about ${size(n)} on the phone.`,`Записи займут на телефоне около ${size(n)}.`)}</p>
  <div class="gap">${note('w0','warn',GTERMS)}</div><div class="gap">${B('p',T('Send and download','Отправить и скачать'),'dl-run').replace('<button',`<button data-dl-start="${all===N4?N4-n:''}"`)}${B('q',T('Cancel','Отмена'),no)}</div></div>`);
add(DL,'dl','Some words have no recording. Works live', () => lesson4(all?dlIdle(7,N4):dlLive()));
add(DL,'dl-other','Another lesson is being downloaded', () => page({tab:1, left:back(T('Lessons','Параграфы'),'lessons'), large:L2, body:`<div class="row2">${B('p',T('Review','Повторять'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div><div class="gap">${dlOther()}</div>${seg(0,23)}<div class="gap2">${W.map(w=>wcard(w)).join('')}</div>`}));
add(DL,'dl-ask','Confirmation before every download', () => { const h = all||have>=N4?7:have; return lesson4(dlIdle(h,N4),{over:ask(N4-h,N4)}); });
add(DL,'dl-run','In progress', () => lesson4(dlRun(42,N4)));
add(DL,'dl-wait','A pause of up to a minute after the limit per minute', () => lesson4(dlWait(42,N4,48)));
for (const [k, n] of [['limit','the limit'],['net','no internet'],['key','the key is rejected'],['model','the voice model does not work'],['none','three words in a row without an answer'],['space','no space on the phone']]) add(DL,'dl-stop-'+k,'Stopped: '+n, () => lesson4(dlStop(k)));
add(DL,'dl-ask-more','Confirmation before Continue', () => lesson4(dlStop('limit'),{over:ask(78,N4,'dl-stop-limit')}));
add(DL,'dl-part','Finished, some words failed', () => lesson4(dlPart()));
add(DL,'dl-ask-rest','Confirmation for the rest', () => lesson4(dlPart(),{over:ask(3,N4,'dl-part')}));
add(DL,'dl-done','Finished, everything is recorded', () => lesson4(dlDone(stat(7,8,98,15))));
add(DL,'dl-gone','Everything is recorded: no button', () => lesson4(''));
add(DL,'dl-1','A lesson of one word', () => lesson4(dlIdle(0,1,'dl-1-ask'),{all:1}));
add(DL,'dl-1-ask','One word: confirmation', () => lesson4(dlIdle(0,1),{all:1,over:ask(1,1,'dl-1')}));
add(DL,'dl-1-done','One word: finished', () => lesson4(dlDone(stat(0,0,0,1)),{all:1}));
add(DL,'dl-200','A lesson of 200 words', () => lesson4(dlIdle(0,200,'dl-200-ask'),{all:200}));
add(DL,'dl-200-ask','200 words: confirmation', () => lesson4(dlIdle(0,200),{all:200,over:ask(200,200,'dl-200')}));
add(DL,'dl-200-run','200 words: in progress', () => lesson4(dlRun(185,200),{all:200}));
// Record again: in the word panel, right under the word. It acts at once and does not wait for Done
const AGAIN = {ok:() => note('g0','ok',T('The new recording is ready','Новая запись готова')), ...Object.fromEntries(['net','limit','key','model','none','space'].map(k => [k, () => note('w0','warn',`<b>${STOP[k][0]}.</b> ${T('The old recording is still here.','Прежняя запись осталась.')}`)]))};
const reRow = o => o.re === 'wait' ? `<div class="li re" role="status"><span class="spin"><i></i></span><span class="g">${two(T('Recording again','Записываем заново'),T('The old recording plays until then','Пока звучит прежняя запись'))}</span></div>`
  : `${AGAIN[o.re]?`<div class="gap2" role="status">${AGAIN[o.re]()}</div>`:''}<button class="li re" data-again data-via="re-wait"${go('re-ok')}>${I('redo','ti')}<span class="g"><span class="hl lnk">${T('Record again','Записать заново')}</span><br><span class="sub">${T('If Google read it wrong. The new recording replaces the old one right away.','Если Google прочитал неверно. Новая запись сразу заменит старую.')}</span></span></button>`;
const reword = re => () => lesson4('',{over:editor({re,to:'dl'})});
add(DL,'re','Record a word again', reword('idle'));
add(DL,'re-wait','Record again: waiting, the old recording still plays', reword('wait'));
add(DL,'re-ok','Record again: ready, plays at once', reword('ok'));
for (const k of ['net','limit','key','model','none','space']) add(DL,'re-'+k,'Record again failed: '+STOP[k][0], reword(k));

add(VC,'no-voice','No voice at all: two ways to get one', () => page({work:1, left:back(T('Back','Назад'),'exercises-no-voice'), large:T('How to turn on audio','Как включить озвучку'), body:`<p>${DEV(T('This iPhone has no Bahasa Indonesia voice, so Listen cards and Dictation are off.','На iPhone нет голоса для Bahasa Indonesia, поэтому карточки «На слух» и «Диктант» выключены.'),T('This phone has no Bahasa Indonesia voice that works offline, so Listen cards and Dictation are off.','На телефоне нет голоса для Bahasa Indonesia, который работает без сети. Поэтому карточки «На слух» и «Диктант» выключены.'))}</p>
  <h2>${T('Install a voice on the phone','Установить голос на телефон')}</h2>${steps_(DEV([T('Open iPhone Settings, then <b>Accessibility</b>.','Откройте Настройки iPhone, затем <b>Универсальный доступ</b>.'),T('Choose <b>Read & Speak</b>. Before iOS 26 it is called <b>Spoken Content</b>.','Выберите <b>Чтение вслух</b>. До iOS 26 раздел назывался <b>Устный контент</b>.'),T('Open <b>Voices</b>, then Indonesian, and download a voice.','Откройте <b>Голоса</b>, затем индонезийский, и загрузите голос.')],[T('Open the phone’s settings, then <b>Accessibility</b> and <b>Text-to-speech output</b>.','Откройте настройки телефона, затем <b>Специальные возможности</b> и <b>Синтез речи</b>.'),T('Press the gear next to <b>Speech Recognition and Synthesis from Google</b>.','Нажмите шестерёнку рядом с <b>Распознавание и синтез речи от Google</b>.'),T('Choose <b>Install voice data</b>, then Indonesian, and download a voice.','Выберите <b>Установить голосовые данные</b>, затем индонезийский, и скачайте голос.')]))}<p class="sub gap">${T('Come back here, and audio will turn on by itself.','Вернитесь сюда, и озвучка включится сама.')}${DEV('',' '+T('On some phones the names are slightly different.','На некоторых телефонах названия немного другие.'))}</p>${DEV('',`<div class="gap">${B('s',T('Open text-to-speech settings','Открыть «Синтез речи»'),'no-voice','out')}</div>`)}
  <h2>${T('Or turn on the Google Gemini voice','Или включить голос Google Gemini')}</h2><p>${T('Needs internet and a key. A free one is enough.','Нужны интернет и ключ, хватит бесплатного.')}</p><div class="gap">${B('s',T('Turn on Gemini','Включить Gemini'),'voice-key')}</div>`}));

/* ---------- Model: recommended ones, then everything the provider has sent ---------- */
const MD='Model';
// Order of "All models": letters A to Z, numbers from large to small, so newer versions and later dates come first
const chunks = s => s.match(/\d+(\.\d+)?|[^\d]+/g);
const byModel = (a, b) => { const x = chunks(a), y = chunks(b); for (let i = 0; i < x.length && i < y.length; i++) { const d = y[i] - x[i] || (isNaN(x[i]) || isNaN(y[i]) ? x[i].localeCompare(y[i], 'en') : 0); if (d) return d; } return x.length - y.length; };
console.assert(['gpt-6-luna','o4-mini','gpt-6.2-sol','gpt-6','gpt-4o-2024-08-06','gpt-4o-2024-11-20'].sort(byModel).join() === 'gpt-6.2-sol,gpt-6,gpt-6-luna,gpt-4o-2024-11-20,gpt-4o-2024-08-06,o4-mini', 'model order');
// Sample lists. The app shows what the provider sends, minus the recommended ones and the ones that surely do not fit
const GOOGLE = ['gemini-4-carbon','gemini-4-neon','gemini-4-hydrogen','gemini-4-argon','gemini-3.6-flash','gemini-3.5-flash-lite','gemini-3.1-flash-lite','gemini-3.1-pro-preview','gemini-2.5-flash-lite',OLD].sort(byModel);
const GVOICE = ['gemini-3.8-flash-lite-tts',VOLD,'gemini-2.5-pro-preview-tts','gemini-2.5-flash-preview-tts'].sort(byModel);
const NAME40 = 'experimentalmultilingualtextbookreader40'; console.assert(NAME40.length === 40, 'not 40');
const OPENAI = [FT,NAME40,'gpt-6.3-astra','gpt-6.1-terra',...['gpt-6.3-astra','gpt-6.2-sol','gpt-6.1-terra','gpt-6-luna','gpt-5.6','gpt-5.4','gpt-5.4-mini','gpt-5','gpt-5-mini','gpt-4.1','gpt-4.1-mini','gpt-4o','gpt-4o-mini','o4-mini','o3'].flatMap(m => m > 'gpt-6' && m < 'gpt-7' ? [m + '-2026-10-06', m + '-2026-08-12'] : [m, m + '-2025-11-20', m + '-2025-04-14'])].sort(byModel);
const mrow = (o, m, v) => `<button class="li m ${v?'kv':''}" role="radio" aria-checked="${m === o.sel}" data-name="${m}"${o.keep ? '' : ` data-pick="${o.voice ? 'vm' : 'm'}"`}${go(o.to)}><span class="g" dir="ltr">${m}</span>${v?`<span class="v">${v}</span>`:''}${m === o.sel ? I('ok','ti') : ''}</button>`;
// o.st: load | net | none | key | nokey; without it the list has come. o.sel: chosen, o.list, o.rec, o.voice, o.gone: names that have left the list, o.to: where a choice leads, o.back
const model = o => {
  o = {sel:o.voice ? VMODEL : MODEL, rec:o.voice ? VREC : REC, list:o.voice ? GVOICE : GOOGLE, prov:o.voice ? 'Google' : PROV, to:o.voice ? 'voice-on' : 'ai', back:o.voice ? ['voice-on',T('Voice','Голос')] : ['ai',T('Back','Назад')], gone:[], ...o};
  const own = !o.rec.includes(o.sel), here = !o.st, value = m => o.gone.includes(m) ? T('Removed','Больше нет') : m === o.rec[0] ? T('Default','По умолчанию') : '';
  // the chosen model is always in sight: first under "All models" unless it is a recommended one
  const rest = [...own ? [o.sel] : [], ...here ? o.list.filter(m => m !== o.sel && !o.rec.includes(m)) : []];
  const above = T('You can still choose a model above.','Модели сверху можно выбрать и сейчас.');
  const bad = (b, t) => `<div class="gap2" role="status">${note('w0','warn',`<b>${b}</b> ${t}`)}</div>${B('q',T('Try again','Повторить'),o.voice?'vmodel':'model').replace('>',` data-via="${o.voice?'vmodel-load':'model-load'}">`)}`;
  const grp = l => l.length ? `<div class="grp gap2" role="radiogroup" aria-label="${T('All models','Все модели')}">${l.map(m => mrow(o, m, value(m))).join('')}</div>` : '';
  return page({work:1, left:back(o.back[1],o.back[0]), large:o.voice ? T('Voice model','Модель голоса') : T('Model','Модель'), body:`
  ${o.gone.includes(o.sel) ? `<div class="end2" role="status">${note('w0','warn',`<b>${T(`${o.sel} is no longer offered.`,`Модели ${o.sel} больше нет.`)}</b> ${T(`${o.prov} has removed it from its list. Choose another one.`,`${o.prov} убрал её из списка. Выберите другую.`)}`)}</div>` : ''}
  ${o.voice ? `<p class="end2">${T('A new model reads only words that have no recording yet. Finished recordings stay.','Новая модель прочтёт только слова без записи. Готовые записи останутся.')}</p>` : ''}
  <h2 class="gt first">${T('Recommended','Рекомендуем')}</h2><div class="grp" role="radiogroup" aria-label="${T('Recommended','Рекомендуем')}">${o.rec.map(m => mrow(o, m, value(m))).join('')}</div>
  <h2 class="gt">${T('All models','Все модели')}</h2>${here ? `<p class="sub" role="status">${T(`This list comes from ${o.prov}. A model may be paid or may not work here.`,`Список прислал ${o.prov}. Модель может быть платной или не подойти.`)}</p>` : ''}
  ${here && rest.length > 20 ? `<input class="inp find" type="search" data-filter aria-label="${T('Search models','Поиск модели')}" placeholder="${T('Model name','Название модели')}">` : ''}
  ${grp(rest)}${here && rest.length === (own ? 1 : 0) ? `<p class="sub gap2">${T('There are no other suitable models in it.','Других подходящих моделей в нём нет.')}</p>` : ''}<p class="sub gap2" role="status" data-none hidden>${T('Nothing found','Ничего не найдено')}</p>
  ${{load:() => `<p class="spin gap2 sub" role="status"><i></i>${T('Loading the list','Загружаем список')}</p>`,
    nokey:() => `<p class="sub${own ? ' gap2' : ''}">${T(`Add a ${o.prov} key to see all models.`,`Добавьте ключ ${o.prov}, чтобы увидеть все модели.`)}</p>`,
    net:() => bad(T('No internet.','Нет сети.'), T('You can still choose a model above.','Модели сверху можно выбрать и без неё.')),
    none:() => bad(T('The list did not arrive.','Список не пришёл.'), `${T('Try again in a minute.','Повторите через минуту.')} ${above}`),
    key:() => bad(T(`${o.prov} rejected the key.`,`${o.prov} не принял ключ.`), `${T('Check it in settings.','Проверьте его в настройках.')} ${above}`)}[o.st]?.() || ''}`});
};
add(MD,'model','Photos and texts: the list has come', () => model({}));
add(MD,'model-load','Loading', () => model({st:'load'}));
add(MD,'model-own','Chosen from all models: first in the list', () => model({sel:'gemini-3.1-flash-lite'}));
add(MD,'model-nokey','No key yet', () => model({st:'nokey', to:'ai-empty', back:['ai-empty',T('Back','Назад')]}));
add(MD,'model-net','No internet, the choice is kept', () => model({st:'net', sel:'gemini-3.1-flash-lite'}));
add(MD,'model-none','The list did not arrive', () => model({st:'none'}));
add(MD,'model-key','The key is rejected', () => model({st:'key'}));
add(MD,'model-gone','The chosen model has left the list', () => model({sel:OLD, gone:[OLD], list:GOOGLE.filter(m => m !== OLD)}));
add(MD,'model-gone-rec','A recommended model has left the list', () => model({sel:REC[0], gone:[REC[1]]}));
add(MD,'model-empty','Nothing but the recommended ones', () => model({list:REC, sel:REC[0]}));
add(MD,'model-fix','From the message about photos: a choice leads back to sending', () => model({sel:OLD, to:'send', back:['err-model',T('Back','Назад')]}));
add(MD,'model-fix-text','From the message about a text', () => model({sel:OLD, to:'text-send', back:['text-err-model',T('Back','Назад')]}));
add(MD,'model-openai','Long list with search: OpenAI', () => model({prov:'OpenAI', rec:['gpt-6.2-sol','gpt-6-luna'], sel:'gpt-6.2-sol', list:OPENAI, keep:1, to:'ai-other', back:['ai-other',T('Back','Назад')]}));
add(MD,'model-long','Long names, chosen one too', () => model({prov:'OpenAI', rec:['gpt-6.2-sol','gpt-6-luna'], sel:FT, list:OPENAI, keep:1, to:'ai-long', back:['ai-long',T('Back','Назад')]}));
add(MD,'model-long-gone','Long name has left the list', () => model({prov:'OpenAI', rec:['gpt-6.2-sol','gpt-6-luna'], sel:NAME40, gone:[NAME40], list:OPENAI, keep:1, to:'ai-long', back:['ai-long',T('Back','Назад')]}));
add(MD,'ai-long','Long name in AI settings', () => ai({prov:'OpenAI', v:MASK, ok:1, model:FT, mto:'model-long'}));
add(MD,'err-model-long','Long name in the message', () => errModel(FT));
add(MD,'vmodel','Voice: the list has come', () => model({voice:1}));
add(MD,'vmodel-load','Voice: loading', () => model({voice:1, st:'load'}));
add(MD,'vmodel-net','Voice: no internet, the choice is kept', () => model({voice:1, st:'net', sel:'gemini-2.5-pro-preview-tts'}));
add(MD,'vmodel-none','Voice: the list did not arrive', () => model({voice:1, st:'none'}));
add(MD,'vmodel-key','Voice: the key is rejected', () => model({voice:1, st:'key'}));
add(MD,'vmodel-gone','Voice: the chosen model has left the list', () => model({voice:1, sel:VOLD, gone:[VOLD], list:GVOICE.filter(m => m !== VOLD)}));

/* ---------- Edge data: the same screens with the longest texts ---------- */
const word40 = 'mempertanggungjawabkankeberlangsungannya', wordRu40 = 'водогрязеторфопарафинолечебницастроитель', word40En = 'counterinterdisciplinaryrepresentational';
const phrase80 = 'payung besar yang selalu berdiri di dekat pintu agar tidak lupa saat hujan turun', phraseRu80 = 'огромный зонт, который всегда стоит у двери, чтобы не забыть перед летним ливнем', phrase80En = 'a big umbrella that always stands by the door so nobody forgets it when it rains';
const fill = (w, tr) => ({W:W.map((x, i) => i % 4 && i < 4 ? x : [w, tr]), L3:w, TITLE:w, NOTE:tr.RU});
const withData = (d, f) => () => { const keep = [W,L3,TITLE,NOTE,NM,RTL]; ({W,L3,TITLE,NOTE,NM,RTL} = {W,L3,TITLE,NOTE,NM,RTL,...d}); try { return f(); } finally { [W,L3,TITLE,NOTE,NM,RTL] = keep; } };
const EDGE = ['today','lessons','lesson','lesson-texts','lesson-menu','word-edit','word-delete','check','review-q','review-ok','review-bad','recall-q','recall-ok','listen-ok','type-filled','type-ok','type-typo','type-typo-extra','type-bad','exercises','ex-result','text-send','text','text-word','dlg-send','dlg-draft','dlg','dlg-translation','dlg-word','dlg-wait','dlg-ask','dlg-fail-limit','review-wait','review-silent','lesson-silent','listen-skip','dict-skipped','voice-consent','word-leave','manual-filled','dl-other','dl-ask','dl-stop-key','dl-part','re-net','l5','l5-old','ser-texts'].map(id => S.find(s => s.id === id));
for (const [g, id, d] of [['Edge data: 40-letter word','word40',{...fill(word40,{RU:wordRu40,EN:word40En}), NM:['Kusumawardhaniprabaningrumsastroatmodjos','Budi']}],['Edge data: 80-character phrase, 4 hint languages','phrase80',{...fill(phrase80,{RU:phraseRu80,EN:phrase80En,AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر',JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'}), NM:['Raden Ajeng Kusumawardhani Prabaningrum Sastroatmodjo','Muhammad Budi Santoso Wijayakusuma']}]])
  EDGE.forEach(s => add(g, `${id}-${s.id}`, s.name, withData(d, s.f)));
const W52 = Array.from({length:52}, (_, i) => W[i % W.length]);
add('Edge data: dialogue','script-dlg','Another script, right to left', withData({RTL:1,NM:['ليلى','سامر']}, () => read('dlg',{saved:1,say:'dlg-ask',tr:1})));
add('Edge data: dialogue','long-dlg','A medium dialogue, 19 replies, with the translation', () => read('dlg',{saved:1,say:'dlg-on',tr:1,long:1,st:'wait',card:waitCard('dlg')}));
for (const id of ['lesson','check']) add('Edge data: 52 words', `long-${id}`, S.find(s => s.id === id).name, withData({W:W52}, S.find(s => s.id === id).f));
[word40,wordRu40,word40En].forEach(w => console.assert(w.length === 40, 'not 40', w.length, w));
[phrase80,phraseRu80,phrase80En].forEach(w => console.assert(w.length === 80, 'not 80', w.length, w));

/* ---------- runtime ---------- */
const root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
const paint = () => root.dataset.theme = q.get('theme') || (dark.matches ? 'dark' : 'light');
paint(); dark.onchange = () => { paint(); Ink.recolor(); Flow.recolor(); };
root.lang = ru ? 'ru' : 'en';
root.style.fontSize = 17 * (+q.get('scale') || 1) + 'px';
if (q.get('w')) root.dataset.w = q.get('w');
const fresh = q.get('view') === 'new', all = fresh || q.get('view') === 'all', lab = q.get('view') === 'motion';
const find = () => S.find(s => s.id === q.get('screen')) || S.find(s => s.id === 'cq-q');
let one = find();
const url = o => { const n = new URLSearchParams(q); n.delete('typed'); if (!('pick' in o) && 'screen' in o) n.delete('pick'); for (const k in o) o[k] ? n.set(k, o[k]) : n.delete(k); return '?' + n; };
const pick = (label, key, opts) => `<div role="group" aria-label="${label}">${opts.map(([v, t]) => `<a href="${url({[key]:v})}" data-key="${key}" data-v="${v}"${(q.get(key) || '') === v ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
// every control that flows: a button opens its screen and plays it once, then the phone is free to press. [button, what to do by hand, screen, script]
const LENS121 = [['one',T('One line','В одну строку')],['mix',T('A word, long translations','Слово и длинные переводы')],['','' + T('All in two lines','Все в две строки')],['note',T('Three lines, note, 3 languages','Три строки, заметка, 3 языка')],['edge',T('80 characters, 4 languages','80 знаков, 4 языка')],['rtl',T('Right to left','Справа налево')]];
const DEMOS = [];
const choiceOf = (title, key, list) => `<h3>${title}</h3><div class="seg121" role="group" aria-label="${title}">${list.map(([v, t]) => `<button data-set="${key}" data-v="${v}" aria-pressed="${(key === 'screen' ? one.id : q.get(key) || '') === v}">${t}</button>`).join('')}</div>`;
const my = () => /^c[qrl]-/.test(one.id) ? one.id.split('-') : ['cq','q'];
let demoAt = -1;
const spotSwitch = () => document.querySelector('.phone [data-calm]').scrollIntoView({block:'center'});
const flick = () => { const b = document.querySelector('.phone [data-calm]'); b.setAttribute('aria-checked', b.getAttribute('aria-checked') !== 'true'); Flow.wake(); };
const choose = b => { const was = b.parentElement.querySelector('.sel'); if (was === b) return; was.classList.remove('sel'); was.setAttribute('aria-checked', false); const tick = was.querySelector('.ti'); tick.classList.add('ti'); b.append(tick); b.classList.add('sel'); b.setAttribute('aria-checked', true); b.classList.toggle('ink0', Flow.on); Flow.spill(b); };
const pickOpt = i => () => { const b = document.querySelectorAll('.phone [data-opt]')[i], r = b.getBoundingClientRect(); Flow.touch(r.left + r.width * .3, r.top + r.height / 2); choose(b); };
const inside = () => { const [d, k] = my(); return `<h2>${T('The answer without scrolling','Ответ без прокрутки')}</h2><p>${T('Choose an option on the phone or a state here.','Выберите вариант на телефоне или состояние здесь.')}</p>
  <h3>${T('Compare','Сравнить')}</h3><div class="seg121" role="group" aria-label="${T('Compare','Сравнить')}"><button data-before="1" aria-pressed="${BEFORE}">${T('Before','Было')}</button><button data-before="" aria-pressed="${!BEFORE}">${T('After','Стало')}</button></div>
  ${choiceOf(T('State','Состояние'),'screen',[[d+'-q',T('Question','Вопрос')],[d+'-ok',T('Correct','Верно')],[d+'-bad',T('Mistake','Ошибка')],[d+'-idk',T('I don’t know','Не знаю')]])}
  ${choiceOf(T('Direction','Направление'),'screen',[['cq-'+k,T('Recognize','Узнавание')],['cr-'+k,T('Recall','Вспомнить')],['cl-'+k,T('Listen','На слух')]])}
  ${choiceOf(T('The right answer is','Верный ответ стоит'),'at',[['1','1'],['2','2'],['3','3'],['','4']])}
  ${choiceOf(T('Options','Варианты'),'len',LENS121)}
  <div class="opts2"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`; };
const statesPanel = () => `<aside class="lab states s121">${inside()}</aside>`;
const NEW = S.filter(s => s.g === FIT121).map(s => s.id);
const LIST = fresh ? S.filter(s => NEW.includes(s.id)) : S;
const steps = [['today',T('All ahead','Всё впереди')],['today-half',T('Half','Половина')],['today-few',T('Almost done','Почти всё')],['today-done',T('Done','Готово')]];
const group = (label, list) => `<div role="group" aria-label="${label}">${list.map(([id, t]) => `<a href="${url({view:lab ? 'motion' : '', screen:id})}" data-step="${id}"${!all && one.id === id ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const viewer = () => `${pick(T('Screens','Экраны'),'view',[['',T('One screen','Один экран')],['new',T('New ones','Новые')],['all',T('All screens','Все экраны')],['motion',T('Motion','Анимации')]])}${pick(T('Theme','Тема'),'theme',[['','System'],['light','Light'],['dark','Dark']])}${pick(T('Language','Язык'),'lang',[['','RU'],['en','EN']])}${pick(T('Phone','Телефон'),'os',[['','iPhone'],['android','Android'],['android3',T('Android, 3 buttons','Android, 3 кнопки')]])}${all || !lab && one.g !== TD ? '' : `<div><button data-tilt></button></div>`}${pick(T('Text size','Размер шрифта'),'scale',[['',T('Regular text','Обычный шрифт')],['1.5',T('Large text','Крупный шрифт')],['3.1',T('Largest','Самый крупный')]])}${pick(T('Width','Ширина'),'w',[['','393 × 852'],['375','375 × 667'],['320','320 × 568']])}${lab || one.g === TD ? group(T('Blot on Today','Клякса на «Сегодня»'),steps) : ''}`;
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
  const cap = y(c.querySelector('.mk.good,.op.good')) - c.querySelector('.top').offsetHeight - 8;
  return Math.min(c.scrollHeight - c.clientHeight, cap, Math.max(0, spare, ...marks, SCALE > ASK_KEEPS || c.querySelector('.sen') ? show(res.querySelector('h2'), 4) : 0));
};
// a question with a sentence is taller. First the blot behind the button leaves, then the options get lower. The same before and after the answer
const PEEK = 84;
const fitSen = c => { const o = c.querySelector('.sen ~ .opts,.opts.col:not(.was)'); if (!o) return; const need = () => o.getBoundingClientRect().bottom - c.getBoundingClientRect().top + c.scrollTop + 8, room = c.clientHeight - c.querySelector('.dock').offsetHeight; c.classList.toggle('nopeek', need() + PEEK > room); c.classList.toggle('tight', !!c.querySelector('.sen') && need() > room); };
const bars = root => root.querySelectorAll('.scroll').forEach(c => { fitCard(c.closest('.phone')); fitSen(c);
  c.onscroll = () => { c.classList.toggle('scrolled', c.scrollTop > 4); c.classList.toggle('more', c.scrollTop + c.clientHeight < c.scrollHeight - 4); }; c.onscroll();
  const spot = c.querySelector('[data-spot]'); if (spot) c.scrollTop = spot.offsetTop - c.clientHeight * .4; // the state this screen is about
  const res = c.querySelector('.res'); if (res && res.matches('.slim')) {
    c.scrollTop = restAt121(c, res); const top = c.getBoundingClientRect().top + c.querySelector('.top').offsetHeight, seen = e => e.getBoundingClientRect().top >= top;
    if (!seen(c.querySelector('.ask .wx'))) { res.classList.add('full'); c.scrollTop = restAt121(c, res); }
    roomy(c, res); const calm = c.onscroll, label = c.querySelector('.bub .sub'); (c.onscroll = () => { calm(); label.classList.toggle('gone1', !seen(label)); })(); return;
  }
  if (!res || c.scrollHeight <= c.clientHeight) return; // fits
  if (!c.querySelector('.opts.col,.sen ~ .opts')) return void (c.scrollTop = Math.min(res.offsetTop - c.clientHeight * .3, c.scrollHeight));
  c.scrollTop = restAt(c, res);
});

/* ---------- motion: what happens when a screen opens. Numbers are described in the design page, section "Motion" ---------- */
const EASE = 'cubic-bezier(.16,1,.3,1)', anims = new Set();
const move = (el, frames, duration, o = {}) => { if (!el || Ink.still && !o.soft) return; const a = el.animate(frames, {duration, easing:EASE, fill:'backwards', ...o}); a.playbackRate = Ink.rate; anims.add(a); a.finished.then(() => anims.delete(a), () => anims.delete(a)); return a; };
let shown = 1; // the share the Today blot was last drawn with
const cues = {
  good:c => { c.blot.at(.02, () => { c.blot.hop(330); c.blot.burst(4, 460, -1.2, 1.2, 6); }); if (c.pink) c.pink.at(.08, () => { c.pink.hop(210); c.pink.burst(2, 330, -.8, .8, 6); }); },
  bad:c => { c.blot.set(Ink.POSE.flat); c.blot.at(.42, () => { c.blot.set(Ink.POSE.bad); c.blot.kick(0, 160); }); },
  typo:c => { c.blot.at(.28, () => { c.blot.burst(1, 640, -1.1, -1.1, 9); }); }, // one drop is out of place and comes back
  idk:c => c.blot.hop(110)
};
// which scene is heard. A postponed card nods too, but it is not an answer, so it stays silent
const heard = (phone, from, to) => {
  const cue = phone.querySelector('.char[data-cue]:not([data-cue=""])');
  return from > 1 ? (to ? 'session' : 'day') : one.id === 'ex-result-all' ? 'perfect' : /^(ex-result|dict-skipped)$/.test(one.id) ? 'result' : one.id.startsWith('listen-skip') ? '' : cue ? cue.dataset.cue : '';
};
const open_ = (phone, launch) => {
  const pool = phone.querySelector('.pool'), main = pool && pool.querySelector('.main .char'), to = main && +main.dataset.left, num = pool && pool.querySelectorAll('.num,.late1');
  const from = main && shown > to ? blotScale(shown) / blotScale(to) : 1, was = shown;
  if (main) { shown = to; if (from > 1) main.dataset.from = from; if (launch) main.dataset.side = 720; }
  Sound.scene(launch ? '' : heard(phone, from, to));
  const ear = phone.querySelector('.say[data-say]'); if (ear) Sound.speak(ear.dataset.say); // a Listen card reads its word at once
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
  Flow.leave(); const old = document.querySelector('body .phone'), at0 = old ? old.querySelector('.scroll').scrollTop : 0, had = old && old.querySelector('.sheet'), was = one, leftBy = old && old.isConnected ? Ink.leave(old) : null, res = old && old.querySelector('.res'), box = old && old.getBoundingClientRect(), tone = res && {top:res.getBoundingClientRect().top - box.top, css:getComputedStyle(res).backgroundColor, wave:WAVE};
  one = find(); document.querySelector('.viewer').innerHTML = viewer(); tiltButton(); marks();
  const t = document.createElement('template'); t.innerHTML = render(); const phone = t.content.firstElementChild, kept = textOf(old) && textOf(old) === textOf(phone) ? old.querySelector('.scroll').scrollTop : 0; old.replaceWith(phone); bars(phone); if (kept) { phone.querySelector('.scroll').scrollTop = kept; } const openWord = old.querySelector('.ov[data-live]'); if (openWord && textOf(old) === textOf(phone)) { const w = old.querySelector('mark.on'), i = [...old.querySelectorAll('mark')].indexOf(w); phone.querySelectorAll('mark')[i].classList.add('on'); phone.append(openWord); }
  const play = !phone.matches('.work'), same = was.id.split('-')[0] === one.id.split('-')[0];
  Flow.enter(phone, {fresh:o.cut ? 0 : had ? 'same' : 1}); if (o.launch || one.id === was.id) Flow.wake();
  open_(phone, o.launch); aloud(phone);
  // focus: the result, or the start of the new screen; the viewer keeps its own button
  const spot = o.step ? document.querySelector(`[data-step="${o.step}"]`) : phone.querySelector('.res h2, [data-typed]') || phone.querySelector('h1, .wx, .bub p'); if (spot && !o.script) { if (!spot.matches('a,input')) spot.tabIndex = -1; spot.focus({preventScroll:true}); }
  if (!all && !o.step && innerWidth <= 860) document.querySelector('.bench').scrollIntoView();
  if (o.launch || o.cut || Ink.still) return;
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
const panel121 = () => { const p = document.querySelector('.s121'); if (!p) return; const f = p.contains(document.activeElement) && document.activeElement, key = f && (f.dataset.set || 'before' in f.dataset && 'before') , v = f && (f.dataset.v ?? f.dataset.before); p.innerHTML = inside(); if (key) { const n = [...p.querySelectorAll('button')].find(b => key === 'before' ? b.dataset.before === v : b.dataset.set === key && b.getAttribute('aria-pressed') === 'true'); n && n.focus({preventScroll:true}); } };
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
document.body.innerHTML = `<nav class="viewer" aria-label="${T('Prototype viewer','Просмотр прототипа')}">${viewer()}</nav>` + (all ? `<div class="gal">${LIST.map((s,i)=>`${i&&LIST[i-1].g===s.g?'':`<h2>${s.g}</h2>`}<figure id="${s.id}"><figcaption><a href="${url({view:'',screen:s.id})}">${s.name}</a> <span>${s.id}</span></figcaption>${s.f()}</figure>`).join('')}</div>` : lab ? `<div class="bench">${render()}${labPanel()}</div>` : `<div class="bench">${render()}${statesPanel()}</div>`);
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
    if (l.dataset.set) return nav({screen:/^c[qrl]-/.test(one.id) ? one.id : 'cq-q', [l.dataset.set]:l.dataset.v}, {step:0});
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
