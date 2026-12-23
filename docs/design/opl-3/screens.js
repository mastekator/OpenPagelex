// The viewer panel writes these: ?screen=<id> &view=all (gallery) &theme=light|dark &lang=en &scale=1.5 (Dynamic Type)
const q = new URLSearchParams(location.search), ru = q.get('lang') !== 'en';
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
const SAY = () => IB('say', T('Play','Озвучить'));
const nb = (label, to, b) => `<button class="nb ${b?'b':''}"${go(to)}>${label}</button>`;
const back = (label, to) => nb(I('l') + label, to);
const li = (main, o={}) => `<button class="li ${o.c||''} ${o.v!=null?'kv':''}"${go(o.to)}>${o.ic?I(o.ic,'ti'):''}<span class="g">${main}</span>${o.v!=null?`<span class="v">${o.v}</span>`:''}${o.end||(o.to?I('r'):'')}</button>`;
const two = (a, b) => `<span class="hl">${a}</span><br><span class="sub">${b}</span>`;
const note = (k, ic, s) => `<div class="note ${k}">${I(ic)}<span>${s}</span></div>`;
const field = (l, v, o={}) => `<label class="field ${o.err?'err':''}"><span>${l}</span><input class="${o.w?'w':''}" dir="auto" value="${v}" placeholder="${o.ph||''}">${o.err?`<span class="bad">${o.err}</span>`:''}</label>`;
const TR = (o, big) => `<span class="tr ${big?'big':''}">${Object.entries(o).map(([k,v])=>`<b>${k}</b><span dir="auto">${v}</span>`).join('')}</span>`;
const tabs = on => `<nav class="tabs">${[['sun',T('Today','Сегодня'),'today'],['book',T('Lessons','Параграфы'),'lessons'],['gear',T('Settings','Настройки'),'settings']].map((t,i)=>`<button class="${i===on?'on':''}"${go(t[2])}>${I(t[0])}${t[1]}</button>`).join('')}</nav>`;
const page = o => `<div class="phone ${o.grouped?'grouped':''}"><div class="status"><span>9:41</span><i></i></div>
${o.nav===false?'':`<div class="nav"><span>${o.left||''}</span><h1>${o.title||''}</h1><span>${o.right||''}</span></div>`}
<main>${o.large?`<h1 class="lt">${o.large}</h1>`:''}${o.body}</main>${o.foot?`<footer>${o.foot}</footer>`:''}${o.tab!=null?tabs(o.tab):''}<div class="home"></div>${o.over||''}</div>`;
const sheet = s => `<div class="ov"><div class="sheet" role="dialog">${s}</div></div>`;
const alert_ = (t, s, b) => `<div class="ov mid"><div class="alert" role="alertdialog"><p class="hl">${t}</p><p class="sub gap2">${s}</p><div class="gap2">${b}</div></div></div>`;
const empty = (t, s) => `<div class="mid0"><i class="strip0"></i><p class="t">${t}</p><p class="sub">${s}</p></div>`;
const paper = n => `<div class="paper"><b>${['Hujan di pasar','Kosakata','Latihan','Percakapan'][n]}</b><hr><hr><hr>payung — umbrella<br>jendela — window<br>terlambat — late<hr><hr><hr><hr>berangkat — to leave<br>langit — sky<hr><hr><hr></div>`;
let L3 = T('Lesson 3. Weather','Урок 3. Погода'), TITLE = 'Payung di dekat jendela', NOTE = T('only about people','только о людях'), TYPO = 'jendella';
const L2 = T('Lesson 2. At the market','Урок 2. На рынке'), L1 = T('Lesson 1. My home','Урок 1. Мой дом');
let W = [['payung',{RU:'зонт',EN:'umbrella'}],['hujan',{RU:'дождь',EN:'rain'}],['berangkat',{RU:'отправляться',EN:'to depart'}],['terlambat',{RU:'опаздывать',EN:'late'}],['jendela',{RU:'окно',EN:'window'}],['langit',{RU:'небо',EN:'sky'}],['kehujanan',{RU:'попасть под дождь',EN:'to get caught in the rain'}]];
const wrow = (w, o={}) => `<div class="li ${o.c||''}"><button class="g"${go(o.to||'word-edit')}><span class="w" dir="auto">${w[0]}</span>${TR(w[1])}${o.tag||''}</button>${o.end||SAY()}</div>`;
const PROV = 'Example AI', MODEL = 'model-1';
const cancel = to => nb(T('Cancel','Отмена'), to);
const S = [];
const add = (g, id, name, f) => S.push({g, id, name, f});

/* ---------- First run ---------- */
const langs = [['Bahasa Indonesia','id'],['Deutsch','de'],['English','en'],['Español','es'],['Français','fr'],['ქართული','ka'],['日本語','ja'],['العربية','ar'],['Türkçe','tr']];
const search = () => `<input class="inp" type="search" aria-label="${T('Search languages','Поиск языка')}" placeholder="${T('Name or code','Название или код')}">`;
const FR = 'First run';
const langList = sel => search() + `<div class="gap2">${langs.filter(l=>sel||l[1]!=='id'&&l[1]!=='en').map(l=>li(`<span dir="auto">${l[0]}</span>`,{v:l[1],to:sel?'':'hints',end:l[1]===sel?I('ok','ti'):' '})).join('')}</div>`;
add(FR,'start-language','Language to learn', () => page({nav:false, large:T('What language are you learning?','Какой язык вы учите?'),
  body:langList('id'), foot:B('p',T('Next','Дальше'),'start-hints')}));
