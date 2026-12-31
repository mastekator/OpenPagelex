/* OPL-180. Pages of a lesson from a PDF: the third row of the panel, opening a file, choosing pages, what can go wrong.
   At most four pictures go to the AI at a time. The four slots above the button show them: what the draft has already, what is marked, what is free. */
P.pdf = '<path d="M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h4"/>'; P.pages = '<path d="M8 3h7l4 4v10H8zM15 3v4h4M5 7v14h10M11 11h5M11 14h3"/>'; P.hash = '<path d="M9 4 7 20M17 4l-2 16M4 9h16M4 15h16"/>';
const P180 = [T('1. Where pages come from','1. Откуда взять страницы'), T('2. The file opens','2. Файл открывается'), T('3. Choosing pages','3. Выбор страниц'), T('4. Pages in the draft','4. Страницы в черновике'), T('5. When it did not work','5. Когда не получилось'), T('6. Edge cases','6. Крайние случаи')];
const MAX = 4, FROMPDF = T('Choose from a PDF','Выбрать из PDF'), PAGES = T('Add pages','Добавить страницы'), MOREP = T('Add more','Добавить ещё'), FROMPAGES = T('Add words from pages','Добавить слова со страниц'), TAKE = T('Take a photo','Сделать фото');
const pagesN = n => T(`${n}\u00a0${n === 1 ? 'page' : 'pages'}`, `${n}\u00a0${plural(n,'страница','страницы','страниц')}`);
const addN = n => n ? T(`Add ${pagesN(n)}`, `Добавить ${n}\u00a0${plural(n,'страницу','страницы','страниц')}`) : T('Add','Добавить');

/* ---------- files. Everything in them is made up ---------- */
const FILES180 = {
  book:{name:'Payung Biru 2.pdf', pages:500, sub:T('500 pages, 200 MB','500 страниц, 200 МБ')},
  odd:{name:'Payung Biru 1, scan.pdf', pages:9, sub:T('9 pages: spread, landscape, blank, broken','9 страниц: разворот, лежачая, пустая, битая'), odd:{2:'spread', 3:'wide', 4:'blank', 5:'broken'}},
  one:{name:'Kosakata.pdf', pages:1, sub:T('1 page','1 страница')},
  lock:{name:'Kunci jawaban.pdf', sub:T('Has a password','С паролем'), fail:'f-lock'},
  bad:{name:'Latihan.pdf', sub:T('Damaged','Повреждён'), fail:'f-bad'},
  cloud:{name:'Payung Biru 3.pdf', sub:T('In the cloud, no internet','В облаке, сети нет'), fail:'f-cloud'},
  name:{name:'Belajar bahasa sehari-hari untuk perjalanan jauh, buku kerja kedua, edisi baru.pdf', pages:24},
  solid:{name:'pertanggungjawabankeberlangsunganbelajar.pdf', pages:24},
  ar:{name:'كتاب المظلة الزرقاء، الجزء الثاني.pdf', pages:120, ar:1},
  thousand:{name:'Payung Biru, lengkap.pdf', pages:1204}
};
const HEADS180 = ['Hujan di pasar','Di warung kopi','Naik kereta','Rumah nenek','Hari libur','Teman baru'], HEADSAR180 = ['في السوق','عند الجدة','في القطار','يوم المطر','المقهى','صديق جديد'];
const LINES180 = ['Pagi ini hujan turun deras sekali.','Sari membawa payung biru ke pasar.','Dia membeli pisang dan beras.','Di jalan dia bertemu Pak Danu.','Payungnya hilang, kata Pak Danu.','Mereka berjalan pulang bersama.','Sore hari langit cerah lagi.'];
const PAIRS180 = [['payung','umbrella'],['hujan','rain'],['pasar','market'],['beras','rice'],['pulang','to go home'],['langit','sky'],['cerah','clear'],['hilang','lost']];
const TASKS180 = ['Lengkapi kalimat.','Pasangkan kata.','Jawab pertanyaan.'];
const HUES180 = ['#7FB2FF','#FFB52E','#FF7FB2','#7AD39A'];
const scene = n => `<svg class="art" viewBox="0 0 100 44" aria-hidden="true"><path fill="${HUES180[n % 4]}" d="M4 8C22 1 76 3 95 7c3 12 3 24-1 33-22 4-66 4-88 0C2 30 2 18 4 8z"/><path fill="#fff" opacity=".85" d="M${28 + n % 5 * 6} 26c0-14 28-14 28 0-4-4-6-3-9 0-3-4-7-4-10 0-3-3-5-4-9 0z"/><path stroke="#fff" stroke-width="2" fill="none" d="M${42 + n % 5 * 6} 18v18"/></svg>`;
const kindOf = (f, n) => (f.odd || {})[n] || (n === 1 && f.pages > 1 ? 'cover' : f.pages === 1 ? 'list' : n === 2 ? 'blank' : ['open','text','list','task','text','list'][n % 6]);
// a page of the file as it looks on paper: always light, in both themes
const art180 = (f, n) => { const k = kindOf(f, n), h = f.ar ? HEADSAR180 : HEADS180, i = Math.floor(n / 6), at = (a, j) => a[(n + j) % a.length], foot = n > 4 ? `<u>${n - 4}</u>` : '';
  const text = (c, o = 0) => Array.from({length:c}, (_, j) => f.ar ? 'نزل المطر صباحا وحملت سارة مظلتها إلى السوق.' : at(LINES180, j + o)).join(' '), list = c => Array.from({length:c}, (_, j) => `<li>${f.ar ? 'مظلة' : at(PAIRS180, j)[0]} <s></s> ${at(PAIRS180, j)[1]}</li>`).join('');
  const in_ = {cover:() => `<b class="big">${f.ar ? 'المظلة الزرقاء' : 'Payung<br>Biru'}</b>${scene(n)}${scene(n + 1)}`, blank:() => '', open:() => `<b>${(i + 1) + '. ' + h[i % 6]}</b>${scene(i)}<p>${text(5)}</p>${foot}`, text:() => `<b>${h[i % 6]}</b><p>${text(5)}</p><p>${text(6, 3)}</p>${foot}`,
    list:() => `<b>${f.ar ? 'كلمات' : 'Kosakata'}</b><ul>${list(8)}</ul>${foot}`, task:() => `<b>${f.ar ? 'تمارين' : 'Latihan'}</b>${TASKS180.map((t, j) => `<p><i>${j + 1}. ${f.ar ? 'أكمل الجملة.' : t}</i><br>${text(2, j)} ______</p>`).join('')}${foot}`,
    wide:() => `<b>Tabel kata</b><table>${[0,1,2,3].map(r => `<tr>${[0,1,2].map(c => `<td>${at(PAIRS180, r * 2 + c)[0]}</td>`).join('')}</tr>`).join('')}</table>`, spread:() => `<div class="two"><div><b>${h[1]}</b><p>${text(6)}</p></div><div><b>Kosakata</b><ul>${list(6)}</ul></div></div>`};
  return `<span class="pp ${k}"${f.ar ? ' dir="rtl"' : ''} aria-hidden="true">${in_[k]()}</span>`; };

