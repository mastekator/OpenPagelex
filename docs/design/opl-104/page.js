// The page around the pictures: viewer panel, README as GitHub draws it, icon variants on home screens, picture for links.
// Every choice of the panel is kept in the tab; ?page= ?theme= ?lang= ?size= ?view= ?dev= ?icon= ?os= also work.
const root = document.documentElement, sys = matchMedia('(prefers-color-scheme:dark)');
const S = {page:keep('page') || 'readme', theme:keep('theme'), size:keep('size'), view:keep('view'), dev:keep('dev') || (innerWidth < 900 ? 'phone' : 'desk'), icon:keep('icon') || 'b', os:keep('os') || 'ios'};
const DARK = S.theme ? S.theme === 'dark' : sys.matches;
root.lang = UI; root.dataset.theme = DARK ? 'dark' : 'light'; root.dataset.size = S.size; if (!S.theme) sys.onchange = () => location.reload();

const shot = (id, extra = '') => `<iframe src="app/index.html?shot=1&lang=en&theme=${DARK ? 'dark' : 'light'}&screen=${id}" tabindex="-1" aria-hidden="true" title="" ${extra}></iframe>`;
const step = (tone, title, id, who, mood, alt) => `<span class="step ${tone}" role="img" aria-label="${ALT[alt]}"><span class="st" aria-hidden="true">${title}</span><span class="ph">${shot(id)}</span><span class="who">${Mark.who(who, mood, {gy:.35, gx:-.1})}</span></span>`;
const wide = () => `<span class="wide" role="img" aria-label="${ALT.inside}"><span class="in">${['text-word','spell-typo'].map(id => `<span class="ph">${shot(id)}</span>`).join('')}<span class="joy">${Mark.joy()}</span></span></span>`;

/* ---------- viewer panel ---------- */
const pick = (label, key, list, now) => `<div class="pick" role="group" aria-label="${label}"><span>${label}</span>${list.map(([v, t]) => `<button data-set="${key}" data-v="${v}" aria-pressed="${now === v}">${t}</button>`).join('')}</div>`;
const PAGES = [['readme','README'],['icon',N('Icon','Иконка')],['link',N('Link picture','Картинка для ссылок')]];
const langNow = () => LANG || (S.page === 'readme' && S.view !== 'all' ? 'en' : 'ru');
const viewer = () => `<nav class="viewer" aria-label="${N('Prototype viewer','Просмотр прототипа')}">${pick(N('Page','Страница'),'page',PAGES, S.view === 'all' ? '' : S.page)}${pick(N('Show','Показать'),'view',[['',N('One','Одну')],['all',N('All','Все')]],S.view)}${pick(N('Theme','Тема'),'theme',[['','System'],['light','Light'],['dark','Dark']],S.theme)}${pick(N('Language','Язык'),'lang',[['ru','RU'],['en','EN']],langNow())}${pick(N('Text','Шрифт'),'size',[['',N('Normal','Обычный')],['big',N('Large','Крупный')]],S.size)}</nav>`;

/* ---------- README ---------- */
const readme = () => `<section class="sec" id="readme"><header class="note"><h1>${N('README on GitHub','README на GitHub')}</h1><p>${N('This is how the repository page will look. English is what gets published.','Так будет выглядеть страница репозитория. Опубликуем английский текст; перевод для чтения — кнопка RU вверху.')}</p>${pick(N('Width','Ширина'),'dev',[['desk',N('Computer','Компьютер')],['phone',N('Phone','Телефон')]],S.dev)}</header>
  <div class="gh ${S.dev}"><div class="repo"><span class="crumb">mastekator / <b>OpenPagelex</b></span><span class="pub">Public</span></div>
  <div class="cols"><article class="md" lang="${DOC}"><div class="tab"><b>README</b><span>AGPL-3.0 license</span></div><div class="mdb">${README()}</div></article>
  <aside class="about"><h2>About</h2><p>${ABOUT.text()}</p><p class="topics">${ABOUT.topics.map(t => `<span>${t}</span>`).join('')}</p></aside></div></div></section>`;