const hintRows = del => `<div class="li"><span class="g">${two('Русский',T('Main: shown first in review','Основной: с него спрашиваем в повторении'))}</span>${del?IB('bin',T('Remove Russian','Удалить: русский'),'hint-delete'):''}${I('drag')}</div><div class="li"><span class="g hl">English</span>${del?IB('bin',T('Remove English','Удалить: английский'),'hint-delete'):''}${I('drag')}</div>`;
add(FR,'start-hints','Hint languages', () => page({left:back(T('Back','Назад'),'start-language'), large:T('Translate into','На какие языки переводить?'),
  body:`<p class="sub">${T('Drag to change the order. The first language is the main one.','Порядок меняется перетаскиванием. Первый язык — основной.')}</p><div class="list gap">${hintRows(true)}</div>${B('q',T('Add a language','Добавить язык'),'hint-add',"plus")}`, foot:B('p',T('Next','Дальше'),'start-key')}));
const keyForm = (v, err) => `<div class="grp">${li(T('Provider','Провайдер'),{v:PROV,to:'ai'})}${li(T('Model','Модель'),{v:MODEL,to:'ai'})}</div>${field(T('API key','Ключ API'),v,{ph:T('Paste the key','Вставьте ключ'),err})}`;
add(FR,'start-key','AI key, optional', () => page({grouped:true, left:back(T('Back','Назад'),'start-hints'), large:T('Your AI key','Ваш ключ ИИ'),
  body:`<p>${T('AI reads words from textbook photos and writes short texts. It needs your own provider key.','ИИ находит слова на фото учебника и пишет короткие тексты. Для этого нужен ваш ключ провайдера.')}</p><div class="gap">${keyForm('')}</div><p class="foot gap2">${T('The key stays in this iPhone’s Keychain. You can add words by hand without it.','Ключ хранится в Связке ключей этого iPhone. Вводить слова вручную можно и без него.')}</p>`,
  foot:B('p',T('Check and save','Проверить и сохранить'),'today-empty')+B('q',T('Skip for now','Пока пропустить'),'today-empty')}));

/* ---------- Today ---------- */
const TD='Today';
add(TD,'today','Cards due', () => page({nav:false, tab:0, large:T('Today','Сегодня'),
  body:`<section class="strip"><p class="n">${T('24 cards','24 карточки')}</p><p>${T('to review, 8 of them new','к повторению, из них 8 новых')}</p><div class="gap6">${B('p',T('Review','Повторять'),'review-q')}</div></section>
  <h2>${T('Review one lesson','Повторить один параграф')}</h2><div class="list">${li(L3,{c:'ut',v:14,to:'review-q'})}${li(L2,{c:'ut',v:7,to:'review-q'})}${li(L1,{c:'ut',v:3,to:'review-q'})}</div>`}));
add(TD,'today-empty','No lessons yet', () => page({nav:false, tab:0, large:T('Today','Сегодня'), body:empty(T('Start with a page from your textbook','Начните со страницы учебника'),T('Take a photo of a lesson. Its words will be ready to review in a couple of minutes.','Сфотографируйте параграф, и через пару минут его слова можно будет повторять.')), foot:B('p',T('Photograph a lesson','Сфотографировать параграф'),'photos','cam')+B('q',T('Enter words by hand','Ввести слова вручную'),'manual')}));
add(TD,'today-done','All done', () => page({nav:false, tab:0, large:T('Today','Сегодня'), body:empty(T('All done for today','На сегодня всё'),T('Tomorrow: 17 cards.','Завтра — 17 карточек.'))+`<h2>${T('Practice before class','Потренироваться перед уроком')}</h2><div class="list">${li(L3,{to:'exercises'})}${li(L2,{to:'exercises'})}</div>`}));

/* ---------- Lessons ---------- */
const LS='Lessons', plusB = IB('plus',T('New lesson','Новый параграф'),'new');
const lessons = over => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), over,
  body:`<div class="list">${li(two(T('Draft','Черновик'),T('3 photos, not sent yet','3 фото, ещё не отправлены')),{ic:'pic',to:'photos'})}${li(two(L3,T('17 words, 2 texts','17 слов, 2 текста')),{to:'lesson'})}${li(two(L2,T('23 words','23 слова')),{to:'lesson'})}${li(two(L1,T('15 words, 1 text','15 слов, 1 текст')),{to:'lesson'})}</div>`});