/* ---------- the draft: 'p0' a photo, 'book:42' a page of a file. Lives in the tab ---------- */
const live180 = () => !q.get('view'), get180 = (k, d) => live180() && JSON.parse(sessionStorage.getItem(k) || 'null') || d, put180 = (k, v) => sessionStorage.setItem(k, JSON.stringify(v));
let D180 = get180('d180', ['p0','p1']), FROM180 = get180('from180', 'today-empty'), FILE180 = get180('file180', 'book'), FRESH180 = [];
const setD = d => put180('d180', D180 = d), fresh180 = () => FROM180 !== 'photos'; // a panel opened anywhere but in the draft starts a new one
const pic180 = x => x[0] === 'p' && !x.includes(':') ? paper(+x[1]) : (([f, n]) => { const F = FILES180[f]; return `<div class="paper pdf">${art180(F, +n)}</div>`; })(x.split(':'));
const thumbs180 = d => `<div class="thumbs">${d.map(pic180).join('')}</div>`, phN = n => T(`${n}\u00a0${n === 1 ? 'photo' : 'photos'}`, `${n}\u00a0фото`);
const withD = (d, f) => () => { const was = D180; D180 = d; try { return f(); } finally { D180 = was; } };

/* ---------- part 1: the panel and the buttons that open it ---------- */
const row180 = (t, ic, how, to = 'photos') => li(t, {ic, to}).replace('<button', `<button data-src="${how}"`);
const src180 = (title_, from, o = {}) => sheet(`<p class="t">${title_}</p><div class="gap2">${row180(TAKE,'cam','cam')}${row180(T('Choose from library','Выбрать из галереи'),'pic','pic')}${row180(FROMPDF,'pdf','pdf','picker')}${o.ai ? li(two(MAKE,T('If you have no textbook','Если нет учебника')),{ic:'talk',to:'q1'}) : ''}${o.hand ? li(T('Enter words by hand','Ввести слова вручную'),{ic:'pen',to:'manual'}) : ''}</div>`).replace('<div class="ov"', `<div class="ov" data-shut180="${from}"`);
const NEWL = T('New lesson','Новый параграф');
const today180 = over => page({nav:false, tab:0, over, body:H1+empty(T('Start with a page from your textbook','Начните со страницы учебника'),T('Take a photo of a lesson or choose its pages in a PDF. The words will be ready to review in a couple of minutes.','Сфотографируйте параграф или выберите его страницы в PDF. Через пару минут слова можно будет повторять.')), foot:B('p',PAGES,'src-today','plus')+B('q',T('Enter words by hand','Ввести слова вручную'),'manual')});
swap('today-empty', P180[0], () => today180(), T('Today: no lessons yet','«Сегодня»: параграфов нет'));
const a180 = (g, id, name, f) => add(P180[g], id, name, f);
a180(0,'src-today',T('The panel on Today','Панель на «Сегодня»'), () => today180(src180(NEWL,'today-empty')));
swap('lessons-empty', P180[0], () => page({tab:1, right:plusB, large:T('Lessons','Параграфы'), body:empty(T('No lessons yet','Пока нет параграфов'),T('A lesson holds the words from one part of your textbook.','Параграф хранит слова из одного урока учебника.')), foot:B('p',NEWL,'new')}), T('Lessons: the button says what it makes','«Параграфы»: кнопка называет результат'));
swap('new', P180[0], () => lessons(src180(NEWL,'lessons',{hand:1})), T('The panel in Lessons','Панель в «Параграфах»'));
swap('lesson-menu', P180[0], () => lesson(sheet(`<p class="t">${L3}</p><div class="gap2">${li(FROMPAGES,{ic:'pages',to:'src-lesson'})}${li(T('Add a word','Добавить слово'),{ic:'plus',to:'word-edit'})}${li(T('Rename','Переименовать'),{ic:'pen',to:'lesson'})}</div>${B('d',T('Delete lesson','Удалить параграф'),'lesson-delete')}`).replace('<div class="ov"', '<div class="ov" data-shut180="lesson"')), T('Lesson actions: was “Add words from a photo”','Действия с параграфом: было «Добавить по фото»'));
a180(0,'src-lesson',T('The panel in a lesson','Панель в параграфе'), () => lesson(src180(FROMPAGES,'lesson')));
const shot180 = (x, i, busy) => `<div class="shot" data-x="${x}">${busy ? `<div class="paper busy180" role="status" aria-label="${T('Adding the page','Добавляем страницу')}"><i class="ring180"></i></div>` : pic180(x)}<div class="acts">${busy ? '' : IB('crop',T('Crop photo ','Обрезать фото ')+(i+1),'crop')+IB('bin',T('Delete photo ','Удалить фото ')+(i+1)).replace('<button', `<button data-del="${i}"`)}</div></div>`;
const photos180 = (o = {}) => page({work:1, over:o.over, left:nb(T('Close','Закрыть'),'lessons'), title:T('Photos','Фото'),
  body:BIG ? `<div class="shots">${D180.map((x, i) => shot180(x, i, (o.busy || FRESH180).includes(x))).join('')}${D180.length < MAX ? `<div><button class="addp"${go('src-more')}>${I('plus')}${MOREP}</button></div>` : ''}</div><p class="sub gap">${T('Up to 4 photos or PDF pages. Crop them so only the lesson is left.','До 4 фото или страниц PDF. Обрежьте лишнее, чтобы остался только параграф.')}</p>` : `<p class="sub">${T('Up to 4 photos or PDF pages. Crop them so only the lesson is left.','До 4 фото или страниц PDF. Обрежьте лишнее, чтобы остался только параграф.')}</p><div class="shots gap">${D180.map((x, i) => shot180(x, i, (o.busy || FRESH180).includes(x))).join('')}${D180.length < MAX ? `<div><button class="addp"${go('src-more')}>${I('plus')}${MOREP}</button></div>` : ''}</div>`,
  foot:(o.busy || FRESH180).length || !D180.length ? B('off',T('Next','Дальше')).replace('<button', '<button disabled') : B('p',T('Next','Дальше'),'send')});