/* ---------- icons ---------- */
const VAR = [
  ['b', N('Climbs out of the book','Вылезает из книги'), N('The banner in miniature: a blot looks out of the textbook. Face and book are clear at 29 pt; at 20 pt the book is a white stripe.','Баннер в миниатюре: клякса выглядывает из учебника. Лицо и книга читаются и в 29 pt, в 20 pt от книги остаётся белая полоска.')],
  ['a', N('Book for eyes','Книга вместо глаз'), N('The whites of the eyes are two open pages. The most unusual sign, but in one colour and in small sizes it looks like a mask.','Белки глаз — две раскрытые страницы. Самый необычный знак, но в одном цвете и в мелком размере похож на маску.')],
  ['c', N('Happy splash','Счастливая клякса'), N('The face you see when the day is done. The brightest one, but it says nothing about a textbook and looks like a gear when small.','Лицо, которое видно, когда всё повторено. Самая яркая, но об учебнике не говорит, а в мелком размере похожа на шестерёнку.')]
];
const PAPER = {light:{fg:'#1D3C78',bg:'#D9E4FF'}, dark:{fg:'#C5D6FF',bg:'#24365E'}}, TINT = '#8FC7A6';
const ic = (v, mode, px, round, o) => `<span class="ic${round ? ' round' : ''}" style="--px:${px}px">${Mark.icon(v, mode, o)}</span>`;
const cell = (art, label) => `<figure>${art}<figcaption>${label}</figcaption></figure>`;
const variant = ([v, name, why]) => `<article class="var" data-on="${S.icon === v}"><h2>${name}${v === 'b' ? ` <em>${N('recommended','советую')}</em>` : ''}</h2><div class="hero">${ic(v, 'light', 168)}</div><p>${why}</p>
  <h3>iPhone</h3><div class="row">${cell(ic(v, 'light', 64), N('Light','Светлая'))}${cell(ic(v, 'dark', 64), N('Dark','Тёмная'))}${cell(ic(v, 'tint', 64, 0, {tint:TINT}), N('One colour','Одноцветная'))}</div>
  <h3>Android</h3><div class="row">${cell(ic(v, 'light', 64, 1), N('Regular','Обычная'))}${cell(ic(v, 'mono', 64, 1, PAPER.light), N('One colour','Одноцветная'))}${cell(ic(v, 'mono', 64, 1, PAPER.dark), N('One colour, dark','Одноцветная, тёмная'))}</div>
  <h3>${N('Real size: 60, 40, 29 and 20 pt','В настоящем размере: 60, 40, 29 и 20 pt')}</h3><div class="row sizes">${[60,40,29,20].map(s => ic(v, 'light', s)).join('')}</div><div class="row sizes night">${[60,40,29,20].map(s => ic(v, 'dark', s)).join('')}</div>
  <button class="choose" data-set="icon" data-v="${v}" aria-pressed="${S.icon === v}">${S.icon === v ? N('On the screens below','На экранах ниже') : N('Show on the screens below','Показать на экранах ниже')}</button></article>`;