add(LS,'lessons','Lesson list with a draft', () => lessons());
add(LS,'lessons-empty','Empty list', () => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body:empty(T('No lessons yet','Пока нет параграфов'),T('A lesson holds the words from one part of your textbook.','Параграф хранит слова из одного урока учебника.')), foot:B('p',T('New lesson','Новый параграф'),'new')}));
add(LS,'new','New lesson: source', () => lessons(sheet(`<p class="t">${T('New lesson','Новый параграф')}</p><div class="gap2">${li(T('Take a photo','Сделать фото'),{ic:'cam',to:'photos'})}${li(T('Choose from library','Выбрать из галереи'),{ic:'pic',to:'photos'})}${li(T('Enter words by hand','Ввести слова вручную'),{ic:'pen',to:'manual'})}</div>`)));
const seg = n => `<div class="seg gap" role="tablist"><button role="tab" class="${n?'':'on'}"${go('lesson')}>${T('Words','Слова')} · 17</button><button role="tab" class="${n?'on':''}"${go('lesson-texts')}>${T('Texts','Тексты')} · 2</button></div>`;
const lesson = (over) => page({left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), over, large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(0)}<div class="gap2">${W.map(w=>wrow(w)).join('')}</div>`});
add(LS,'lesson','Lesson: words', () => lesson());
add(LS,'lesson-texts','Lesson: texts', () => page({left:back(T('Lessons','Параграфы'),'lessons'), right:IB('more',T('Lesson actions','Действия с параграфом'),'lesson-menu'), large:L3,
  body:`<div class="row2">${B('p',T('Review 14','Повторять 14'),'review-q')}${B('s',T('Exercises','Упражнения'),'exercises')}</div>${seg(1)}<div class="gap2">${li(`<span class="w">${TITLE}</span><br><span class="sub">${T('Short, 12 of 17 words','Короткий, 12 из 17 слов')}</span>`,{to:'text'})}${li(`<span class="w">Pagi yang terlambat</span><br><span class="sub">${T('Medium, 17 of 17 words','Средний, 17 из 17 слов')}</span>`,{to:'text'})}</div>${B('q',T('New text','Новый текст'),'text-new','plus')}`}));
const editor = (o={}) => sheet(`<div class="nav" style="padding:0">${cancel('lesson')}<h1>${T('Word','Слово')}</h1>${nb(T('Done','Готово'),'lesson',1)}</div>${field('Bahasa Indonesia',W[0][0],{w:1})}${field(T('Russian, main','Русский, основной'),o.miss?'':W[0][1].RU,o.miss?{err:T('Without it, this word is skipped in Recall','Без него слово не попадёт во «Вспоминание»')}:{})}${field('English',W[0][1].EN)}${field(T('Note','Заметка'),'',{ph:T('Optional','Необязательно')})}<p class="foot gap2">${T('Editing does not reset progress.','Правка не сбрасывает прогресс.')}</p>${B('d',T('Delete word','Удалить слово'),'word-delete')}`);
add(LS,'lesson-menu','Lesson actions', () => lesson(sheet(`<p class="t">${L3}</p><div class="gap2">${li(T('Add words from a photo','Добавить по фото'),{ic:'cam',to:'photos'})}${li(T('Add a word','Добавить слово'),{ic:'plus',to:'word-edit'})}${li(T('Rename','Переименовать'),{ic:'pen',to:'lesson'})}</div>${B('d',T('Delete lesson','Удалить параграф'),'lesson-delete')}`)));
add(LS,'lesson-delete','Delete a lesson', () => lesson(alert_(T('Delete this lesson?','Удалить параграф?'),T('Its 17 words, 2 texts and review progress will be deleted.','Удалятся 17 слов, 2 текста и прогресс повторения.'),B('d',T('Delete','Удалить'),'lessons')+B('q',T('Cancel','Отмена'),'lesson'))));
add(LS,'word-edit','Edit a word', () => lesson(editor()));
add(LS,'word-edit-missing','Main translation missing', () => lesson(editor({miss:1})));
add(LS,'word-delete','Delete confirmation', () => lesson(alert_(T(`Delete “${W[0][0]}”?`,`Удалить «${W[0][0]}»?`),T('Its cards and review progress will be deleted too.','Его карточки и прогресс повторения тоже удалятся.'),B('d',T('Delete','Удалить'),'lesson')+B('q',T('Cancel','Отмена'),'lesson'))));
add(LS,'manual','Lesson by hand', () => page({left:cancel('lessons'), title:T('New lesson','Новый параграф'), body:field(T('Lesson name','Название параграфа'),'',{ph:T('For example, Lesson 4','Например, Урок 4')})+`<h2>${T('Words','Слова')}</h2><p class="sub">${T('Add the first word to save the lesson.','Добавьте первое слово, чтобы сохранить параграф.')}</p>${B('q',T('Add a word','Добавить слово'),'word-edit','plus')}`, foot:B('off',T('Save','Сохранить'))}));

/* ---------- Photo to words ---------- */
const PH='Photo to words';
add(PH,'photos','Photos of the draft', () => page({left:nb(T('Close','Закрыть'),'lessons'), title:T('Photos','Фото'),
  body:`<p class="sub">${T('Up to 4 photos. Crop them so only the lesson is left.','До 4 фото. Обрежьте лишнее, чтобы остался только параграф.')}</p><div class="shots gap">${[0,1,2].map(n=>`<div class="shot">${paper(n)}<div class="acts">${IB('crop',T('Crop photo ','Обрезать фото ')+(n+1),'crop')}${IB('bin',T('Delete photo ','Удалить фото ')+(n+1))}</div></div>`).join('')}<div><button class="addp"${go('new')}>${I('plus')}${T('Add a photo','Ещё фото')}</button></div></div>`, foot:B('p',T('Next','Дальше'),'ai-first')}));
add(PH,'crop','Crop', () => page({left:cancel('photos'), title:T('Crop','Обрезка'), right:nb(T('Done','Готово'),'photos',1), body:`<div style="position:relative;margin:auto 0">${paper(0).replace('class="paper"','class="paper" style="font-size:17px"')}<div style="position:absolute;inset:7% 5% 22%;border:3px solid var(--strip);box-shadow:0 0 0 400px var(--scrim)"></div></div>`, foot:`<p class="sub center">${T('Drag the corners','Потяните за углы')}</p>`}).replace('<main','<main style="overflow:hidden"'));
const sendBody = data => `<p>${T(`We will send this to <b>${PROV}</b>, model <b>${MODEL}</b>.`,`Отправим в <b>${PROV}</b>, модель <b>${MODEL}</b>.`)}</p>${data}<p class="sub gap6">${T('The data goes to the provider under its own terms. OpenPagelex has no server of its own.','Данные уйдут провайдеру по его условиям. У OpenPagelex нет своего сервера.')}</p>`;
const sendFoot = (ok, no) => B('p',T('Send','Отправить'),ok)+B('q',T('Cancel','Отмена'),no);
const LG = `<h2>${T('Languages','Языки')}</h2><p>Bahasa Indonesia → Русский, English</p>`;
const send = over => page({title:T('What the AI will get','Что уйдёт в ИИ'), over, body:sendBody(`<h2>${T('3 photos','3 фото')}</h2><div class="thumbs">${[0,1,2].map(paper).join('')}</div>${LG}<h2>${T('Instructions','Инструкция')}</h2><p>${T('Find the words and phrases, translate them and suggest a lesson name.','Найти слова и выражения, перевести их и предложить название параграфа.')}</p>`), foot:sendFoot('reading','photos')});
add(PH,'ai-first','One-time AI notice', () => send(sheet(`<p class="t">${T('Before your first photo','Перед первой отправкой')}</p><p class="gap2">${T('The provider will receive photos of your textbook pages and may keep them under its own rules.','Провайдер получит фото страниц учебника и может хранить их по своим правилам.')}</p><p class="gap2">${T('You will see what is being sent every time.','Каждый раз перед отправкой вы увидите, что именно уходит.')}</p><div class="gap">${B('p',T('Got it','Понятно'),'send')}</div>`)));
add(PH,'send','What will be sent', () => send());
add(PH,'reading','Recognition in progress', () => page({body:`<div class="mid0"><div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div><p class="t gap6">${T('Finding words in 3 photos','Ищем слова на 3 фото')}</p><p class="sub">${T('This can take a minute. If you leave, the photos stay in the draft.','Это может занять минуту. Если выйти, фото останутся в черновике.')}</p><div class="bar gap6" role="progressbar"><i style="width:45%"></i></div></div>`, foot:B('q',T('Cancel','Отмена'),'photos')}));
const tag = (k, ic, s) => `<span class="tagline ${k}">${I(ic)}${s}</span>`;
const check = (top='') => page({left:nb(T('Close','Закрыть'),'lessons'), title:T('Check the words','Проверьте слова'),
  body:top+field(T('Lesson name','Название параграфа'),L3)+`<div class="row2 gap" style="align-items:center"><span class="g hl" style="flex:1">${T('18 words','18 слов')}</span>${nb(T('2 to check','Проверить 2'),'word-edit',1)}</div><div class="list">${wrow(W[0])}${wrow(W[6],{tag:tag('warn','warn',T('AI is not sure','ИИ не уверен'))})}${wrow(W[4],{c:'off0',tag:tag('','book',T('Already in “Lesson 1”','Уже есть в «Урок 1»')),end:`<button class="ib" role="switch" aria-checked="false" aria-label="${T('Add anyway','Всё равно добавить')}"><i class="sw"></i></button>`})}${wrow(W[1])}${wrow(W[2])}${wrow(W[3])}</div>${B('q',T('Add a word','Добавить слово'),'word-edit','plus')}`, foot:B('p',T('Save 17 words','Сохранить 17 слов'),'lesson')});
add(PH,'check','Check the result', () => check());
add(PH,'check-partial','Partial answer', () => check(note('w0','warn',T('Not everything was recognized. Check against the textbook.','Распознано не всё — проверьте по учебнику.'))));
const fail = (t, s, f) => page({left:nb(T('Close','Закрыть'),'lessons'), body:`<div class="mid0"><div class="thumbs" style="justify-content:center">${[0,1,2].map(paper).join('')}</div><p class="t gap6">${t}</p><p class="sub">${s}</p></div>`, foot:f});
const kept = T(' Your photos are saved in the draft.',' Фото сохранены в черновике.');
const again = B('p',T('Try again','Повторить'),'reading');
add(PH,'no-words','No words found', () => fail(T('No words found','Не удалось найти слова'),T('Lay the page flat, add light and move closer so the text is larger.','Положите страницу ровно, добавьте света и снимите крупнее.'),B('p',T('Retake','Переснять'),'photos','cam')+B('q',T('Enter by hand','Ввести вручную'),'manual')));
add(PH,'err-offline','No network', () => fail(T('No internet connection','Нет сети'),T('Connect to the internet and try again.','Подключитесь к интернету и повторите.')+kept,again));
add(PH,'err-key','Invalid key', () => fail(T('The key was not accepted','Неверный ключ'),T(`${PROV} rejected the key. Check it in settings.`,`${PROV} не принял ключ. Проверьте его в настройках.`)+kept,B('p',T('Open AI settings','Открыть настройки ИИ'),'ai')+B('q',T('Try again','Повторить'),'reading')));
add(PH,'err-limit','Provider limit', () => fail(T('Provider limit reached','Превышен лимит у провайдера'),T('Wait and try again, or check your balance with the provider.','Повторите позже или проверьте баланс у провайдера.')+kept,again));
add(PH,'err-timeout','Provider did not answer', () => fail(T('The provider did not answer','Провайдер не ответил'),T('Try again in a minute.','Повторите через минуту.')+kept,again));
add(PH,'no-key','No AI key', () => fail(T('An AI key is needed','Нужен ключ ИИ'),T('Add your provider key and the AI will read the words from your photos.','Добавьте ключ провайдера, и ИИ найдёт слова на фото.')+kept,B('p',T('Add a key','Добавить ключ'),'ai')+B('q',T('Enter by hand','Ввести вручную'),'manual')));

/* ---------- Review ---------- */
const RV='Review';
const prog = (n, m) => `<div class="bar" role="progressbar" aria-label="${n}/${m}"><i style="width:${n/m*100}%"></i></div>`;
const rev = (n, kind, body, foot) => page({left:IB('x',T('End session','Закончить'),'today'), title:kind, right:`<span class="sub" style="padding-right:8px">${T(`${n} of 24`,`${n} из 24`)}</span>`, body:prog(n,24)+body, foot});
const cover = to => `<button class="strip cover"${go(to)}>${T('Show answer','Показать ответ')}</button>`;
const grade = `<div class="row2">${B('s',T('Forgot','Не помню'),'review-recall')}${B('p',T('Remembered','Помню'),'review-recall')}</div>`;
const ask = (h) => `<div class="ask">${h}</div>`;
const K1=T('Recognize','Узнавание'), K2=T('Recall','Вспоминание'), K3=T('Listen','На слух');
add(RV,'review-q','Recognize: question', () => rev(6,K1,ask(`<p class="wx">${W[6][0]}</p>${SAY()}`)+cover('review-a')));
add(RV,'review-a','Recognize: answer', () => rev(6,K1,ask(`<p class="wx">${W[6][0]}</p>${SAY()}`)+`<div class="ans">${TR(W[6][1],1)}<p class="sub gap">${T('Note: ','Заметка: ')+NOTE}</p></div>`,grade));
add(RV,'review-recall','Recall: question', () => rev(7,K2,ask(`<p class="t" style="font-size:1.8rem">${W[0][1].RU}</p><p class="sub gap2">${W[0][1].EN}</p>`)+cover('review-recall-a')));
add(RV,'review-recall-a','Recall: answer', () => rev(7,K2,ask(`<p class="t" style="font-size:1.8rem">${W[0][1].RU}</p><p class="sub gap2">${W[0][1].EN}</p>`)+`<div class="ans center"><p class="wx">${W[0][0]}</p>${SAY()}</div>`,grade));
add(RV,'review-listen','Listen: question', () => rev(8,K3,`${ask(`<button class="say" aria-label="${T('Play again','Послушать ещё раз')}">${I('say')}</button><p class="sub">${T('What does this word mean?','Что значит это слово?')}</p>`)}`+cover('review-listen-a')));
add(RV,'review-listen-a','Listen: answer', () => rev(8,K3,ask(`<p class="wx">${W[5][0]}</p>${SAY()}`)+`<div class="ans">${TR(W[5][1],1)}</div>`,grade));
add(RV,'review-stress','Other script, long words, 4 hints', () => rev(9,K1,ask(`<p class="wx" dir="auto">مظلة المطر الكبيرة</p>${SAY()}`)+`<div class="ans">${TR({RU:'достопримечательность',DE:'Regenschirmständerabdeckung',EN:'a large umbrella that you keep by the door',KA:'დიდი ქოლგა'},1)}</div>`,grade));
add(RV,'review-end','Session finished', () => page({body:empty(T('Done for today','На сегодня всё'),T('24 cards reviewed. Tomorrow: 17.','Повторили 24 карточки. Завтра — 17.')), foot:B('p',T('Finish','Готово'),'today-done')}));

/* ---------- Exercises ---------- */
const EX='Exercises';
const off = (a, b) => `<div class="li" aria-disabled="true"><span class="g sub">${a}<br>${b}</span></div>`;
const exlist = (nv, few) => page({left:back(T('Lesson','Параграф'),'lesson'), large:T('Exercises','Упражнения'), body:`<p class="sub">${L3}. ${few?T('All 3 words','Все 3 слова'):T('All 17 words','Все 17 слов')} ${T('in random order. Review dates do not change.','в случайном порядке. Расписание повторения не меняется.')}</p><div class="list gap">${few?off(T('Choose the translation','Выбор перевода'),T('Needs at least 4 words in the app','Нужно хотя бы 4 слова в приложении')):li(two(T('Choose the translation','Выбор перевода'),T('A word and 4 options','Слово и 4 варианта')),{to:'ex-choice'})}${li(two(T('Spelling','Написание'),T('See the translation, type the word','По переводу ввести слово')),{to:'ex-spell'})}${nv?off(T('Dictation','Диктант'),T('No voice for Bahasa Indonesia on this iPhone','На iPhone нет голоса для Bahasa Indonesia')):li(two(T('Dictation','Диктант'),T('Listen and type the word','Услышать и ввести слово')),{to:'ex-dict'})}</div>${nv?B('q',T('How to add a voice','Как установить голос'),'no-voice'):''}`});
add(EX,'exercises','Choose an exercise', () => exlist());
add(EX,'exercises-no-voice','Dictation without a voice', () => exlist(1));
add(EX,'exercises-few','Fewer than 4 words', () => exlist(0, 1));
const ex = (n, b, f) => page({left:IB('x',T('End exercise','Закончить'),'lesson'), right:`<span class="sub" style="padding-right:8px">${T(`${n} of 17`,`${n} из 17`)}</span>`, body:prog(n,17)+b, foot:f});
const next = B('p',T('Next','Дальше'),'ex-result');
const opt = (s, k='', ic='') => `<button class="opt ${k}"${go('ex-choice-wrong')}><span class="g">${s}</span>${ic?I(ic):''}</button>`;
const q1 = () => ask(`<p class="wx">${W[2][0]}</p>${SAY()}`);
add(EX,'ex-choice','Choice: question', () => ex(4,q1()+opt(W[3][1].RU)+opt(W[2][1].RU)+opt(W[5][1].RU)+opt(W[6][1].RU),'<div style="height:var(--button)"></div>'));
add(EX,'ex-choice-wrong','Choice: mistake', () => ex(4,q1()+opt(W[3][1].RU,'no','x')+opt(W[2][1].RU,'ok','ok')+opt(W[5][1].RU)+opt(W[6][1].RU),next));
const q2 = (v, top) => `<div class="center gap6">${top}</div>`+`<label class="field gap6"><span>Bahasa Indonesia</span><input class="w" value="${v}" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="${T('Type the word','Введите слово')}"></label>`;
const Z = () => `<p class="t" style="font-size:1.8rem">${W[4][1].RU}</p>`;
add(EX,'ex-spell','Spelling: input', () => ex(9,q2(W[4][0].slice(0,-1),Z()),B('p',T('Check','Проверить'),'ex-spell-wrong')));
add(EX,'ex-spell-wrong','Spelling: mistake', () => ex(9,q2(TYPO,Z()).replace('class="field','class="field err')+`<div class="note b0 gap">${I('x')}<span>${T('Correct answer:','Правильно:')}<br><span class="wl">${W[4][0]}</span></span></div>`,next));
add(EX,'ex-spell-right','Spelling: correct', () => ex(9,q2(W[4][0],Z())+`<div class="note g0 gap">${I('ok')}<span>${T('Correct','Верно')}</span></div>`,next));
add(EX,'ex-dict','Dictation', () => ex(2,`<button class="say" aria-label="${T('Play again','Послушать ещё раз')}">${I('say')}</button>`+q2('',''),B('off',T('Check','Проверить'),'ex-spell-wrong')));
add(EX,'ex-result','Result', () => page({title:T('Spelling','Написание'), large:T('14 of 17 correct','Верно 14 из 17'), body:`<h2 style="margin-top:0">${T('Mistakes','Ошибки')}</h2><div class="list">${[4,3,6].map(i=>wrow(W[i])).join('')}</div>`, foot:B('p',T('Finish','Готово'),'lesson')+B('q',T('Start over','Пройти ещё раз'),'exercises')}));

/* ---------- Texts ---------- */
const TX='AI texts';
add(TX,'text-new','Length', () => page({left:cancel('lesson-texts'), title:T('New text','Новый текст'), body:`<p>${T('The AI will write a text using the words from this lesson.','ИИ напишет текст со словами этого параграфа.')}</p><h2>${T('Length','Длина')}</h2><div role="radiogroup"><button class="opt sel" role="radio" aria-checked="true"><span class="g">${two(T('Short','Короткий'),T('About 80 words','Около 80 слов'))}</span>${I('ok','ti')}</button><button class="opt" role="radio" aria-checked="false"><span class="g">${two(T('Medium','Средний'),T('About 200 words','Около 200 слов'))}</span></button></div>`, foot:B('p',T('Next','Дальше'),'text-send')}));
add(TX,'text-send','What will be sent', () => page({title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${T('17 words with translations','17 слов с переводом')}</h2><div class="list">${W.slice(0,5).map(w=>`<div class="li" style="min-height:44px;padding:8px 0"><span class="g w">${w[0]}</span><span class="v">${w[1].RU}</span></div>`).join('')}</div>${B('q',T('Show all 17','Показать все 17'))}<h2 style="margin-top:8px">${T('Languages and length','Языки и длина')}</h2><p>Bahasa Indonesia → Русский, ${T('short','короткий')}</p>`), foot:sendFoot('text-writing','lesson-texts')}));
add(TX,'text-writing','Writing', () => page({body:`<div class="mid0"><i class="strip0"></i><p class="t">${T('Writing a text','Пишем текст')}</p><p class="sub">${T('This can take a minute.','Это может занять минуту.')}</p><div class="bar gap6" role="progressbar"><i style="width:45%"></i></div></div>`, foot:B('q',T('Cancel','Отмена'),'lesson-texts')}));
const m = (w, on) => `<mark class="${on?'on':''}" role="button" tabindex="0"${go('text-word')}>${w}</mark>`;
const story = on => `<p class="read">Pagi ini ${m(W[5][0])} gelap. Rina ${m(W[3][0])} bangun dan lupa membawa ${m(W[0][0],on)}. Ia ${m(W[2][0])} ke pasar dengan sepeda. Di jalan, ${m(W[1][0])} turun dan Rina ${m(W[6][0])}. Seorang nenek membuka ${m(W[4][0])} dan memanggilnya. “Masuk dulu,” kata nenek itu. Mereka minum teh sampai ${m(W[1][0])} berhenti.</p>`;
const text = (o={}) => page({left:back(T('Texts','Тексты'),'lesson-texts'), right:SAY(), over:o.over, body:`<h1 class="wl" style="margin-bottom:8px">${TITLE}</h1><p class="sub" style="margin-bottom:16px">${T('12 of 17 words used','Использовано 12 из 17 слов')}</p>${story(o.on)}${o.tr?`<div class="list gap6" style="padding-top:16px"><p>Этим утром небо тёмное. Рина проспала и забыла взять зонт. Она отправилась на рынок на велосипеде. По дороге пошёл дождь, и Рина промокла. Бабушка открыла окно и позвала её. «Зайди сначала», — сказала она. Они пили чай, пока дождь не закончился.</p></div>`:''}`,
  foot:o.saved?`<div class="row2">${B('s',o.tr?T('Hide translation','Скрыть перевод'):T('Translation','Перевод'),o.tr?'text':'text-translation')}${B('d',T('Delete','Удалить'),'lesson-texts')}</div>`:B('p',T('Save to lesson','Сохранить в параграф'),'text')+`<div class="row2">${B('s',T('Translation','Перевод'),'text-translation')}${B('s',T('Rewrite','Заново'),'text-send')}</div>`});