swap('photos', P180[3], () => photos180(), T('The draft: this tab’s own','Черновик: ваш, из этой вкладки'));
a180(0,'src-more',T('The panel in the draft','Панель в черновике'), () => photos180({over:src180(MOREP,'photos')}));
a180(0,'src-ai',T('Later: with “Make a lesson with AI”','Позже: вместе с «Собрать урок с ИИ»'), () => lessons(src180(NEWL,'lessons',{ai:1, hand:1})));
const sysrow = k => { const f = FILES180[k]; return `<button data-file="${k}">${I('pdf')}<span><b>${f.name}</b><br>${f.sub}</span></button>`; };
a180(0,'picker',T('The system window: only PDFs can be pressed','Системное окно: нажать можно только PDF'), () => page({work:1, body:'', over:`<div class="ov sys180" data-shut180="from"><div class="sheet" role="dialog" aria-modal="true" aria-label="${T('System file window','Системный выбор файла')}"><div class="nav" style="padding:0">${cancel(FROM180).replace('<button','<button data-out')}<h1>${T('Files','Файлы')}</h1><span></span></div><p class="foot">${T('This window belongs to the phone and looks its own way. Here every file leads to its own case.','Это окно телефона, оно выглядит по-своему. Здесь каждый файл ведёт в свой случай.')}</p>${['book','odd','one','lock','bad','cloud'].map(sysrow).join('')}<button disabled>${I('pic')}<span><b>Foto liburan.jpg</b><br>${T('Not a PDF','Не PDF')}</span></button></div></div>`}));

