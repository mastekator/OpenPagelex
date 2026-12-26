// What flows and what does not, for every kind of element in the app. After approval this table moves to the design document.
const PLAN95 = [
  T('Tubes: the waiting bar and the progress of a session','Трубки: полоса ожидания и ход повторения'),
  T('The waiting ring and the download of audio','Кольцо ожидания и скачивание озвучки'),
  T('A drop that runs: tabs, bottom menu, switch','Бегущая капля: вкладки, нижнее меню, переключатель'),
  T('Under the finger: answers and other big buttons','Под пальцем: ответы и остальные большие кнопки'),
  T('Small things: the panel from below, check marks, the choice of length','Мелочи: панель снизу, галочки, выбор длины')
];
// [element, where, what flows, when it moves, with Reduce Motion, part of the plan, screen to look at]
const FLOWS = [
  [T('Waiting bar','Полоса ожидания'),T('Finding words, writing a text','Поиск слов, создание текста'),T('Ink runs from end to end, climbs the wall, goes back','Чернила ходят от края к краю, поднимаются у стенки, отходят'),T('While waiting','Пока ждём'),T('Lies in the middle and slowly changes its brightness','Лежат посередине и мягко меняют яркость'),1,'reading'],
  [T('Progress of a session','Ход повторения и упражнений'),T('Top of every question','Верх каждого вопроса'),T('A portion of ink runs through the tube and moves the edge on','Порция чернил пробегает по трубке и сдвигает край'),T('Once, after an answer','Один раз, после ответа'),T('The new length at once','Сразу новая длина'),1,'review-q'],
  [T('Waiting for the voice','Ожидание голоса'),T('Speaker buttons, Listen, Dictation','Кнопки с динамиком, «На слух», «Диктант»'),T('A drop runs round the ring: quick on the way down, slow on the way up','Капля бежит по кольцу: вниз быстро, вверх медленно'),T('While waiting','Пока ждём'),T('Stands and slowly changes its brightness, as now','Стоит и мягко меняет яркость, как сейчас'),2,'listen-wait'],
  [T('Small waiting signs','Маленькие индикаторы ожидания'),T('Checking a key, preparing a photo, backup, list of models','Проверка ключа, подготовка фото, копия, список моделей'),T('The same ring, smaller, instead of the system one','То же кольцо, меньше, вместо системного'),T('While waiting','Пока ждём'),T('The same','Так же'),2,'re-wait'],
  [T('Download of audio','Ход скачивания озвучки'),T('Lesson','Параграф'),T('Fills like the progress of a session; the edge stretches towards the next words','Наполняется, как ход повторения; край тянется к следующим словам'),T('While words are on their way','Пока слова в пути'),T('The new length at once','Сразу новая длина'),2,'dl'],
  [T('Tabs Words / Texts','Вкладки «Слова / Тексты»'),T('Lesson','Параграф'),T('The white drop stretches to the other tab and pulls itself together','Белая капля тянется к другой вкладке и собирается'),T('After a tap','После касания'),T('Jumps','Сразу на месте'),3,'lesson'],
  [T('Bottom menu','Нижнее меню'),T('Today, Lessons, Settings','Сегодня, Параграфы, Настройки'),T('The orange drop runs under the icons','Оранжевая капля перебегает под значками'),T('After a tap','После касания'),T('Jumps','Сразу на месте'),3,'today'],
  [T('Switch','Переключатель'),T('Settings, checking words','Настройки, проверка слов'),T('The knob is a drop, ink follows it into the tube and drains back','Кружок — капля, чернила идут за ней в трубку и стекают обратно'),T('After a tap','После касания'),T('Jumps','Сразу на месте'),3,'settings'],
  [T('Answer options','Варианты ответа'),T('Review','Повторение'),T('The edge gives way under the finger, then green or pink spreads from that spot','Край поддаётся под пальцем, потом от него растекается зелёный или розовый'),T('Touch and answer','Касание и ответ'),T('The colour at once','Сразу цвет'),4,'review-q'],
  [T('Main button on work screens','Главная кнопка на рабочих экранах'),T('Send, Save, Next','Отправить, Сохранить, Дальше'),T('The edge gives way, as on Today','Край поддаётся, как на «Сегодня»'),T('While pressed','Пока нажата'),T('Sinks by 2 pt, as now','Опускается на 2 pt, как сейчас'),4,'send'],
  [T('Second big button','Вторая большая кнопка'),T('I don’t know, Exercises','«Не знаю», «Упражнения»'),T('The same edge','Такой же край'),T('While pressed','Пока нажата'),T('Sinks by 2 pt','Опускается на 2 pt'),4,'lesson'],
  [T('Play the word','Большая кнопка «Послушать»'),T('Listen, Dictation','«На слух», «Диктант»'),T('The same edge','Такой же край'),T('While pressed','Пока нажата'),T('Sinks by 2 pt','Опускается на 2 pt'),4,'listen-q'],
  [T('Panel from below','Панель снизу'),T('Lesson actions, a word, a new lesson','Действия с параграфом, слово, новый параграф'),T('The panel has arrived, its upper edge still goes up a little and settles','Панель уже на месте, а верхний край ещё немного приподнимается и ложится'),T('Once, when it opens','Один раз, при открытии'),T('Fades in, as now','Плавно проявляется, как сейчас'),5,'lesson-menu'],
  [T('Check mark of a choice','Галочка выбора'),T('Lists of languages, models, voices, sounds','Списки языков, моделей, голосов, звуков'),T('Is drawn with one stroke','Рисуется одним росчерком'),T('After a tap','После касания'),T('Appears at once','Сразу видна'),5,'settings'],
  [T('Card with a choice','Карточка выбора'),T('Length of a text, voice','Длина текста, голос'),T('Pale blue spreads from the finger','Бледно-синий растекается от пальца'),T('After a tap','После касания'),T('The colour at once','Сразу цвет'),5,'text-new']
];
// [element, why]
const ALREADY = [
  [T('Blots','Кляксы'),T('Alive even at rest. They stay the main thing on the screen.','Живые и в покое. Остаются главными на экране.')],
  [T('Main button on Today and in review','Главная кнопка на «Сегодня» и в повторении'),T('The edge gives way under the finger. The model for the other buttons.','Край поддаётся под пальцем. Образец для остальных кнопок.')],
  [T('Answer panel','Панель ответа'),T('A wave runs along its upper edge.','По верхнему краю прокатывается волна.')]
];
const STILL = [
  [T('Words, translations, texts, titles, numbers','Слова, переводы, тексты, заголовки, числа'),T('They are read. A moving letter is harder to read.','Их читают. Движущуюся букву читать труднее.')],
  [T('Lists of words, lessons and drafts, rows of settings','Списки слов, параграфов и черновиков, строки настроек'),T('Many alike on one screen: everything would sway. A row sinks by 2 pt under the finger, as now.','Их много на экране, и всё бы качалось. Строка опускается под пальцем на 2 pt, как сейчас.')],
  [T('Question card','Карточка с вопросом'),T('Holds the word that is being read.','В ней слово, которое читают.')],
  [T('Input fields, search, keyboard','Поля ввода, поиск, клавиатура'),T('Typing needs a place that stands still.','Печатать удобно только в неподвижное поле.')],
  [T('Highlighted words in a text and in a typo','Выделенные слова в тексте и буквы в опечатке'),T('Part of the text.','Это часть текста.')],
  [T('Text buttons, icons, Back, Close','Кнопки-надписи, значки, «Назад», «Закрыть»'),T('No body that could flow. A reaction stays: 2 pt down.','У них нет формы, которая могла бы течь. Отклик прежний: 2 pt вниз.')],
  [T('Inactive button','Неактивная кнопка'),T('Does not answer to a touch, and this is how you see it.','Не отвечает на касание, так и видно, что она неактивна.')],
  [T('Windows with a question: delete, save, leave','Окна с вопросом: удалить, сохранить, выйти'),T('A serious moment, playing would be out of place.','Серьёзный момент, игра тут ни к чему.')],
  [T('Notes, reasons, errors','Пояснения, причины, ошибки'),T('They have to be read at once.','Их нужно прочитать сразу.')],
  [T('Photos, crop frame, Add a photo','Фото, рамка обрезки, «Ещё фото»'),T('Accuracy matters: the frame goes exactly after the finger.','Нужна точность: рамка идёт ровно за пальцем.')],
  [T('Dragging a language, swipe to delete','Перетаскивание языка, смахивание для удаления'),T('The row is already moved by the finger.','Строку и так ведёт палец.')],
  [T('Wheel with a number, camera, share, file choice','Барабан с числом, камера, «Поделиться», выбор файла'),T('Belong to the phone.','Это окна самого телефона.')],
  [T('Upper bar, moving between screens','Верхняя панель, переходы между экранами'),T('Used all the time, must be quick and familiar.','Ими пользуются постоянно, нужны быстрые и привычные.')]
];
const tableView = () => `<div class="sheet95"><h1>${T('What flows and what does not','Что течёт, а что не трогаем')}</h1>
  <p>${T('One rule: a control moves only while it waits, changes or is touched. The action happens at once, the ink catches up. The size of the touch area stays the same.','Правило одно: элемент движется, только пока ждёт, меняется или его трогают. Действие срабатывает сразу, чернила догоняют. Область касания прежняя.')}</p>
  <h2>${T('If built in parts, in this order','Если делать по частям, то в таком порядке')}</h2><ol>${PLAN95.map((t, i) => `<li><b>${t}.</b> ${[T('The most visible part, and the one you asked for.','Заметнее всего, и с этого началась идея.'),T('The same ink where the app keeps you waiting.','Те же чернила везде, где приложение просит подождать.'),T('One moving drop for three controls.','Одна капля на три элемента.'),T('The button edge already exists, answers get it too.','Край кнопки уже сделан, его получат и ответы.'),T('Nice to have. Can wait.','Приятно, но подождёт.')][i]}</li>`).join('')}</ol>
  <h2>${T('Flows','Течёт')}</h2><div class="tw" tabindex="0" role="region" aria-label="${T('Flows','Течёт')}"><table><thead><tr>${[T('Element','Элемент'),T('What flows','Что течёт'),T('When','Когда'),T('With Reduce Motion','С «Уменьшить движение»'),T('Part','Часть')].map(h => `<th scope="col">${h}</th>`).join('')}</tr></thead><tbody>${FLOWS.map(([n, w, f, t, s, p, id]) => `<tr><th scope="row"><a href="${url({view:'', screen:id})}">${n}</a><small>${w}</small></th><td data-h="${T('What flows','Что течёт')}">${f}</td><td data-h="${T('When','Когда')}">${t}</td><td data-h="${T('With Reduce Motion','С «Уменьшить движение»')}">${s}</td><td data-h="${T('Part','Часть')}">${p}</td></tr>`).join('')}</tbody></table></div>
  <h2>${T('Already flows, stays as it is','Уже течёт, оставляем как есть')}</h2><table class="two95"><tbody>${ALREADY.map(([a, b]) => `<tr><th scope="row">${a}</th><td>${b}</td></tr>`).join('')}</tbody></table>
  <h2>${T('Do not touch','Не трогаем')}</h2><table class="two95"><tbody>${STILL.map(([a, b]) => `<tr><th scope="row">${a}</th><td>${b}</td></tr>`).join('')}</tbody></table>
  <h2>${T('Offered separately: tilt','Отдельное предложение: наклон')}</h2><p>${T('The ink in the waiting bar could also listen to the tilt of the phone, like the blots do. Off by default. To try it, open the waiting bar on the screen and turn on “Tilt moves the ink” in the panel.','Чернила в полосе ожидания могли бы слушаться и наклона телефона, как кляксы. По умолчанию выключено. Чтобы попробовать, откройте полосу на экране и включите в панели «Наклон двигает чернила».')}</p></div>`;
console.assert(FLOWS.every(r => r.length === 7 && PLAN95[r[5] - 1] && S.some(s => s.id === r[6])), 'table: a missing cell, part or screen');
if (tab95) document.querySelector('.page95').innerHTML = tableView();
