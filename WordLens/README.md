# WordLens · WoW Forever

Зажми **Alt** (или Ctrl, Shift — в настройках) и наведи курсор на любой текст. Переводимое **подсвечивается** мягкой фиолетовой рамкой поверх любых подсказок, рядом появляется карточка:

- слово и перевод; у французских существительных — с артиклем, окрашенным по роду (**le** голубой, **la** розовый), и строкой «ж. р. · une épée · мн.: les épées»;
- другие значения («также: …»);
- **примеры из игры**: до трёх фраз с этим словом и их перевод;
- **S** или кнопка **+**: сохранить слово вместе с предложением, где оно встретилось.

**Закреплённая подсказка.** Если зажать клавишу, когда видна подсказка заклинания, таланта или предмета, она закрепляется на месте в окне WordLens. Курсор можно увести со значка и водить по словам описания. Карточка встаёт сбоку и не пропадает, пока не наведёшь на другое слово, так что до «+» можно спокойно дотянуться. Клик по слову сохраняет его в словарь, правый клик или отпущенная клавиша закрывают подсказку.

Где работает: подсказки предметов (и окна сравнения, и ссылки из чата), таланты и заклинания, задания (окно, журнал, трекер, DialogueUI), кнопки и окна интерфейса, Polestar и другие аддоны (даже окна, которые не реагируют на мышь), мобы и объекты в мире (по их подсказке). Если надпись другого аддона выдаёт ошибку, поиск её пропускает и идёт дальше. Разметка игры (`|n`, значки, ссылки) поиску не мешает.

Если где-то текст не переводится, введи `/wl debug` и подержи клавишу над этим текстом: в чате появится, какой текст под курсором и почему он не переведён (нет в словаре, текст скрыт игрой, окно защищено). Повторный `/wl debug` выключает.

Понимает формы слов (wolves → wolf, волков → волк, loups → loup) и названия до 5 слов (Linen Cloth, Seal of the Crusader).