/* ---------- part 2: the file opens ---------- */
// the file has a face of its own: it looks around, sleeps under a lock, cannot come to its senses, looks for the internet
const EYES180 = {look:'<g class="look"><circle cx="48" cy="66" r="9" class="sh"/><circle cx="76" cy="66" r="9" class="sh"/><circle cx="50" cy="68" r="4.5" class="fc"/><circle cx="78" cy="68" r="4.5" class="fc"/></g><path d="M56 84q6 5 12 0" class="ln"/>', lock:'<path d="M40 66q8 7 16 0M68 66q8 7 16 0M58 82h8" class="ln"/>', bad:'<path d="m42 60 12 12M54 60 42 72M70 60l12 12M82 60 70 72M52 86q4-5 8 0t8 0 8 0" class="ln"/>', cloud:'<circle cx="48" cy="66" r="9" class="sh"/><circle cx="76" cy="66" r="9" class="sh"/><circle cx="51" cy="61" r="4.5" class="fc"/><circle cx="79" cy="61" r="4.5" class="fc"/><path d="M57 86q5-5 10 0" class="ln"/>'};
const BADGE180 = {look:'', lock:'<path class="am" d="M78 98c10-2 28-2 37 0 2 9 2 21-1 30-10 2-25 2-35 0-3-9-3-21-1-30z"/><path class="ob" d="M86 98v-8c0-14 21-14 21 0v8"/><path class="on" d="M96.500 108v9"/>', bad:'<path class="crack" d="m98 32-14 12 12 9-10 12"/>', cloud:'<path class="cl" d="M84 44c-9 0-11-13-1-15 1-13 20-14 23-3 12-2 14 17 2 18z"/><path class="no" d="m84 48 26-28"/>'};
const face180 = k => `<svg class="file180" viewBox="0 0 128 136" aria-hidden="true"><path class="bd" d="M22 14c18-3 38-3 56-1l24 23c2 28 2 60-1 88-24 4-54 4-79 1-4-34-4-76 0-111z"/><path class="fo" d="M78 13c1 9 1 16 0 23 8 1 16 1 24 0z"/>${EYES180[k]}${BADGE180[k]}</svg>`;
const fname = f => `<p class="fn180" dir="auto">${f.name}</p>`;
const wait180 = (f, cloud) => page({work:1, left:cancel(FROM180).replace('<button','<button data-out'), title:T('Pages','Страницы'), body:`<div class="mid0">${face180('look')}<p class="t">${T('Opening the file','Открываем файл')}</p>${fname(f)}<p class="sub">${cloud ? T('It is coming from the cloud. How long it takes depends on the internet.','Он загружается из облака. Сколько ждать, зависит от интернета.') : T('A large textbook takes a few seconds.','Большому учебнику нужно несколько секунд.')}</p>${waitBar(T('Opening the file','Открываем файл'),'gap6')}</div>`});
a180(1,'op-wait',T('The file opens, it can be cancelled','Файл открывается, можно отменить'), () => wait180(FILES180[live180() ? FILE180 : 'book']));
a180(1,'op-cloud',T('The file comes from the cloud','Файл загружается из облака'), () => wait180(FILES180.cloud, 1));

/* ---------- part 3: choosing pages ---------- */
const mark180 = '<i class="mk180"></i>';
const label180 = (f, n) => T(`Page ${n} of ${f.pages}`,`Страница ${n} из ${f.pages}`);
const tile = (k, n, o) => { const f = FILES180[k], broken = kindOf(f, n) === 'broken', wait = o.wait && !broken, on = o.sel.includes(n), w = wait || o.lazy;
  return broken && !w ? `<button class="tl180 broken"${o.at === n ? ' data-at' : ''} role="checkbox" aria-checked="false" aria-disabled="true" data-n="${n}" aria-label="${label180(f, n)}. ${T('Did not open','Не открылась')}"><span class="bx"><span class="pp none">${I('warn')}<em>${T('Did not open','Не открылась')}</em></span></span><span class="no"><b>${n}</b></span></button>`
    : `<button class="tl180${w ? ' wait' : ''}" role="checkbox" aria-checked="${on}" data-n="${n}"${w ? ' aria-disabled="true"' : ''}${o.at === n ? ' data-at' : ''} aria-label="${label180(f, n)}${w ? T('. Loading','. Загружается') : ''}"><span class="bx">${w ? '<span class="pp sk"></span>' : art180(f, n)}${mark180}</span><span class="no"><b>${n}</b></span></button>`; };
// what the text beside the slots says; the full one is for VoiceOver and TalkBack
const say180 = (n, have) => { const cap = MAX - have, left = cap - n, has = have ? T(`. ${have} already in the draft`,`. В\u00a0черновике уже ${have}`) : '';
  return !n ? [T('Mark the pages','Отметьте страницы'), T(left > 1 ? `Up to ${left}` : 'Only 1',left > 1 ? `Можно до ${left}` : 'Можно одну') + has] : left ? [T(`${n} marked`,`Отмечено ${n}`), T(`You can add ${left} more`,`Можно ещё ${left}`) + has] : [T(`${n} of ${cap} marked`,`Отмечено ${n} из ${cap}`), T('No more room. Tap a number to find a page and unmark it.','Больше нельзя. Нажмите номер и снимите лишнюю.')]; };