add(TX,'text-draft','New text, not saved', () => text());
add(TX,'text','Saved text', () => text({saved:1}));
add(TX,'text-word','Tap on a word', () => text({saved:1,on:1,over:`<div class="ov" style="background:none"><div class="sheet"><div class="row2" style="align-items:center"><p class="wl" style="flex:1">${W[0][0]}</p>${SAY()}${IB('x',T('Close','Закрыть'),'text')}</div>${TR(W[0][1])}</div></div>`}));
add(TX,'text-translation','Translation', () => text({saved:1,tr:1}));

/* ---------- Settings ---------- */
const ST='Settings';
const settings = over => page({grouped:true, nav:false, tab:2, over, large:T('Settings','Настройки'), body:`<div class="grp">${li(T('Learning','Изучаемый язык'),{v:'Bahasa Indonesia',to:'locked'})}${li(T('Translations','Языки перевода'),{v:'Русский, English',to:'hints'})}${li(T('App language','Язык приложения'),{v:T('System','Как в системе'),to:'settings'})}</div>
  <h2>${T('Review','Повторение')}</h2><div class="grp">${li(T('New cards per day','Новых карточек в день'),{v:20,to:'settings'})}</div><h2>${T('AI','ИИ')}</h2><div class="grp">${li(T('Provider and key','Провайдер и ключ'),{v:PROV,to:'ai'})}</div>
  <h2>${T('Backup','Резервная копия')}</h2><div class="grp">${li(T('Export to a file','Экспорт в файл'),{ic:'up',to:'settings'})}${li(T('Restore from a file','Восстановить из файла'),{ic:'down',to:'import'})}</div><p class="foot">${T('Last export: December 20. The AI key and photos are not included.','Последний экспорт: 20 декабря. Ключ ИИ и фото в файл не входят.')}</p>`});
