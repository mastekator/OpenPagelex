// The text of the README. English is what gets published, Russian is a translation for reading before approval.
// ?lang wins, then the last choice. Without a choice the README is English and the notes around it are Russian.
const Q = new URLSearchParams(location.search), keep = k => { const v = Q.get(k); if (v != null) sessionStorage.setItem('v-' + k, v); return v ?? sessionStorage.getItem('v-' + k) ?? ''; };
const LANG = keep('lang'), UI = LANG || 'ru', DOC = LANG || 'en';
const T = (en, ru) => DOC === 'ru' ? ru : en, N = (en, ru) => UI === 'ru' ? ru : en;
const ALT = {
  banner:'OpenPagelex. Learn a language from your own textbook. A smiling blue ink blot climbs out of an open book. Ink drops fall around it, each with the word “rain” in another language: Indonesian, German, Japanese, Spanish and French.',
  social:'OpenPagelex. Learn a language from your own textbook. A smiling blue ink blot climbs out of an open book under a rain of words.',
  snap:'1. Snap the page. Three photos of a lesson, ready to crop and send.',
  check:'2. Check the words. A list of words with translations; one is marked “AI is not sure”.',
  review:'3. Review. A pink ink blot asks what “kehujanan” means; four answers to choose from.',
  inside:'Two screens and a laughing amber ink blot. A short text with the words of the lesson highlighted and one of them translated. A spelling exercise: “jendla” is accepted as “jendela” with a typo.'
};
const ABOUT = {
  text:() => T('Snap a page of your textbook, check the words, review them for a few minutes a day. Any language, your own AI key, no server. iPhone and Android.','Сфотографируйте страницу учебника, проверьте слова, повторяйте их несколько минут в день. Любой язык, свой ключ ИИ, без сервера. iPhone и Android.'),
  topics:['language-learning','vocabulary','spaced-repetition','flashcards','textbook','flutter','dart','ios','android','gemini','text-to-speech','offline-first']
};
const link = (t, to = '') => `<a href="${to || '#'}"${to ? '' : ' data-dead'}>${t}</a>`;
const README = () => `
<p>${Mark.banner(DARK)}</p>
<p class="badges"><span class="badge" role="img" aria-label="License: AGPL-3.0"><b>license</b><i>AGPL-3.0</i></span> <span class="badge ok" role="img" aria-label="CI: passing"><b>CI</b><i>passing</i></span></p>
<p>${T('Take a photo of a page in your textbook. AI finds the words and translates them, you check the list, and the app brings each word back when it’s time to review it. For iPhone and Android. It’s not in the app stores: you build it yourself, step by step.','Сфотографируйте страницу своего учебника. ИИ найдёт слова и переведёт их, вы проверите список, а приложение вернёт каждое слово, когда его пора повторить. Для iPhone и Android. В магазинах приложений его нет: вы собираете его сами, по шагам.')}</p>
<p>${T(`Study any language, with translations into the languages you know. You bring your own AI key. Google has a free plan, and it comes with ${link('limits and terms','#data')} worth reading first. No AI? Type the words in: reviews and exercises work without it.`,`Учите любой язык, с переводами на языки, которые вы знаете. Ключ ИИ свой. У Google есть бесплатный тариф, но сначала прочитайте про его ${link('лимиты и условия','#data')}. Без ИИ слова можно ввести вручную: повторение и упражнения работают и так.`)}</p>
<h2>${T('How it works','Как это работает')}</h2>
<p class="steps">${step('amber','Snap the page','photos','blot','','snap')} ${step('pink','Check the words','check','amber','','check')} ${step('blue','Review','review-q','pink','good','review')}</p>
<ol>
<li><strong>${T('Snap the page.','Сфотографируйте страницу.')}</strong> ${T('Up to four photos at a time. Crop them and see exactly what the AI will get. Nothing is sent until you say so.','До четырёх фото за раз. Обрежьте их и посмотрите, что именно получит ИИ. Без вашего согласия ничего не уходит.')}</li>
<li><strong>${T('Check the words.','Проверьте слова.')}</strong> ${T('Fix a translation, remove what you don’t need. If the AI wasn’t sure about a word, it’s marked. Only the words you save go into review.','Поправьте перевод, уберите лишнее. Слова, в которых ИИ не уверен, отмечены. В повторение попадут только те, что вы сохраните.')}</li>
<li><strong>${T('Review.','Повторяйте.')}</strong> ${T('See the word, recall it, catch it by ear. The app checks your answer and picks the day the word comes back.','Узнайте слово, вспомните его, поймайте на слух. Приложение проверит ответ и выберет день, когда слово вернётся.')}</li>
</ol>
<h2>${T('What’s inside','Что внутри')}</h2>
<p>${wide()}</p>
<ul>
<li><strong>${T('Texts made of your words.','Тексты из ваших слов.')}</strong> ${T('AI writes a short text with the words of the lesson. Tap a highlighted word to see what it means, or open the full translation. Saved texts work offline.','ИИ пишет короткий текст со словами параграфа. Нажмите на выделенное слово, чтобы увидеть перевод, или откройте перевод целиком. Сохранённые тексты читаются без сети.')}</li>
<li><strong>${T('Typing, when you’re ready.','Ввод, когда вы готовы.')}</strong> ${T('Pick a word right three times in a row on different days, and from then on you type it yourself. A one-letter typo in a longer word still counts as correct.','Три раза подряд в разные дни выбрали слово верно — дальше вводите его сами. Опечатка в одну букву в длинном слове ошибкой не считается.')}</li>
<li><strong>${T('Exercises before class.','Упражнения перед уроком.')}</strong> ${T('Spelling and dictation for a whole lesson. They don’t change your review dates.','«Написание» и «Диктант» по всему параграфу. Даты повторения они не меняют.')}</li>
<li><strong>${T('Every word out loud.','Каждое слово вслух.')}</strong> ${T('Your phone’s own voice works offline. For a livelier one, turn on Google Gemini, which works with a free key too, and download the audio of a whole lesson.','Голос телефона работает без сети. Нужен живее — включите Google Gemini, ему тоже хватает бесплатного ключа, и скачайте озвучку целого параграфа.')}</li>
<li><strong>${T('A blot that cheers up.','Клякса, которая веселеет.')}</strong> ${T('It starts the day big and calm and gets smaller and happier as you review. No points, no streaks, no guilt.','Утром она большая и спокойная, а с каждым ответом меньше и счастливее. Без очков, серий и чувства вины.')}</li>
<li><strong>${T('Backup in one file.','Копия в одном файле.')}</strong> ${T('Move your words and progress between iPhone and Android, or keep a spare copy.','Перенесите слова и прогресс с iPhone на Android и обратно или храните запасную копию.')}</li>
<li><strong>${T('Accessibility.','Доступность.')}</strong> ${T('Light and dark themes, large text, screen readers and a Reduce motion switch. The app itself speaks English and Russian.','Светлая и тёмная тема, крупный текст, чтение с экрана и переключатель «Уменьшить движение». Интерфейс — на английском и русском.')}</li>
</ul>
<p>${T('You study one language at a time. There is no sync between devices: the backup file moves your data.','Изучаемый язык один. Синхронизации между устройствами нет: данные переносит файл копии.')}</p>
<h2>${T('Install','Установка')}</h2>
<p>${T('OpenPagelex is not in the App Store or Google Play. You build it on your own computer and install it over a cable, step by step:','OpenPagelex нет в App Store и Google Play. Вы собираете его на своём компьютере и ставите по кабелю, шаг за шагом:')}</p>
<table><thead><tr><th>${T('Phone','Телефон')}</th><th>iPhone</th><th>Android</th></tr></thead><tbody>
<tr><td><strong>${T('Guide','Инструкция')}</strong></td><td>${link(T('Install on an iPhone','Установка на iPhone'),'https://github.com/mastekator/OpenPagelex/blob/main/docs/install-ios.md')}</td><td>${link(T('Install on an Android phone','Установка на Android'),'https://github.com/mastekator/OpenPagelex/blob/main/docs/install-android.md')}</td></tr>
<tr><td><strong>${T('You need','Понадобится')}</strong></td><td>${T('A Mac with Xcode and Flutter, a free Apple ID','Mac с Xcode и Flutter, бесплатный Apple ID')}</td><td>${T('A computer with Flutter and the Android SDK','Компьютер с Flutter и Android SDK')}</td></tr>
<tr><td><strong>${T('System','Система')}</strong></td><td>${T('iOS 15 or newer','iOS 15 или новее')}</td><td>${T('Android 7.0 or newer','Android 7.0 или новее')}</td></tr>
<tr><td><strong>${T('Works for','Сколько работает')}</strong></td><td>${T('7 days, then you install it again over the old one. Your words stay.','7 дней, потом ставите ещё раз поверх. Слова остаются.')}</td><td>${T('No time limit. Keep your signing key: every update needs the same one.','Без срока. Сохраните ключ подписи: он нужен для каждого обновления.')}</td></tr>
</tbody></table>
<p>${T('<strong>Then add an AI key, or skip it.</strong> The app shows where to get a free Google Gemini key. A key from Anthropic or OpenAI works too. The free plan has a limit; when it runs out, try again later or type the words in.','<strong>Потом добавьте ключ ИИ или пропустите этот шаг.</strong> Приложение покажет, где взять бесплатный ключ Google Gemini. Подойдёт и ключ Anthropic или OpenAI. У бесплатного тарифа есть лимит: когда он кончится, повторите позже или введите слова вручную.')}</p>
<p>${T('<strong>Save a backup before you reinstall.</strong> If you delete the app, your words are deleted with it.','<strong>Перед переустановкой сохраните копию.</strong> Вместе с приложением удаляются и слова.')}</p>
<h2 id="data">${T('Where your data goes','Куда уходят данные')}</h2>
<p>${T('OpenPagelex has no server, no accounts and no analytics. Your lessons live on your phone. Something leaves it only when you use AI, and it goes straight to the provider you chose.','У OpenPagelex нет сервера, аккаунтов и аналитики. Параграфы хранятся на телефоне. Что-то уходит с него, только когда вы пользуетесь ИИ, и сразу к провайдеру, которого вы выбрали.')}</p>
<table><thead><tr><th>${T('Data','Данные')}</th><th>${T('Stays on your phone','Остаётся на телефоне')}</th><th>${T('Leaves it','Уходит')}</th></tr></thead><tbody>
${[
  [T('Page photos','Фото страниц'), T('Until you save the lesson, then they are deleted','Пока вы не сохраните параграф, потом удаляются'), T('The cropped photos, without the place and time they were taken, each time you tap Send','Обрезанные фото без места и времени съёмки, каждый раз, когда вы нажимаете «Отправить»')],
  [T('Words and translations','Слова и переводы'), T('Yes','Да'), T('Only for a new text: the words of that lesson with one translation each, after you tap Send','Только для нового текста: слова этого параграфа с одним переводом у каждого, после «Отправить»')],
  [T('Voice','Озвучка'), T('Yes, recordings are kept for offline use','Да, записи хранятся, чтобы звучать без сети'), T('With your phone’s voice, nothing. With the Gemini voice, a word the first time you hear it, or up to 15 words per request when you download a lesson','С голосом телефона — ничего. С голосом Gemini — слово, когда оно звучит впервые, или до 15 слов в запросе, когда вы скачиваете озвучку параграфа')],
  [T('Notes and progress','Заметки и прогресс'), T('Yes','Да'), T('Never','Никогда')],
  [T('AI keys','Ключи ИИ'), T('In Keychain or Keystore','В Keychain или Keystore'), T('Each key only to its own provider. Never in a backup','Каждый ключ — только своему провайдеру. В копию не попадают')],
  [T('Backup file','Файл копии'), T('Wherever you save it','Там, куда вы его сохраните'), T('Only if you share it yourself','Только если вы сами его отправите')]
].map(([a, b, c]) => `<tr><td><strong>${a}</strong></td><td>${b}</td><td>${c}</td></tr>`).join('')}
</tbody></table>
<p>${T(`<strong>About Google’s free plan.</strong> Google may use the photos and words you send to improve its products, and people may read them. Crop out anything personal. Google’s terms also require you to be 18 or older and ask for a paid plan when an app is offered to people in the EEA, Switzerland or the UK. Read ${link('the terms','https://ai.google.dev/gemini-api/terms')} before you get a key.`,`<strong>О бесплатном тарифе Google.</strong> Google может использовать отправленные фото и слова, чтобы улучшать свои продукты, и их могут читать люди. Личное обрезайте. По условиям Google вам должно быть не меньше 18 лет, а приложениям для людей из ЕЭЗ, Швейцарии и Великобритании нужен платный тариф. Прочитайте ${link('условия','https://ai.google.dev/gemini-api/terms')}, прежде чем получать ключ.`)}</p>
<h2>${T('Questions and ideas','Вопросы и идеи')}</h2>
<p>${T(`Open an ${link('issue','https://github.com/mastekator/OpenPagelex/issues')}. Please don’t attach photos or text from real textbooks: they belong to their publishers. Made-up examples are perfect.`,`Создайте ${link('issue','https://github.com/mastekator/OpenPagelex/issues')}. Пожалуйста, не прикладывайте фото и тексты из настоящих учебников: они принадлежат издательствам. Выдуманные примеры подойдут отлично.`)}</p>
<h2>${T('License','Лицензия')}</h2>
<p>${T(`${link('AGPL-3.0','https://github.com/mastekator/OpenPagelex/blob/main/LICENSE')}. If you offer a modified version to others, share its source too. The Shantell Sans font is under the ${link('SIL Open Font License','https://github.com/mastekator/OpenPagelex/blob/main/assets/fonts/ShantellSans-OFL.txt')}.`,`${link('AGPL-3.0','https://github.com/mastekator/OpenPagelex/blob/main/LICENSE')}. Если предлагаете другим изменённую версию, откройте и её исходный код. Шрифт Shantell Sans — под лицензией ${link('SIL Open Font License','https://github.com/mastekator/OpenPagelex/blob/main/assets/fonts/ShantellSans-OFL.txt')}.`)}</p>`;
