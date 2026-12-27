/* ---------- OPL-142: more new cards for today. The block on "All done for today" and what happens after it is pressed ---------- */
const P142 = T('More cards for today','Ещё карточки на сегодня');
const nb142 = s => s.replace(/(\d) /g, '$1\u00a0'); // a number never leaves its word
const reviewed = n => nb142(T(`${n} ${n === 1 ? 'card' : 'cards'} reviewed.`, `Повторили ${n} ${plural(n,'карточку','карточки','карточек')}.`));
const tomorrow = n => n ? T(`Tomorrow:\u00a0${n}.`,`Завтра\u00a0—\u00a0${n}.`) : T('Nothing to review tomorrow.','Завтра повторять нечего.');
// a finished day. more: size of the next set = min(daily limit, new cards that can be shown now). last: the set takes everything that is left. off: the limit is 0
const DAY_DONE = {done:24, next:41, grew:6, more:20};
const moreLabel = n => nb142(T(`${n} more new ${n === 1 ? 'card' : 'cards'}`, `Ещё ${n} ${plural(n,'новая карточка','новые карточки','новых карточек')}`));
const moreNote = d => (!d.last ? '' : d.more === 1 ? T('This is your last new card. ','Это последняя новая карточка. ') : T('These are your last new cards. ','Это последние новые карточки. '))
  + (d.more === 1 ? T('You’ll review it in the coming days.','В\u00a0следующие дни она вернётся на повторение.') : T('You’ll review them in the coming days.','В\u00a0следующие дни они вернутся на повторение.'));
const moreCards = d => `<div class="morec">${d.more ? B('s', moreLabel(d.more), d.to || 'more') + `<p class="sub ctr gap2">${moreNote(d)}</p>`
  : `<p class="sub ctr">${d.off ? T('New cards are off: the limit in Settings is 0\u00a0a\u00a0day.','Новые карточки выключены: в\u00a0настройках стоит 0\u00a0в\u00a0день.') : T('No new cards for now. Add a lesson to keep learning.','Новых карточек пока\u00a0нет. Добавьте параграф, чтобы учить дальше.')}</p>`}</div>`;
const fin = d => () => today('today-done', 3, 0, '', {...DAY_DONE, ...d});
const add142 = (id, en, r, f) => add(P142, id, T(en, r), f);

Object.assign(S.find(s => s.id === 'today-done'), {g:P142, name:T('All done: another set of 20','На сегодня всё: ещё набор на 20')}); S.push(S.splice(S.findIndex(s => s.id === 'today-done'), 1)[0]);
add142('more','Right after pressing: the usual Today','Сразу после нажатия: обычный «Сегодня»', () => today('more', 3, 20));
add142('more-half','Half of the set is answered: half of the way','Пройдена половина набора: половина пути', () => today('more-half', 3, 10));
add142('done-2','The set is done: one more can be taken','Набор пройден: можно взять ещё один', fin({done:44, next:61, grew:14}));
add142('done-last','Fewer new cards than the daily limit','Новых осталось меньше лимита', fin({done:44, next:48, grew:14, more:7, last:1, to:'more-last'}));
add142('more-last','After pressing: 7 cards, the blot is full size too','После нажатия: 7 карточек, клякса тоже полная', () => today('more-last', 3, 7));
add142('done-one','One new card is left','Осталась одна новая карточка', fin({done:21, next:30, grew:1, more:1, last:1, to:'more-one'}));
add142('more-one','After pressing: 1 card','После нажатия: 1 карточка', () => today('more-one', 3, 1));
add142('done-none','No new cards left','Новых карточек нет', fin({done:51, next:28, grew:16, more:0}));
add142('done-off','The daily limit is 0','Лимит новых — 0', fin({done:18, next:12, grew:4, more:0, off:1}));
add142('done-0','No word grew today','Ни одно слово не подросло', fin({grew:0}));
add142('done-full','Not enough space: nothing changed','Не хватило места: ничего не изменилось', () => fin({to:'done-full'})().replace(/<\/div>\s*$/, `${alert_(T('Not enough space on the phone','На телефоне не хватает места'), T('Free up some space and try again.','Освободите место и повторите.'), B('q', T('OK','Понятно'), 'today-done'))}</div>`));
add142('done-max','The largest numbers and the longest names','Самые большие числа и длинные названия', () => withLessons(fin({done:1241, next:1384, grew:121, more:100})));
// long names of lessons for one screen
const withLessons = f => { const long = ['Selamatpagidanselamatdatangdipasarbesar','Kami duduk di teras sambil minum teh hangat dan menunggu hujan yang belum reda','مرحبا بكم في السوق الكبير']; let i = 0; return f().replace(/(<span class="hl" dir="auto">)[^<]*/g, (m, a) => a + long[i++]); };