const slots180 = (sel, have) => Array.from({length:MAX}, (_, i) => i < have ? `<i class="sl ph" aria-hidden="true">${I('pic')}</i>` : sel[i - have] ? `<button class="sl on" data-to="${sel[i - have]}" aria-label="${T(`Page ${sel[i - have]} is marked. Show it`,`Страница ${sel[i - have]} отмечена. Показать`)}"><span${sel[i - have] > 999 ? ' class="l"' : ''}>${sel[i - have]}</span></button>` : '<i class="sl" aria-hidden="true"></i>').join('');
const foot180 = (sel, have) => { const [a, b] = say180(sel.length, have); return `<div class="pick180"><p role="status"><b>${a}</b><span>${b}</span></p><div class="sls">${slots180(sel, have)}</div></div>${sel.length ? B('p',addN(sel.length)).replace('<button','<button data-add180') : B('off',addN(0)).replace('<button','<button disabled')}`; };
const PAD180 = `<div class="kbd pad180" aria-hidden="true">${['123','456','789',' 0⌫'].map(r => `<div>${[...r].map(k => k === ' ' ? '<i class="nil"></i>' : `<i data-key180="${k}"${k === '⌫' ? ' class="fn"' : ''}>${k}</i>`).join('')}</div>`).join('')}</div>`;
const jump180 = (f, v = '') => `<form class="jump180"><div><label><span class="vh">${T('Page number in the file','Номер страницы в файле')}</span><input inputmode="none" enterkeyhint="go" maxlength="5" autocomplete="off" placeholder="№" value="${v}" aria-describedby="jn180"></label><span class="of">${T(`of ${f.pages}`,`из ${f.pages}`)}</span><button class="nb b"${v ? '' : ' disabled'}>${T('Go','Перейти')}</button></div><p class="foot" id="jn180">${NUMNOTE}</p></form>`;
const NUMNOTE = T('This is the number in the file. The one printed on the page may differ.','Это номер в файле. Напечатанный на странице может быть другим.');
const bar180 = (f, jump, v) => `<div class="nav"><span>${cancel(FROM180).replace('<button','<button data-out')}</span><h1>${T('Pages','Страницы')}</h1><span>${f.pages > 1 ? jump ? (BIG ? IB('x',T('Close the number','Закрыть переход по номеру')) : nb(T('Close','Закрыть'))).replace('<button','<button data-jump') : BIG ? IB('hash',T('Go to a page by number','К странице по номеру')).replace('<button','<button data-jump') : nb(T('By number','По номеру')).replace('<button','<button data-jump') : ''}</span></div>${jump ? jump180(f, v) : ''}`;
// o: file, sel, have, at: the page the list is scrolled to, jump: the row with the number is open, wait: nothing is ready yet
const pick180 = (o = {}) => { o = {file:'book', sel:[], have:0, ...o}; const f = FILES180[o.file], from = live180() ? 1 : Math.max(1, Math.min((o.at || 1) - (o.at ? 2 - o.at % 2 : 0), f.pages - 5)), to = live180() ? f.pages : Math.min(f.pages, from + 7);
  const near = n => Math.abs(n - (o.at || 1)) < 9, list = Array.from({length:Math.max(0, to - from + 1)}, (_, i) => from + i);
  return page({work:1, bar:bar180(f, o.jump, o.v), body:`<div class="fh180">${fname(f)}${f.pages > 1 && !o.jump ? `<p class="foot">${pagesN(f.pages)}. ${T('They are numbered as in the file. The printed numbers may differ.','Номера — как в файле. Напечатанные на страницах могут быть другими.')}</p>` : ''}</div><div class="grid180${f.pages === 1 ? ' single' : ''}" role="group" aria-label="${T('Pages of the file','Страницы файла')}">${list.map(n => tile(o.file, n, {...o, lazy:live180() && !near(n)})).join('')}</div>`, foot:o.jump ? '' : foot180(o.sel, o.have), more:o.jump ? PAD180 : ''}).replace('class="phone', `data-pick180="${o.file}" data-have="${o.have}" class="phone`).replace(/data-at/, 'data-at data-spot'); };
a180(1,'pg-load',T('The pages are not ready yet: placeholders with numbers','Страницы ещё готовятся: заготовки с номерами'), () => pick180({wait:1}));
a180(2,'pg',T('The file is open, nothing is marked','Файл открыт, ничего не отмечено'), () => live180() ? pick180({file:FILE180, have:fresh180() ? 0 : D180.length}) : pick180());
a180(2,'pg-two',T('Two pages are marked','Отмечены две страницы'), () => pick180({sel:[46,47], at:47}));
a180(2,'pg-limit',T('Four pages: that is the limit','Четыре страницы: больше нельзя'), () => pick180({sel:[45,46,47,48], at:47}));
a180(2,'pg-go',T('Going to a page by number','Переход по номеру'), () => pick180({jump:1, v:'46'}));
a180(2,'pg-at',T('The page opened by number','Открылась страница по номеру'), () => pick180({at:46, flash:1}).replace('data-at', 'data-at data-flash'));
a180(2,'pg-over',T('The number was 900: the last page opens','Ввели 900: открылась последняя'), () => pick180({at:500}).replace('data-at', 'data-at data-flash'));
a180(2,'pg-draft',T('The draft has a photo: three pages can be added','В черновике уже есть фото: можно три страницы'), () => pick180({have:1, sel:[46], at:47}));
a180(2,'pg-draft-full',T('The draft has three photos: one page and no more','В черновике три фото: одна страница и всё'), () => pick180({have:3, sel:[46], at:47}));

/* ---------- part 4: pages in the draft ---------- */
a180(3,'ph-wait',T('Just added: the pages are being prepared','Только что добавили: страницы готовятся'), withD(['p0','book:46','book:47'], () => photos180({busy:['book:46','book:47']})));
a180(3,'ph-mix',T('A photo and pages together','Фото и страницы вместе'), withD(['p0','book:46','book:47'], () => photos180({busy:[]})));
a180(3,'ph-full',T('Four: nothing more can be added','Четыре: добавить больше нельзя'), withD(['p0','odd:2','odd:3','book:48'], () => photos180({busy:[]})));
const TASK180 = T('If the pages have a word list, take the words from it. If not, take the main words of the text and the exercises. Translate them and suggest a lesson name.','Если на страницах есть список слов, взять слова из него. Если нет — главные слова текста и упражнений. Перевести их и предложить название параграфа.');
swap('send', P180[3], () => page({work:1, title:T('What the AI will get','Что уйдёт в ИИ'), body:sendBody(`<h2>${phN(D180.length)}</h2>${thumbs180(D180)}${LG}<h2>${T('Instructions','Инструкция')}</h2><p>${TASK180}</p>`), foot:sendFoot('reading','photos')}), T('What the AI will get: the pages and the new rule for words','«Что уйдёт в ИИ»: страницы и новое правило слов'));
swap('reading', P180[3], () => page({work:1, body:`<div class="mid0">${thumbs180(D180).replace('class="thumbs"','class="thumbs" style="justify-content:center"')}<p class="t gap6">${T(`Finding words in ${phN(D180.length)}`,`Ищем слова на ${phN(D180.length)}`)}</p><p class="sub">${D180.length === 1 ? T('This can take a minute.','Это может занять минуту.') : T('This can take a few minutes.','Это может занять несколько минут.')} ${T('If you leave, the photos stay in the draft.','Если выйти, фото останутся в черновике.')}</p>${waitBar(T('Finding words','Ищем слова'),'gap6')}</div>`, foot:B('q',T('Cancel','Отмена'),'photos')}), T('Finding words: as before','Ищем слова: как раньше'));