// neighbours: invented, no real apps. [name, colour, glyph]
const G = {mail:'M4 7h16v11H4zM4 7l8 6 8-6', cal:'M5 6h14v13H5zM5 10h14M9 4v4M15 4v4', cam:'M4 8h4l2-3h4l2 3h4v11H4zM12 16.500a3 3 0 100-6 3 3 0 000 6', note:'M6 4h12v16H6zM9 9h6M9 13h6', map:'M12 21c4-5 6-8 6-11a6 6 0 10-12 0c0 3 2 6 6 11zM12 12a2 2 0 100-4 2 2 0 000 4', music:'M9 18V6l10-2v12M9 18a2.500 2.500 0 11-5 0 2.500 2.500 0 015 0zM19 16a2.500 2.500 0 11-5 0 2.500 2.500 0 015 0z', sun:'M12 16a4 4 0 100-8 4 4 0 000 8M12 3v2M12 19v2M3 12h2M19 12h2M6 6l1 1M17 17l1 1M18 6l-1 1M7 17l-1 1', clock:'M12 20a8 8 0 100-16 8 8 0 000 16M12 8v4l3 2', call:'M6 4h4l1 5-2 1c1 2 3 4 5 5l1-2 5 1v4c-8 2-16-6-14-14z', chat:'M4 5h16v11h-9l-4 4v-4H4z', web:'M12 20a8 8 0 100-16 8 8 0 000 16M4 12h16M12 4c-5 5-5 11 0 16M12 4c5 5 5 11 0 16'};
const APPS = [[N('Mail','Почта'),'#2E90E8','mail'],[N('Calendar','Календарь'),'#E5484D','cal'],[N('Camera','Камера'),'#5B6472','cam'],[N('Notes','Заметки'),'#D99A00','note'],['OpenPagelex'],[N('Maps','Карты'),'#2A9D6A','map'],[N('Music','Музыка'),'#D6457F','music'],[N('Weather','Погода'),'#3A7BD5','sun']], DOCK = [['','#2A9D6A','call'],['','#2E90E8','web'],['','#2A9D6A','chat'],['','#7A5AE0','clock']];
const home = (os, look, label) => {
  const mono = look === 'tint', round = os === 'android';
  const tile = ([name, col, g]) => { const own = !g, art = own
      ? (mono ? round ? ic(S.icon, 'mono', 60, 1, PAPER.dark) : ic(S.icon, 'tint', 60, 0, {tint:TINT}) : ic(S.icon, round ? 'light' : look, 60, round))
      : `<span class="ic${round ? ' round' : ''}" style="--px:60px"><svg viewBox="0 0 120 120" aria-hidden="true"><rect width="120" height="120" fill="${mono ? round ? PAPER.dark.bg : '#1B1B1F' : look === 'dark' ? '#1D1F27' : col}"/><path transform="translate(24 24) scale(3)" d="${G[g]}" fill="none" stroke="${mono ? round ? PAPER.dark.fg : TINT : look === 'dark' ? `color-mix(in srgb,${col},#fff 35%)` : '#fff'}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg></span>`;
    return `<span class="app">${art}${name ? `<span>${name}</span>` : ''}</span>`; };
  return `<figure class="hs"><div class="home ${os} ${look}" role="img" aria-label="${label}: OpenPagelex ${N('among other icons','среди других значков')}"><span class="clock" aria-hidden="true">9:41</span><div class="grid">${APPS.map(tile).join('')}</div><div class="dock">${DOCK.map(tile).join('')}</div></div><figcaption>${label}</figcaption></figure>`;
};
const icons = () => `<section class="sec" id="icon"><header class="note"><h1>${N('App icon: choose one of three','Иконка: выберите одну из трёх')}</h1><p>${N('All three are drawn with the same ink as the blots in the app. The banner fits any of them.','Все три нарисованы теми же чернилами, что и кляксы в приложении. Баннер подходит к любой.')}</p></header>
  <div class="vars">${VAR.map(variant).join('')}</div>
  <header class="note" id="home"><h2>${N('On the home screen','На домашнем экране')}</h2>${pick(N('Icon','Иконка'),'icon',VAR.map(v => [v[0], v[1]]),S.icon)}</header>
  <div class="homes">${home('ios','light',N('iPhone, light','iPhone, светлая'))}${home('ios','dark',N('iPhone, dark','iPhone, тёмная'))}${home('ios','tint',N('iPhone, one colour','iPhone, одноцветная'))}${home('android','light','Android')}${home('android','tint',N('Android, one colour','Android, одноцветная'))}</div></section>`;

/* ---------- the picture for links ---------- */
const links = () => `<section class="sec" id="link"><header class="note"><h1>${N('Picture for links','Картинка для ссылок')}</h1><p>${N('Shown when someone shares the repository in a chat or a post. 1280 × 640, the same in both themes.','Её видно, когда ссылку на репозиторий присылают в чат или публикуют. 1280 × 640, одна на обе темы.')}</p></header>
  <div class="full">${Mark.social()}</div>
  <div class="chatrow"><div class="chat"><p class="msg me">${N('How do you learn new words?','Чем учишь слова?')}</p><div class="msg card"><div>${Mark.social()}</div><p><b>mastekator/OpenPagelex</b><br>${ABOUT.text()}</p></div></div>
  <div class="about2"><h2>${N('About the repository','Описание репозитория')}</h2><p>${ABOUT.text()}</p><h2>${N('Topics','Темы')}</h2><p class="topics">${ABOUT.topics.map(t => `<span>${t}</span>`).join('')}</p></div></div></section>`;

/* ---------- draw ---------- */
const DRAW = {readme, icon:icons, link:links};
document.body.innerHTML = viewer() + `<main>${S.view === 'all' ? Object.values(DRAW).map(f => f()).join('') : (DRAW[S.page] || readme)()}</main>`;
const fit = () => { // the computer view keeps its real width and shrinks to the window, like a photo of a screen
  const g = document.querySelector('.gh'); if (g) { const w = g.parentElement.clientWidth; g.style.zoom = g.matches('.desk') && w < 1180 ? w / 1180 : ''; }
  document.querySelectorAll('.wide').forEach(w => w.style.setProperty('--k', w.clientWidth / 830));
};
fit(); addEventListener('resize', fit);
const y = sessionStorage.getItem('v-y'); if (y) { scrollTo(0, y); sessionStorage.removeItem('v-y'); }
document.addEventListener('click', e => {
  if (e.target.closest('[data-dead]')) return e.preventDefault();
  const b = e.target.closest('[data-set]'); if (!b) return;
  const {set, v} = b.dataset; sessionStorage.setItem('v-' + set, v); if (set === 'page') sessionStorage.setItem('v-view', ''); else if (set !== 'view') sessionStorage.setItem('v-y', scrollY);
  const n = new URLSearchParams(location.search); n.delete(set); if (set === 'page') n.delete('view'); location.replace(location.pathname + (n.size ? '?' + n : '')); if (!n.size && !location.search) location.reload();
});