add(ST,'settings','Settings', () => settings());
add(ST,'locked','Learning language is locked', () => settings(alert_(T('This language can’t be changed yet','Сейчас этот язык нельзя сменить'),T('You already have lessons in Bahasa Indonesia. The language can only be changed while there are no lessons.','У вас есть параграфы на Bahasa Indonesia. Сменить язык можно, только пока параграфов нет.'),B('q',T('OK','Понятно'),'settings'))));
const hints = over => page({grouped:true, over, left:back(T('Settings','Настройки'),'settings'), large:T('Translations','Языки перевода'), body:`<div class="grp">${hintRows(true)}</div><p class="foot">${T('The first language is the main one. In a new language, translations start empty and are filled in by hand.','Первый язык — основной. У нового языка переводы пустые, их нужно заполнить вручную.')}</p>${B('q',T('Add a language','Добавить язык'),'hint-add','plus')}`});
add(ST,'hints','Hint languages', () => hints());
add(ST,'hint-add','Add a hint language', () => page({left:cancel('hints'), title:T('Add a language','Добавить язык'), body:langList()}));
add(ST,'hint-delete','Remove a hint language', () => hints(alert_(T('Remove English?','Удалить английский?'),T('All translations into English will be deleted.','Все переводы на английский удалятся.'),B('d',T('Remove','Удалить'),'hints')+B('q',T('Cancel','Отмена'),'hints'))));
const ai = (o) => page({grouped:true, left:back(T('Settings','Настройки'),'settings'), large:T('AI','ИИ'), body:keyForm(o.v,o.err)+(o.ok?`<div class="gap">${note('g0','ok',T('The key works','Ключ работает'))}</div>`:'')+`<div class="gap">${B('s',T('Check key','Проверить ключ'))}${B('d',T('Delete key','Удалить ключ'))}</div><p class="foot gap2">${T('The key stays in the Keychain and is sent only to the chosen provider.','Ключ хранится в Связке ключей и уходит только выбранному провайдеру.')}</p>`});
add(ST,'ai','AI key saved and checked', () => ai({v:'•••• 4f7Q',ok:1}));
add(ST,'ai-bad','AI key rejected', () => ai({v:'•••• 4f7Q',err:T('The provider rejected this key. Paste it again.','Провайдер не принял ключ. Вставьте его ещё раз.')}));
add(ST,'import','Restore confirmation', () => settings(sheet(`<p class="t">${T('Replace everything with this copy?','Заменить всё этой копией?')}</p><div class="gap2">${li(T('Copy made','Копия от'),{v:T('December 20, 2026','20 декабря 2026')})}${li(T('Lessons','Параграфы'),{v:3})}${li(T('Words','Слова'),{v:55})}</div><p class="gap">${T('Everything now in the app will be deleted. You can’t undo this.','Всё, что сейчас есть в приложении, удалится. Отменить это нельзя.')}</p><div class="gap">${B('s bad',T('Replace','Заменить'),'settings')}${B('q',T('Cancel','Отмена'),'settings')}</div>`)));
add(ST,'import-error','Restore failed', () => settings(alert_(T('Can’t open this file','Не получилось открыть файл'),T('It is damaged or is not an OpenPagelex copy. Your data has not changed.','Он повреждён или это не копия OpenPagelex. Ваши данные не изменились.'),B('q',T('Choose another file','Выбрать другой файл'),'import')+B('q',T('Close','Закрыть'),'settings'))));
add(ST,'import-newer','Copy from a newer version', () => settings(alert_(T('This copy needs a newer app','Нужна новая версия приложения'),T('The copy was made in a newer version of OpenPagelex. Update the app and try again. Your data has not changed.','Копия сделана в более новой версии OpenPagelex. Обновите приложение и повторите. Ваши данные не изменились.'),B('q',T('OK','Понятно'),'settings'))));
add(ST,'no-voice','No system voice', () => page({left:back(T('Back','Назад'),'exercises-no-voice'), large:T('Add a voice','Как установить голос'), body:`<p>${T('This iPhone has no Bahasa Indonesia voice, so Listen cards and Dictation are off.','На iPhone нет голоса для Bahasa Indonesia, поэтому карточки «На слух» и «Диктант» выключены.')}</p><ol class="gap">${[T('Open iPhone Settings.','Откройте Настройки iPhone.'),T('Go to Accessibility and find the spoken content section.','Зайдите в «Универсальный доступ» и найдите раздел озвучивания текста.'),T('Open Voices, choose Bahasa Indonesia and download a voice.','Откройте «Голоса», выберите Bahasa Indonesia и загрузите голос.'),T('Come back here. Audio will turn on by itself.','Вернитесь сюда. Озвучка включится сама.')].map(s=>`<li>${s}</li>`).join('')}</ol>`}));