/* ---------- part 5: when it did not work ---------- */
const OTHERF = T('Choose another file','Выбрать другой файл');
const fail180 = (k, t, s, main = OTHERF, have = 0) => page({work:1, left:nb(T('Close','Закрыть'),FROM180).replace('<button','<button data-out'), body:`<div class="mid0">${face180(k)}<p class="t">${t}</p>${fname(FILES180[k])}<p class="sub">${s}${have ? T(' The photos in the draft are safe.',' Фото в черновике на месте.') : ''}</p></div>`, foot:B('p',main,'picker')+B('q',TAKE,'photos','cam').replace('<button','<button data-src="cam"')});
const inDraft = () => live180() && !fresh180() ? D180.length : 0;
const LOCK180 = [T('This file has a password','Файл закрыт паролем'), T('OpenPagelex can’t open files like this. Choose another one or take photos of the pages.','OpenPagelex не открывает такие файлы. Выберите другой или сфотографируйте страницы.')];
a180(4,'f-lock',T('The file has a password','Файл с паролем'), () => fail180('lock', ...LOCK180, OTHERF, inDraft()));
a180(4,'f-bad',T('Damaged, not a PDF or locked by a store','Повреждён, не PDF или закрыт магазином'), () => fail180('bad',T('The file did not open','Не получилось открыть файл'),T('It may be damaged or protected by the store. Choose another one or take photos of the pages.','Возможно, он повреждён или защищён магазином. Выберите другой или сфотографируйте страницы.'),OTHERF,inDraft()));
a180(4,'f-cloud',T('The file is in the cloud, there is no internet','Файл в облаке, а сети нет'), () => fail180('cloud',T('The file did not download','Файл не загрузился'),T('It is in the cloud, and there is no internet. Connect and choose it again. A file saved to the phone opens without internet.','Он в облаке, а сети нет. Подключитесь к интернету и выберите файл ещё раз. Сохранённый на телефон откроется и без сети.'),T('Choose the file again','Выбрать файл ещё раз'),inDraft()));
a180(4,'f-draft',T('The same when the draft has photos','То же, когда в черновике есть фото'), () => fail180('lock', ...LOCK180, OTHERF, 2));
a180(4,'f-page',T('One page did not open, the rest did','Одна страница не открылась, остальные доступны'), () => pick180({file:'odd', at:5, sel:[6]}));
const al180 = (t, s) => photos180({busy:[], over:alert_(t, s, B('q',T('OK','Понятно'),'photos'))});
a180(4,'f-add',T('A marked page could not be added','Отмеченная страница не добавилась'), withD(['p0','book:46'], () => al180(T('Page 47 was not added','Страница 47 не добавилась'),T('The rest are in the draft. Take a photo of this page or try again.','Остальные в черновике. Сфотографируйте эту страницу или попробуйте ещё раз.'))));
a180(4,'f-space',T('No space on the phone: the message the app has','На телефоне нет места: знакомое сообщение'), withD(['p0'], () => al180(T('Not enough space on the phone','На телефоне не хватает места'),T('Free up some space and try again.','Освободите место и повторите.'))));
swap('no-words', P180[4], withD(['p0','book:46'], () => page({work:1, left:nb(T('Close','Закрыть'),'lessons'), body:`<div class="mid0">${thumbs180(D180).replace('class="thumbs"','class="thumbs" style="justify-content:center"')}<p class="t gap6">${T('No words found','Не удалось найти слова')}</p><p class="sub">${T('Check that these are the right pages and the text is large enough. You can crop out the rest.','Проверьте, те ли это страницы и крупный ли на них текст. Лишнее можно обрезать.')}${kept}</p></div>`, foot:B('p',T('Back to photos','К фото'),'photos')+B('q',T('Enter by hand','Ввести вручную'),'manual')})), T('No words found: advice for photos and files','Слова не нашлись: совет для фото и файла'));

/* ---------- part 6: edge cases ---------- */
a180(5,'xp-one',T('One page in the file','В файле одна страница'), () => pick180({file:'one'}));
a180(5,'xp-odd',T('A spread, a landscape page, a blank one','Разворот, лежачая страница, пустая'), () => pick180({file:'odd', sel:[2,3]}));
a180(5,'xp-name',T('A file name of 80 characters','Название файла из 80 знаков'), () => pick180({file:'name', sel:[3]}));
a180(5,'xp-solid',T('A name without spaces','Название без пробелов'), () => wait180(FILES180.solid));
a180(5,'xp-ar',T('Right to left','Справа налево'), () => pick180({file:'ar', sel:[5], at:5}));
a180(5,'xp-1204',T('Four-digit numbers','Четырёхзначные номера'), () => pick180({file:'thousand', sel:[1199,1200,1202,1203], at:1202}));