// a set as short as in the prototype: one question to choose, one to type, then the day is done again
DIR.mq = {...DIR.lq, grow:{good:[0,1], bad:[0,1], idk:[0,1]}, n:1, m:20, next:'mt-q', exit:'more'};
for (const [r, en, ru_] of [['','question','вопрос'],['good','answer','ответ'],['bad','mistake','ошибка'],['idk','I don’t know','не знаю']]) add142('mq-' + ({good:'ok'}[r] || r || 'q'), 'Review of the set: ' + en, 'Повторение набора: ' + ru_, () => withW(G.lq, () => choice('mq', r))());
typedSet(P142, 'mt', {n:20, m:20, exit:'more-half', next:'done-2', back:TY.type.back, grow:{good:[0,1], bad:[0,1], idk:[0,1]}}, ['jembatan',{RU:'мост',EN:'bridge'}], T('Review of the set','Повторение набора'));
console.assert(ru ? [1,3,12,21].map(moreLabel).join() === 'Ещё 1\u00a0новая карточка,Ещё 3\u00a0новые карточки,Ещё 12\u00a0новых карточек,Ещё 21\u00a0новая карточка' : [1,20].map(moreLabel).join() === '1\u00a0more new card,20\u00a0more new cards', 'moreLabel');

/* the panel beside the phone */
const listB = (t, l) => `<h3>${t}</h3><div class="seg121" role="group" aria-label="${t}">${l.map(([v, n]) => `<button data-set="screen" data-v="${v}" aria-pressed="${one.id === v}">${n}</button>`).join('')}</div>`;
const inside = () => `<h2>${T('More cards for today','Ещё карточки на сегодня')}</h2><p>${T('Press “20 more new cards” on the phone. Or jump to a state here.','Нажмите на телефоне «Ещё 20 новых карточек». Или выберите состояние здесь.')}</p>
  ${listB(T('1. The main path','1. Главный путь'), [['today-done',T('All done','На сегодня всё')],['more',T('After pressing','После нажатия')],['more-half',T('Half of the set','Половина набора')],['done-2',T('Done again','Снова всё')]])}
  ${listB(T('2. Few cards left','2. Новых осталось мало'), [['done-last',T('7 left','Осталось 7')],['done-one',T('1 left','Осталась 1')],['more-last',T('After pressing','После нажатия')]])}
  ${listB(T('3. No button','3. Без кнопки'), [['done-none',T('No new cards','Новых нет')],['done-off',T('The limit is 0','Лимит 0')]])}
  ${listB(T('4. Other','4. Остальное'), [['done-full',T('No space','Нет места')],['done-0',T('No word grew','Слова не подросли')],['done-max',T('Largest numbers','Большие числа')]])}
  <div class="opts2 gapv"><button data-slow aria-pressed="${Ink.rate !== 1}">${T('4× slower','В 4 раза медленнее')}</button><button data-still aria-pressed="${Ink.still}">${T('Reduce Motion','Уменьшить движение')}</button></div>`;
