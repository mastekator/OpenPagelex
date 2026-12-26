// Three style directions, 5 screens each. The viewer panel writes the address:
// ?dir=a|b|c &view=one &theme=system|light|dark (default: both) &lang=en &scale=1.5 &data=word|phrase &w=320
const q = new URLSearchParams(location.search), ru = q.get('lang') !== 'en', T = (en, r) => ru ? r : en;
const P = {sun:'<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4"/>',
  book:'<path d="M12 6c-2-1.5-5-2-8-2v14c3 0 6 .5 8 2 2-1.5 5-2 8-2V4c-3 0-6 .5-8 2zM12 6v14"/>', gear:'<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
  say:'<path d="M4 10v4h3l5 4V6l-5 4zM15.5 9a4 4 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"/>', ok:'<path d="m5 12.5 4.5 4.5L19 7.5"/>', x:'<path d="M6 6l12 12M18 6 6 18"/>', l:'<path d="m15 5-7 7 7 7"/>'};
const I = n => `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${P[n]}</svg>`;

/* ---------- data: all invented ---------- */
const word40 = 'mempertanggungjawabkankeberlangsungannya', ru40 = 'водогрязеторфопарафинолечебницастроитель', en40 = 'counterinterdisciplinaryrepresentational';
const phrase = 'payung besar yang selalu berdiri di dekat pintu agar tidak lupa saat hujan turun', phraseRu = 'огромный зонт, который всегда стоит у двери, чтобы не забыть перед летним ливнем', phraseEn = 'a big umbrella that always stands by the door so nobody forgets it when it rains';
let W = [['kehujanan','попасть под дождь','to get caught in the rain'],['payung','зонт','umbrella'],['terlambat','опаздывать','late'],['berangkat','отправляться','to depart'],['hujan','дождь','rain'],['jendela','окно','window'],['langit','небо','sky']];
let L = [[T('Lesson 3. Weather','Урок 3. Погода'),14],[T('Lesson 2. At the market','Урок 2. На рынке'),7],[T('Lesson 1. My home','Урок 1. Мой дом'),3]], NOTE = T('only about people','только о людях'), more = {};
const data = q.get('data');
if (data) {
  const long = data === 'word' ? [word40, ru40, en40] : [phrase, phraseRu, phraseEn];
  if (data === 'phrase') more = {AR:'مظلة كبيرة تقف دائما بجانب الباب حتى لا ينساها أحد عند هطول المطر', JA:'雨の日に忘れないようにいつもドアのそばに立ててある大きな傘'};
  W = Array.from({length:52}, (_, i) => i % 4 ? W[i % 7] : long); W[3] = long; L[0][0] = long[0]; NOTE = long[1];
}
const size = s => s.length > 45 ? ' l' : s.length > 14 ? ' m' : '';
const tr = (w, skip) => `<div class="tr">${Object.entries({RU:w[1], EN:w[2], ...more}).filter(e => e[0] !== skip).map(([k, v]) => `<b>${k}</b><span dir="auto">${v}</span>`).join('')}</div>`;