/* ---------- Edge data: the same screens with the longest texts ---------- */
const word40 = 'mempertanggungjawabkankeberlangsungannya', wordRu40 = 'водогрязеторфопарафинолечебницастроитель', word40En = 'counterinterdisciplinaryrepresentational';
const phrase80 = 'payung besar yang selalu berdiri di dekat pintu agar tidak lupa saat hujan turun', phraseRu80 = 'огромный зонт, который всегда стоит у двери, чтобы не забыть перед летним ливнем', phrase80En = 'a big umbrella that always stands by the door so nobody forgets it when it rains';
const fill = (w, tr) => ({W:W.map(() => [w, tr]), L3:w, TITLE:w, NOTE:tr.RU, TYPO:w.slice(0,-2) + w.slice(-1)});
const withData = (d, f) => () => { const keep = [W,L3,TITLE,NOTE,TYPO]; ({W,L3,TITLE,NOTE,TYPO} = d); try { return f(); } finally { [W,L3,TITLE,NOTE,TYPO] = keep; } };
const EDGE = ['today','lessons','lesson','lesson-texts','lesson-menu','word-edit','word-delete','check','review-q','review-a','review-recall','review-recall-a','review-listen-a','exercises','ex-choice','ex-choice-wrong','ex-spell','ex-spell-wrong','ex-result','text-send','text','text-word'].map(id => S.find(s => s.id === id));
for (const [g, id, d] of [['Edge data: 40-letter word','word40',fill(word40,{RU:wordRu40,EN:word40En})],['Edge data: 80-character phrase, 4 hint languages','phrase80',fill(phrase80,{RU:phraseRu80,EN:phrase80En,AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر',JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'})]])
  EDGE.forEach(s => add(g, `${id}-${s.id}`, s.name, withData(d, s.f)));