/* ---------- what the phone does ---------- */
const selOf = p => [...p.querySelectorAll('.tl180[aria-checked=true]')].map(b => +b.dataset.n);
const fill180 = (p, b) => { const f = FILES180[p.dataset.pick180], n = +b.dataset.n, t = document.createElement('template'); t.innerHTML = tile(p.dataset.pick180, n, {sel:[]}); const e = t.content.firstElementChild; b.className = e.className; b.setAttribute('aria-label', e.ariaLabel); if (e.ariaDisabled !== 'true') b.removeAttribute('aria-disabled'); b.innerHTML = e.innerHTML; };
let eye180 = null;
const lazy180 = p => { if (eye180) eye180.disconnect(); eye180 = new IntersectionObserver(es => es.forEach(e => { if (!e.isIntersecting) return clearTimeout(e.target.t180); e.target.t180 = setTimeout(() => { eye180.unobserve(e.target); fill180(p, e.target); }, 350 + Math.random() * 350); }), {root:p.querySelector('.scroll'), rootMargin:'120px'}); p.querySelectorAll('.tl180.wait').forEach(b => eye180.observe(b)); };
const refoot = p => { const f = p.querySelector('footer'), was = f.querySelectorAll('.sl.on').length, sel = selOf(p); Flow.leave(); f.innerHTML = foot180(sel, +p.dataset.have); if (!all) Flow.enter(p); const s = f.querySelectorAll('.sl.on'); if (s.length > was) s.forEach(x => move(x, [{transform:'scale(.6)'}, {transform:'scale(1.12)'}, {transform:'none'}], 320)); };
const goTo180 = (p, n) => { const c = p.querySelector('.scroll'), t = p.querySelector(`.tl180[data-n="${n}"]`); if (!t) return; c.scrollTop += t.getBoundingClientRect().top - c.getBoundingClientRect().top - p.querySelector('.top').offsetHeight - 14; p.querySelectorAll('[data-flash]').forEach(x => x.removeAttribute('data-flash')); void t.offsetWidth; t.dataset.flash = ''; t.focus({preventScroll:true}); };
const setJump = (p, on) => { const f = FILES180[p.dataset.pick180], top = p.querySelector('.top'), dock = p.querySelector('.dock'), y = p.querySelector('.scroll').scrollTop; Flow.leave(); if (on) p.keep180 = selOf(p); top.innerHTML = STATUS + bar180(f, on); dock.innerHTML = (on ? PAD180 : `<footer>${foot180(selOf(p), +p.dataset.have)}</footer>`) + HOME; if (!all) Flow.enter(p); p.querySelector('.scroll').scrollTop = y; if (on) top.querySelector('input').focus({preventScroll:true}); };
const jumpGo = p => { const v = parseInt(p.querySelector('.jump180 input').value, 10), n = Math.min(FILES180[p.dataset.pick180].pages, Math.max(1, v)); if (!v && v !== 0) return; setJump(p, 0); goTo180(p, n); };
const after180 = (ms, id, f) => setTimeout(() => { if (one.id === id) f(); }, ms);
const busy180 = () => { if (!FRESH180.length) return; after180(1100, 'photos', () => { FRESH180 = []; nav({screen:'photos'}, {script:1, cut:1}); }); };
const opened180 = () => { const p = document.querySelector('.bench .phone[data-pick180]'); if (p && p !== opened180.p && !one.id.includes('load')) { opened180.p = p; lazy180(p); } };
new MutationObserver(opened180).observe(document.body, {childList:true, subtree:true});
document.addEventListener('click', e => {
  const hit = s => e.target.closest(s), stop = () => { e.preventDefault(); e.stopImmediatePropagation(); }, p = hit('.phone'); if (!p) return;
  if (hit('[data-sysback]') && p.querySelector('.jump180')) { stop(); return setJump(p, 0); }
  const t = hit('.tl180');
  if (t) { stop(); if (t.ariaDisabled === 'true') { const r = p.querySelector('.pick180 [role=status]'); if (r && t.matches('.broken')) r.innerHTML = `<b>${T(`Page ${t.dataset.n} did not open`,`Страница ${t.dataset.n} не открылась`)}</b><span>${T('You can take a photo of it.','Её можно сфотографировать.')}</span>`; return; } const on = t.ariaChecked === 'true';
    if (!on && selOf(p).length >= MAX - p.dataset.have) { const s = p.querySelector('.pick180'); if (s) move(s, [{transform:'none'}, {transform:'translateX(-7px)'}, {transform:'translateX(6px)'}, {transform:'translateX(-3px)'}, {transform:'none'}], 320); const r = p.querySelector('.pick180 [role=status]'); if (r) r.innerHTML = r.innerHTML; return; }
    t.setAttribute('aria-checked', !on); if (!on) move(t.querySelector('.mk180'), [{transform:'scale(.4)'}, {transform:'scale(1.25)'}, {transform:'none'}], 340); if (p.querySelector('.pick180')) refoot(p); return; }
  if (all) return;
  const to = hit('[data-to]'); if (to) { stop(); return goTo180(p, to.dataset.to); }
  if (hit('[data-jump]')) { stop(); return setJump(p, !p.querySelector('.jump180')); }
  const key = hit('[data-key180]'); if (key) { stop(); const i = p.querySelector('.jump180 input'), k = key.dataset.key180; i.value = k === '⌫' ? i.value.slice(0, -1) : (i.value + k).slice(0, 5); i.dispatchEvent(new Event('input', {bubbles:true})); return; }
  const src = hit('[data-src]'); if (src) { const o = hit('[data-shut180]'); if (o) put180('from180', FROM180 = o.dataset.shut180); if (src.dataset.src === 'pdf') return; stop(); const had = fresh180() ? [] : D180; setD([...had, ...['p0','p1','p2','p3'].filter(x => !had.includes(x))].slice(0, Math.min(MAX, had.length + (src.dataset.src === 'pic' ? 2 : 1)))); return nav({screen:'photos'}); }
  const file = hit('[data-file]'); if (file) { stop(); put180('file180', FILE180 = file.dataset.file); nav({screen:FILE180 === 'cloud' ? 'op-cloud' : 'op-wait'}); return void after180(FILE180 === 'book' ? 2200 : 1300, one.id, () => nav({screen:FILES180[FILE180].fail || 'pg'})); }
  if (hit('[data-add180]')) { stop(); const k = p.dataset.pick180, mine = selOf(p).map(n => k + ':' + n), had = one.id === 'pg' ? fresh180() ? [] : D180 : ['p0','p1','p2'].slice(0, p.dataset.have); FRESH180 = mine; setD([...had, ...mine]); nav({screen:'photos'}); return busy180(); }
  const del = hit('[data-del]'); if (del && one.id === 'photos') { stop(); setD(D180.filter((_, i) => i !== +del.dataset.del)); return nav({screen:'photos'}, {cut:1}); }
  if (e.target.matches('.ov[data-shut180]')) { stop(); return nav({screen:e.target.dataset.shut180 === 'from' ? FROM180 : e.target.dataset.shut180}); }
  if (hit('[data-out]')) { stop(); return nav({screen:FROM180}); }
}, true);
document.addEventListener('submit', e => { if (e.target.matches('.jump180')) { e.preventDefault(); if (!all) jumpGo(e.target.closest('.phone')); } });
document.addEventListener('input', e => { if (e.target.matches('.jump180 input')) { e.target.value = e.target.value.replace(/\D/g, ''); e.target.closest('form').querySelector('button').disabled = !e.target.value; } });
document.addEventListener('keydown', e => { const p = document.querySelector('.phone:has(.jump180)'); if (e.key === 'Escape' && p && !all) setJump(p, 0); });