/* ---------- characters: original drawings ---------- */
const svg = (vb, c, s) => `<svg class="char ${c}" viewBox="${vb}" aria-hidden="true">${s}</svg>`;
const INK = '#1B0A2A';
const eyes = (x1, x2, y, r, m) => m === 'good' ? `<path d="M${x1-r} ${y+2}q${r} ${-r*1.5} ${r*2} 0M${x2-r} ${y+2}q${r} ${-r*1.5} ${r*2} 0" fill="none" stroke="${INK}" stroke-width="${r*.5}" stroke-linecap="round"/>`
  : [x1, x2].map(x => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff"/><circle cx="${x+(m==='bad'?-r*.2:r*.25)}" cy="${y+(m==='bad'?r*.4:0)}" r="${r*.55}" fill="${INK}"/>`).join('') + (m === 'bad' ? `<path d="M${x1-r} ${y-r*1.2}l${r*1.7} ${-r*.6}M${x2+r} ${y-r*1.2}l${-r*1.7} ${-r*.6}" stroke="${INK}" stroke-width="${r*.4}" stroke-linecap="round"/>` : '');
const mouth = (x, y, s, m) => m === 'good' ? `<path d="M${x-s} ${y}h${s*2}q0 ${s*1.5} ${-s} ${s*1.5}t${-s} ${-s*1.5}z" fill="${INK}"/><path d="M${x-s*.55} ${y+s*1.05}q${s*.55} ${-s*.6} ${s*1.1} 0q${-s*.5} ${s*.5} ${-s*1.1} 0z" fill="#FF8FA8"/>`
  : `<path d="M${x-s*.7} ${y+(m==='bad'?s*.5:0)}q${s*.7} ${m==='bad'?-s*.7:s*.9} ${s*1.4} 0" fill="none" stroke="${INK}" stroke-width="${s*.35}" stroke-linecap="round"/>`;
const ribbon = m => {
  if (m === 'hang') return svg('0 0 112 300','', `<path d="M12-20H100C104 60 92 120 100 180L106 292 58 252 10 296 14 180C20 120 8 60 12-20Z" fill="var(--ch)"/><path d="M84-20H100C104 60 92 120 100 180L106 292 90 279C86 200 78 120 84-20Z" fill="var(--ch2)"/>${eyes(38,68,142,13,'')}${mouth(53,168,12,'')}<circle cx="24" cy="166" r="6" fill="#FF9BC6"/><circle cx="80" cy="166" r="6" fill="#FF9BC6"/>`);
  if (m === 'good') return svg('0 0 100 130','', `<path d="M20 62Q0 44 4 20M80 58Q100 40 94 14" fill="none" stroke="var(--ch2)" stroke-width="9" stroke-linecap="round"/><path d="M22 8Q50-4 78 8C86 40 74 62 82 90L94 128 52 104 10 130 20 90C28 62 14 40 22 8Z" fill="var(--ch)"/><path d="M66 4 78 8C86 40 74 62 82 90L94 128 80 120C70 80 74 40 66 4Z" fill="var(--ch2)"/>${eyes(36,60,40,9,m)}${mouth(48,52,11,m)}`);
  if (m === 'wait') return svg('0 0 100 130','', `<path d="M20 8Q50-4 80 8C84 40 78 70 82 130H18C22 70 16 40 20 8Z" fill="var(--ch)"/><path d="M68 4 80 8C84 40 78 70 82 130H68C72 70 74 40 68 4Z" fill="var(--ch2)"/>${eyes(34,60,34,11,'')}${mouth(47,54,9,'')}`);
  return svg('0 0 100 130','', `<path d="M24 58C22 80 18 96 14 130L50 112 88 130C82 96 84 76 78 44Q74 22 50 24 28 28 24 58Z" fill="var(--ch)"/><path d="M78 44C84 76 82 96 88 130L74 123C70 90 74 60 64 27Q75 30 78 44Z" fill="var(--ch2)"/><path d="M50 24Q18 16 10 44L4 74 22 62 34 76Q30 40 50 24Z" fill="var(--ch2)"/>${eyes(44,64,64,8,m)}${mouth(54,84,9,m)}`);
};
const blob = (c, m, big) => {
  const f = {ch:['var(--ch)','var(--ch2)'], pal1:['var(--pal1)','#D9508A'], pal2:['var(--pal2)','#DE8B00']}[c];
  if (m === 'good') return svg('0 0 120 110','', `<path d="M60 6C70 6 72 20 82 20S98 8 106 16 98 34 102 44 120 54 116 66 100 68 98 80 100 104 86 104 70 92 60 92 46 106 34 104 22 90 22 80 6 74 4 62 18 50 18 42 8 22 16 15 30 22 38 20 50 6 60 6Z" fill="${f[0]}"/><path d="M98 80C96 92 100 104 86 104S70 92 60 92 46 106 34 104 22 90 22 80Q60 96 98 80Z" fill="${f[1]}"/><path d="M34 32q6-7 15-7" stroke="#fff" stroke-width="5" stroke-linecap="round" fill="none"/>${eyes(46,74,48,9,m)}${mouth(60,58,12,m)}`);
  if (m === 'bad') return svg('0 0 120 110','', `<path d="M60 36C82 36 90 56 94 74 98 88 118 88 118 98S104 108 60 108 2 108 2 98 22 88 26 74C30 56 38 36 60 36Z" fill="${f[0]}"/><path d="M118 98C118 108 104 108 60 108S2 108 2 98Q60 104 118 98Z" fill="${f[1]}"/><path d="M42 54q4-6 10-8" stroke="#fff" stroke-width="4" stroke-linecap="round" fill="none"/>${eyes(48,72,68,8,m)}${mouth(60,84,9,m)}`);
  return svg('0 0 120 120','', `<path d="M58 6C74 2 82 14 92 24S116 42 114 66 98 114 62 114 6 98 6 68 20 40 30 28 44 9 58 6Z" fill="${f[0]}"/><path d="M114 66C112 90 98 114 62 114S6 98 6 68C20 104 88 112 114 66Z" fill="${f[1]}"/><path d="${big?'M18 58q5-11 12-19':'M27 48q6-13 16-20'}" stroke="#fff" stroke-width="6" stroke-linecap="round" fill="none"/>${big ? eyes(48,74,32,8,m) + mouth(61,44,7,m) : eyes(46,76,58,12,m) + mouth(61,80,11,m)}`);
};
const pg = (p, f) => `<polygon points="${p}" fill="var(--${f})"/>`;
const elephant = (m, c='') => svg('0 0 200 170', c,
  pg('22,72 12,104 18,102 28,84','e3') + pg('84,118 108,118 104,164 86,164','e3') + pg('34,112 56,120 52,164 36,164','e3')
  + pg('20,72 74,40 60,124 26,122','e2') + pg('74,40 124,58 118,126 60,124','e1') + pg('74,40 98,86 60,124','e4')
  + pg('100,118 124,112 120,164 102,164','e2') + pg('50,120 72,122 68,164 54,164','e1')
  + (m === 'good' ? pg('146,64 166,84 184,58 172,50','e1') + pg('172,50 184,58 194,18 182,14','e4') + pg('182,14 194,18 184,2 174,6','e2')
    : m === 'bad' ? pg('146,72 166,66 160,112 146,108','e1') + pg('146,108 160,112 148,148 136,142','e2') + pg('136,142 148,148 128,158 122,150','e4')
    : pg('148,68 168,62 172,104 158,106','e1') + pg('158,106 172,104 182,132 168,138','e2') + pg('168,138 182,132 194,126 190,142 174,148','e4'))
  + pg('112,42 146,28 168,62 140,100 112,92','e2') + pg('112,42 146,28 140,100','e1') + pg('146,28 168,62 140,100','e4')
  + `<polygon points="140,92 154,80 164,104" fill="#fff"/>`
  + (m === 'bad' ? pg('124,40 116,112 86,96 96,52','e3') + pg('124,40 116,112 104,78','h3') : pg('126,38 108,96 70,70 82,26','e3') + pg('126,38 108,96 96,56','h3') + pg('126,38 96,56 82,26','h4'))
  + (m === 'good' ? `<path d="M136 60q7-9 14 0" fill="none" stroke="${INK}" stroke-width="4" stroke-linecap="round"/>` : `<circle cx="144" cy="58" r="8" fill="#fff"/><circle cx="${m==='bad'?142:146}" cy="${m==='bad'?61:58}" r="4.5" fill="${INK}"/>${m==='bad'?`<path d="M134 48l14-5" stroke="${INK}" stroke-width="3.5" stroke-linecap="round"/>`:''}`));
const char = (d, m) => d === 'a' ? ribbon(m) : d === 'b' ? blob('ch', m) : elephant(m);
const sparks = [[-62,-34,20],[-40,-64,-30],[8,-74,10],[48,-52,50],[58,-8,-20],[-70,6,70]].map(([x, y, a]) => `<i class="sp" style="--x:${x}px;--y:${y}px;--a:${a}deg"></i>`).join('');

/* ---------- screens ---------- */
const status = '<div class="st" aria-hidden="true"><span>9:41</span><i></i></div>', home = '<div class="hm" aria-hidden="true"></div>';
const btn = (t, to, c='') => `<button class="btn ${c}"${to ? ` data-go="${to}"` : ''}>${t}</button>`;
const tabs = on => `<nav class="tabs">${[['sun',T('Today','Сегодня'),'today'],['book',T('Lessons','Параграфы'),'words'],['gear',T('Settings','Настройки')]].map((t, i) => `<button${i===on?' class="on" aria-current="page"':''}${t[2]?` data-go="${t[2]}"`:''}>${I(t[0])}${t[1]}</button>`).join('')}</nav>`;
const say = w => `<button class="ib say" aria-label="${T('Play','Озвучить')} ${w}">${I('say')}</button>`;
const lessons = () => `<h4>${T('Review one lesson','Повторить один параграф')}</h4>${L.map(l => `<button class="les" data-go="q"><span dir="auto">${l[0]}</span><b class="c">${l[1]}</b></button>`).join('')}`;
const hills = `<svg viewBox="0 0 393 316" preserveAspectRatio="none" aria-hidden="true">${pg('0,190 90,120 190,210 0,316','h1')}${pg('90,120 190,210 150,260','h2')}${pg('150,240 300,96 393,190 393,316 150,316','h1')}${pg('300,96 393,190 330,240','h2')}${pg('0,262 120,232 260,276 393,240 393,317 0,317','surf')}</svg>`;
const S = {
  today: d => `${status}<main>${{
    a: `<section class="hero"><h3>${T('Today','Сегодня')}</h3><p class="num">24</p><p class="lead">${T('cards to review','карточки к повторению')}</p><p class="sub">${T('8 of them are new','Из них 8 новых')}</p>${ribbon('hang')}${btn(T('Review','Повторять'),'q')}</section>${lessons()}`,
    b: `<h3 class="ctr">${T('Today','Сегодня')}</h3><div class="pool"><div class="main">${blob('ch','',1)}<p class="num">24<small>${T('cards','карточки')}</small></p></div><div class="p1">${blob('pal1','')}</div><div class="p2">${blob('pal2','')}</div></div>${btn(T('Review','Повторять'),'q')}<p class="sub ctr" style="margin-top:10px">${T('8 of them are new','Из них 8 новых')}</p>${lessons()}`,
    c: `<h3>${T('Today','Сегодня')}</h3><div class="scene">${hills}<p class="num">24<small>${T('cards','карточки')}</small></p>${elephant('','el')}</div><div class="plate"><p class="sub">${T('8 of them are new','Из них 8 новых')}</p>${btn(T('Review','Повторять'),'q')}${lessons()}</div>`}[d]}</main>${tabs(0)}${home}`,
  q: (d, r) => {
    const w = W[0], order = [2, 0, 3, 1], o = i => {
      const c = !r ? '' : i === 0 ? 'good' : r === 'bad' && i === 2 ? 'bad' : 'dim', t = `<span dir="auto">${W[i][1]}${c === 'bad' ? `<small>${T('Your answer','Ваш ответ')}</small>` : c === 'good' && r !== 'good' ? `<small>${T('Correct answer','Верный ответ')}</small>` : ''}</span>${c === 'good' ? I('ok') : c === 'bad' ? I('x') : ''}`;
      return r ? `<div class="op ${c}">${t}</div>` : `<button class="op" data-go="${i ? 'bad' : 'good'}">${t}</button>`;
    };
    const word = `<p class="w${size(w[0])}" dir="auto">${w[0]}</p>`, hint = `<p class="sub">${T('What does this mean?','Что это значит?')}</p>`;
    const ask = {a: `<div class="ask">${hint}<div class="line">${word}${say(w[0])}</div></div>`,
      b: `<div class="ask">${blob('pal1', r === 'idk' ? '' : r)}<div class="bub"><div>${hint}${word}</div>${say(w[0])}</div></div>`,
      c: `<div class="ask">${r ? '' : elephant('','peek')}<div class="card">${hint}<div class="line">${word}${say(w[0])}</div></div></div>`}[d];
    const edge = d === 'b' ? '<svg class="wave" viewBox="0 0 393 26" preserveAspectRatio="none" aria-hidden="true"><path d="M0 27V14C30 0 60 0 95 12S165 26 205 12 290 2 320 12 370 20 393 8V27Z"/></svg>' : d === 'c' ? '<svg class="wave" viewBox="0 0 393 16" preserveAspectRatio="none" aria-hidden="true"><path d="M0 17V10L50 2 110 12 180 1 250 12 320 3 393 11V17Z"/></svg>' : '';
    const good = r === 'good', title = good ? T('Correct!','Верно!') : r === 'bad' ? T('Not this one','Неверно') : T('Here it is','Вот ответ');
    return `${status}<div class="nav"><button class="ib" data-go="today" aria-label="${T('End session','Закончить')}">${I('x')}</button><div class="pg" aria-hidden="true"><i style="width:25%"></i></div><span class="cnt">${T('6 of 24','6 из 24')}</span></div>
      ${r ? '<div class="col">' : ''}<main>${ask}<div class="opts${W.slice(0, 4).some(x => x[1].length > 24) ? ' long' : ''}">${order.map(o).join('')}</div></main>
      ${r ? `<section class="res ${r}">${edge}<div class="act">${char(d, r === 'idk' ? (d === 'a' ? 'wait' : '') : r)}${good ? sparks : ''}</div><div class="tx" role="status" tabindex="-1"><h3>${title}</h3>${good ? '' : `<p>${T('This word will come back in this session.','Слово ещё вернётся в этом повторении.')}</p>`}${tr(w)}<p style="margin-top:6px">${T('Note: ','Заметка: ')}${NOTE}</p></div><footer>${btn(T('Next','Дальше'),'q')}${home}</footer></section></div>`
        : `<footer><div class="wait" aria-hidden="true">${{a:ribbon('wait'), b:blob('ch',''), c:hills}[d]}</div><button class="quiet" data-go="idk">${T('I don’t know','Не знаю')}</button></footer>${home}`}`;
  },
  words: () => `${status}<div class="nav"><button class="ib" data-go="today">${I('l')}<span>${T('Lessons','Параграфы')}</span></button></div><main><h3 dir="auto">${L[0][0]}</h3><div class="two">${btn(T('Review 14','Повторять 14'),'q')}${btn(T('Exercises','Упражнения'),'','s')}</div><div class="seg" role="tablist"><button role="tab" aria-selected="true" class="on">${T('Words','Слова')} · ${data ? 52 : 17}</button><button role="tab" aria-selected="false">${T('Texts','Тексты')} · 2</button></div>${W.map(w => `<div class="wr"><button><span class="t" dir="auto">${w[0]}</span>${tr(w)}</button>${say(w[0])}</div>`).join('')}</main>${tabs(1)}${home}`
};
for (const r of ['good','bad','idk']) S[r] = d => S.q(d, r);

/* ---------- page ---------- */
const D = {
  a: [T('1. Bookmark','1. Закладка'), ['#FFC91F','#2B3BF0','#F0308C','#32134B'], T('Loud poster inks and huge letters. The hero is the ribbon from a textbook: it hangs from the page, leaps when you are right and flops over when you are not.','Громкие краски плаката и огромные буквы. Герой — ленточка-закладка из учебника: свисает со страницы, подпрыгивает при верном ответе и сгибается при ошибке.'), T('Recommended: the boldest one, and its hero comes from a textbook. The dark theme is plum with a cobalt poster.','Рекомендую: самое смелое, и герой родом из учебника. Тёмная тема — сливовая с кобальтовым плакатом.')],
  b: [T('2. Ink drops','2. Кляксы'), ['#C4EAFF','#FF7B2E','#2F66F6','#17215C'], T('Soft jelly shapes and a family of ink blots. They ask the questions, splash with joy and melt into a puddle.','Мягкие желейные формы и семейка чернильных клякс. Они задают вопросы, брызгают от радости и растекаются лужицей.'), T('The kindest and most childlike. The dark theme is ink blue.','Самое доброе и самое детское. Тёмная тема — чернильно-синяя.')],
  c: [T('3. Paper elephant','3. Бумажный слон'), ['#FFCBD4','#006E76','#FF8A3D','#083C45'], T('A folded-paper theatre: facets, cut corners, bookish lettering. The elephant never forgets a word and trumpets when you are right.','Театр из сложенной бумаги: грани, срезанные углы, книжный шрифт. Слон ничего не забывает и трубит, когда вы правы.'), T('The calmest and most grown-up. The dark theme is deep sea teal.','Самое спокойное и взрослое. Тёмная тема — цвет морской глубины.')]
};
const rowsOf = [['today',T('Today','Сегодня')],['q',T('Question','Вопрос')],['good',T('Correct answer','Верный ответ')],['bad',T('Mistake','Ошибка')],['words',T('Words of a lesson','Слова параграфа')]];
const root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
root.lang = ru ? 'ru' : 'en'; root.style.fontSize = 17 * (+q.get('scale') || 1) + 'px';
if (q.get('w')) root.style.setProperty('--w', '320px');
const url = o => { const n = new URLSearchParams(q); for (const k in o) o[k] ? n.set(k, o[k]) : n.delete(k); return '?' + n; };
const pick = (label, key, opts) => `<div role="group" aria-label="${label}">${opts.map(([v, t]) => `<a href="${url({[key]:v})}"${(q.get(key) || '') === v ? ' aria-current="true"' : ''}>${t}</a>`).join('')}</div>`;
const panel = `<nav class="viewer" aria-label="${T('Prototype viewer','Просмотр прототипа')}">${pick(T('Direction','Направление'),'dir',[['',T('All three','Все три')],['a','1'],['b','2'],['c','3']])}${pick(T('Screens','Экраны'),'view',[['',T('All screens','Все экраны')],['one',T('One screen','Один экран')]])}${pick(T('Theme','Тема'),'theme',[['','Light + Dark'],['system','System'],['light','Light'],['dark','Dark']])}${pick(T('Language','Язык'),'lang',[['','RU'],['en','EN']])}${pick(T('Text size','Размер шрифта'),'scale',[['',T('Regular text','Обычный шрифт')],['1.5',T('Large text','Крупный шрифт')]])}${pick(T('Words','Слова'),'data',[['',T('Regular words','Обычные слова')],['word',T('40 letters','40 букв')],['phrase',T('80 characters','80 знаков')]])}${pick(T('Width','Ширина'),'w',[['','393'],['320','320']])}</nav>`;
const draw = () => {
  const dirs = D[q.get('dir')] ? [q.get('dir')] : Object.keys(D), th = q.get('theme'), themes = th === 'system' ? [dark.matches ? 'dark' : 'light'] : th ? [th] : ['light','dark'];
  document.body.classList.toggle('dark', (th === 'light' || th === 'dark' ? th === 'dark' : dark.matches));
  const rows = q.get('view') === 'one' ? rowsOf.slice(0, 1) : rowsOf, solo = dirs.length === 1;
  const ph = (d, t, s) => `<figure><figcaption>${D[d][0]}, ${t === 'light' ? T('light','светлая') : T('dark','тёмная')}</figcaption><div class="ph" data-d="${d}" data-t="${t}" data-s="${s}">${S[s](d)}</div></figure>`;
  document.body.innerHTML = panel + `<div class="wrap" style="--n:${solo ? Math.max(2, themes.length) : 3}"><h1>${T('Pick a style for OpenPagelex','Выберите стиль OpenPagelex')}</h1><p>${T('Every phone works: start with Review and tap an answer. The light and dark themes are designed separately.','Каждый телефон живой: нажмите «Повторять» и выберите ответ. Светлая и тёмная темы нарисованы отдельно.')}</p>
    <div class="rows">${dirs.map(d => `<section class="about" data-d="${d}"><h2 class="dir">${D[d][0]}</h2><div class="sw" aria-hidden="true">${D[d][1].map(c => `<i style="background:${c}"></i>`).join('')}</div><p>${D[d][2]}</p><p><b>${D[d][3]}</b></p></section>`).join('')}</div>
    ${rows.map(([s, n]) => `<h2>${n}</h2><div class="rows">${(solo ? themes.map(t => ph(dirs[0], t, s)) : themes.flatMap(t => dirs.map(d => ph(d, t, s)))).join('')}</div>`).join('')}</div>`;
  document.querySelectorAll('.ph').forEach(settle);
  const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('play'); io.unobserve(e.target); } }), {threshold:.6});
  document.querySelectorAll('[data-s=good],[data-s=bad]').forEach(p => io.observe(p));
};
// large text on a narrow phone: question and result scroll together, start with both in view
const settle = p => { const c = p.querySelector('.col'); if (c) c.scrollTop = p.querySelector('.res').offsetTop - c.offsetTop - c.clientHeight * .4; };
draw(); dark.onchange = draw;
document.addEventListener('click', e => {
  const b = e.target.closest('[data-go]'); if (!b) return;
  const p = b.closest('.ph'), s = b.dataset.go;
  p.dataset.s = s; p.classList.remove('play'); p.innerHTML = S[s](p.dataset.d); void p.offsetWidth; p.classList.add('play'); settle(p);
  (p.querySelector('.res .tx') || p.querySelector('button')).focus({preventScroll:true});
});
// self-check: every link leads to a real screen, edge data has the promised length
document.querySelectorAll('[data-go]').forEach(b => console.assert(S[b.dataset.go], 'dead link', b.dataset.go));
[word40, ru40, en40].forEach(w => console.assert(w.length === 40, w)); [phrase, phraseRu, phraseEn].forEach(w => console.assert(w.length === 80, w));