[word40,wordRu40,word40En].forEach(w => console.assert(w.length === 40, 'not 40', w.length, w));
[phrase80,phraseRu80,phrase80En].forEach(w => console.assert(w.length === 80, 'not 80', w.length, w));

/* ---------- runtime ---------- */
const root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
const paint = () => root.dataset.theme = q.get('theme') || (dark.matches ? 'dark' : 'light');
paint(); dark.onchange = paint;
root.lang = ru ? 'ru' : 'en';
root.style.fontSize = 17 * (+q.get('scale') || 1) + 'px';
const all = q.get('view') === 'all', one = S.find(s => s.id === q.get('screen')) || S.find(s => s.id === 'today');
const url = o => { const n = new URLSearchParams(q); for (const k in o) o[k] ? n.set(k, o[k]) : n.delete(k); return '?' + n; };
const pick = (label, key, opts) => `<div role="group" aria-label="${label}">${opts.map(([v, t]) => `<a href="${url({[key]:v})}" data-key="${key}" data-v="${v}"${(q.get(key) || '') === v ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const panel = `<nav class="viewer" aria-label="${T('Prototype viewer','Просмотр прототипа')}">${pick(T('Screens','Экраны'),'view',[['',T('One screen','Один экран')],['all',T('All screens','Все экраны')]])}${pick(T('Theme','Тема'),'theme',[['','System'],['light','Light'],['dark','Dark']])}${pick(T('Language','Язык'),'lang',[['','RU'],['en','EN']])}${pick(T('Text size','Размер шрифта'),'scale',[['',T('Regular text','Обычный шрифт')],['1.5',T('Large text','Крупный шрифт')]])}</nav>`;
document.body.innerHTML = panel + (all ? `<div class="gal">${S.map((s,i)=>`${i&&S[i-1].g===s.g?'':`<h2>${s.g}</h2>`}<figure id="${s.id}"><figcaption><a href="${url({view:'',screen:s.id})}">${s.name}</a> <span class="foot">${s.id}</span></figcaption>${s.f()}</figure>`).join('')}</div>` : one.f());
if (all && q.get('screen')) document.getElementById(one.id).scrollIntoView();
document.addEventListener('click', e => {
  const v = e.target.closest('.viewer a');
  if (v && all) { // keep the place in the gallery: remember the current screen or the first visible one
    const f = [document.getElementById(one.id), ...document.querySelectorAll('figure')].find(f => { const r = f.getBoundingClientRect(); return r.bottom > innerHeight / 2 && r.top < innerHeight; });
    if (scrollY > 200 && f) { e.preventDefault(); location = url({screen:f.id, [v.dataset.key]:v.dataset.v}); }
    return;
  }
  const b = e.target.closest('[data-go]'); if (!b) return;
  if (all) return document.getElementById(b.dataset.go).scrollIntoView({behavior:'smooth',inline:'center'});
  const to = url({screen:b.dataset.go});
  if (b.matches('.cover')) { b.closest('.phone').classList.add('go'); setTimeout(() => location = to, 220); } else location = to;
});
// self-check: every link leads to a real screen
document.querySelectorAll('[data-go]').forEach(b => console.assert(S.some(s => s.id === b.dataset.go), 'dead link', b.dataset.go));