/* ---------- the panel beside the phone ---------- */
const inside180 = () => `<h2>${T('Pages from a PDF','Страницы из PDF')}</h2><p>${T('Press “Add pages” on the phone and walk to the end: in the file window every file leads to its own case. Or jump to a state here.','Нажмите на телефоне «Добавить страницы» и пройдите до конца: в окне файлов каждый файл ведёт в свой случай. Или выберите состояние здесь.')}</p>
  ${listB(P180[0], [['today-empty',T('Today','«Сегодня»')],['src-today',T('Its panel','Панель')],['lessons-empty',T('Lessons','«Параграфы»')],['new',T('Its panel','Панель')],['lesson-menu',T('Lesson','Параграф')],['src-lesson',T('Its panel','Панель')],['src-more',T('In the draft','В черновике')],['src-ai',T('Later, with AI lessons','Позже, с уроком от ИИ')],['picker',T('File window','Окно файлов')]])}
  ${listB(P180[1], [['op-wait',T('Opening','Ожидание')],['op-cloud',T('From the cloud','Из облака')],['pg-load',T('Placeholders','Заготовки')]])}
  ${listB(P180[2], [['pg',T('Nothing marked','Ничего')],['pg-two',T('Two','Две')],['pg-limit',T('Limit','Лимит')],['pg-go',T('By number','По номеру')],['pg-at',T('Page 46','Страница 46')],['pg-over',T('Typed 900','Ввели 900')],['pg-draft',T('1 photo in the draft','В черновике 1 фото')],['pg-draft-full',T('3 photos','3 фото')]])}
  ${listB(P180[3], [['ph-wait',T('Preparing','Готовятся')],['ph-mix',T('Photo and pages','Фото и страницы')],['ph-full',T('Four','Четыре')],['send',T('What will be sent','Что уйдёт')],['reading',T('Finding words','Ищем слова')]])}
  ${listB(P180[4], [['f-lock',T('Password','Пароль')],['f-bad',T('Damaged','Повреждён')],['f-cloud',T('Cloud, no internet','Облако, сети нет')],['f-draft',T('Draft has photos','В черновике фото')],['f-page',T('One page','Одна страница')],['f-add',T('Not added','Не добавилась')],['f-space',T('No space','Нет места')],['no-words',T('No words','Нет слов')]])}
  ${listB(P180[5], [['xp-one',T('One page','Одна страница')],['xp-odd',T('Spread, landscape','Разворот, лежачая')],['xp-name',T('Long name','Длинное имя')],['xp-solid',T('No spaces','Без пробелов')],['xp-ar',T('Right to left','Справа налево')],['xp-1204',T('1204 pages','1204 страницы')]])}
  <div class="opts2 gapv"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`;
console.assert(FILES180.name.name.length > 79 && say180(0, 1)[1].includes('3') && say180(1, 3)[0].includes(ru ? '1 из 1' : '1 of 1') && say180(2, 0)[1].includes('2') && addN(1).endsWith(ru ? 'страницу' : 'page'), 'pdf');