**Обычные слова.** Словарь игры — это в основном названия. Перевод обычных слов (soft → мягкий, melee → ближний, only → только) WordLens вычисляет по 76 тыс. параллельных строк игры EN/RU/FR: в карточке у них пометка «≈ перевод по текстам игры». Так же выбирается значение многозначного слова: в заклинаниях «Seal» — это «печать», а «тюлень» остаётся в «также». Во французском убирает элизию и артикли при поиске (l'épée, la forêt, des loups) и подсвечивает слово вместе с артиклем.

## Словарь

Книга у миникарты или `/wl`. Две вкладки:
- **Мои слова**: перевод и уровень. Наведи на строку, чтобы увидеть предложение, где слово встретилось. ЛКМ — повторить, ПКМ — удалить.
- **Недавние**: последние 40 слов, которые ты смотрел. ЛКМ — добавить в словарь.

## Практика

- **Карточки**: слово и предложение, где ты его встретил, затем «Показать перевод» и «Помню» / «Не помню».
- **Выбор**: 4 варианта ответа (`/wl test`).
- **Впиши**: набери перевод и нажми Enter (`/wl type`). Регистр, ё/е и точка в конце не важны. Французское существительное без артикля не засчитывается: аддон подскажет «Нужен артикль».
- **Род (FR)**: le или la, а перед гласной un или une (`/wl fr`).
- Кнопка направления меняет его: с изучаемого языка или на него.

Интервальное повторение: уровень 1 — сразу, 2 — через день, 3 — через 3 дня, 4 — через неделю, 5 — через 3 недели. Ошибка возвращает слово на уровень 1. Вверху окна видно, сколько слов ждут повторения. Внизу — сколько повторений сегодня и сколько дней подряд ты занимаешься. При входе в игру чат напомнит о словах к повторению.

## На ходу

- **Мини-окно**: кнопка с булавкой в шапке книги или `/wl mini`. Маленькая карточка остаётся на экране, пока ты ходишь: слово, «Показать», «Помню» / «Не помню». Её можно перетащить, место запоминается.
- **В полёте**: на грифоне или виверне появляется плашка «Повторить». Она открывает мини-окно и исчезает после посадки.
- **Зима**: с 15 декабря по 15 января в книге и мини-окне идёт снег, при входе — поздравление (один раз за зиму). `/wl snow` включает и выключает снег в любое время года.
- **Награды**: верный ответ вспыхивает зелёным кругом с «+1» (или «x5» в серии), ошибка встряхивает слово. Достижения выезжают сверху: первое слово, 10, 50 и 100 слов, первое выученное слово, 5 и 15 верных подряд, 20 повторений за день, 3 и 7 дней подряд, урок в полёте.

## Настройки

ПКМ по книге: языки (EN, RU, FR), клавиша, размер, закрепление подсказки, подсветка, слова и фразы в тексте, поиск во всех окнах, оригинал, другие значения, примеры, сохранение. В «Назначении клавиш» → «Аддоны» можно задать свои клавиши для «Сохранить слово под курсором» и «Открыть словарь».

## Вид

Свой стиль, по мотивам приложения Blans: тёплый графит, один фиолетовый акцент только для выбранного и активного, шрифт Geist, тонкие линии, скругления (12 у окон, 7 у кнопок), мягкая тень, просторные отступы, переключатели в настройках. Оформление у других аддонов WordLens не берёт. Весь текст выводится встроенным шрифтом Geist (Fonts/, лицензия OFL), поэтому квадратиков вместо букв нет. Исключение — три редких символа, которые встречаются по одному разу на 76 тыс. строк словаря. Текстуры собирает `python3 tools/build_media.py`.

Иконки на кнопках — набор [Lucide](https://lucide.dev) (лицензия ISC, Media/Icons/Lucide-LICENSE.txt), их собирает `python3 tools/build_icons.py`. Значок аддона (линза с буквами A и Я) нарисован для WordLens. Картинка в шапке книги — своя, нарисована `python3 tools/make_hero.py`. Чтобы поставить свою: `python3 tools/make_hero.py картинка.png` — она обрежется до 4:1, скруглится и растворится в фоне. После замены файла игру нужно перезапустить полностью.

## Ограничения

- Текст чата и защищённый текст игры недоступны аддонам.
- Перенос строк определяется приблизительно, поэтому в длинных текстах подсветка может сдвинуться на соседнее слово.
- Род известен для 2,9 тыс. французских существительных: он взят из артиклей в текстах игры.
- Новые файлы подхватываются только после полного перезапуска игры, `/reload` их не загружает.

## English

Hold Alt and point at any text (a spell or item tooltip is pinned in place so you can move over its words and click one to save it): it is highlighted and a card shows the translation (French nouns with a gender-coloured article), other meanings and examples from the game. Press S or click + to save the word with its sentence. `/wl` opens the dictionary (my words, recent look-ups); practice with cards, multiple choice, typing or French gender, with spaced repetition.

## Data

Offline names and labels come from the installed Forever Rosetta Stone enUS, ruRU and frFR data packs (see Rosetta-License.md). Game strings © Blizzard Entertainment. `Examples.lua` (usage examples and French genders) is built from `Lexicon.lua` by `tools/build_examples.py`. `Forms.lua` (lemmas via spaCy and pymorphy3, IBM Model 1 aligned translations, Wiktionary EN/RU/FR translations, French genders and IPA from Kaikki.org, CC BY-SA) is built by `tools/build_wikt.py`, `tools/build_ipa.py` and `tools/build_forms.py`, then **packed by `tools/pack_forms.py`**: only words that can appear in game texts or are common in the language are kept, and every table is one string read on first use (Forms.lua 11.3 → 6.1 MB, memory 29 → 6 MB, load 0.33 → 0.04 s). `English.lua` holds the English core for learners: the most frequent words, contractions, irregular plurals and phrasal verbs ("picks up" → pick up), checked before the game's UI labels. The IPA font is Noto Sans cut down to the characters it shows (569 → 103 KB, OFL).

The build tools and their Python environment (`tools/.venv`, `tools/.cache`, about 230 MB) do not belong in the addon folder: keep them next to it, in the project folder.

## Checks

`python3 tests/test_lookup.py` (51 checks: lookups, lemmas, aligned translations, IPA, French, verbs, UI) and `python3 tests/test_english.py` (29 checks: the English core, contractions, phrasal verbs, irregular plurals, the packed data) and `python3 tests/test_extras.py` (89 checks: icons, banner, celebrations, achievements, mini window, flights, snow) run the real addon files in .toc order on a WoW API mock via lupa. Not a replacement for a check in the game.
