# WordLens · WoW Forever

Учи английский, русский и французский прямо в игре. Зажми **Alt** и наведи курсор на любой текст: предмет, заклинание, талант, задание, окно Polestar или моба. Слово подсвечивается, рядом появляется карточка с переводом, другими значениями и примерами из игры. **S** или клик сохраняет слово в словарь вместе с предложением, где оно встретилось.

- **Закреплённая подсказка.** Подсказка заклинания или предмета остаётся на месте, пока держишь Alt: можно водить мышью по словам описания и кликом сохранять их.
- **Больше, чем названия.** Формы слов (wolves → wolf, волков → волк), названия до 5 слов (Seal of the Crusader) и около 26 тыс. обычных слов, переведённых по параллельным текстам игры. Значение многозначного слова выбирается по тому, как его использует игра: «Seal» в заклинаниях — это «печать».
- **Французский с артиклями.** Артикль окрашен по роду (le голубой, la розовый), рядом строка «ж. р. · une épée · мн.: les épées». Отдельный режим практики «Род».
- **Словарь и практика** (`/wl`). Мои слова и недавние. Карточки, выбор из 4, «Впиши», «Род (FR)». Интервальное повторение: через день, 3 дня, неделю, 3 недели; дни подряд и повторения за сегодня.
- **Свой вид.** Тёплый графит, один фиолетовый акцент, шрифт Geist, скругления и мягкая тень.

Если что-то не переводится, включи `/wl debug` и подержи Alt над текстом: в чате появится, в чём причина.

## Установка

[Скачать WordLens 0.6.0](https://github.com/Simplepres/WordLens/archive/refs/heads/main.zip) (архив ветки main), из него скопировать папку `WordLens` в `World of Warcraft/_forever_/Interface/AddOns` и **полностью перезапустить игру**: новые файлы `/reload` не загружает. Раздел [Releases](https://github.com/Simplepres/WordLens/releases) пока содержит только старую 0.2.0.

## English

Hold Alt and point at any text in WoW Forever: the word is highlighted and a card shows its translation (EN, RU, FR), other meanings and examples from the game. Spell and item tooltips stay pinned while you hold the key, so you can move over their words. Press S or click to save; review with cards, multiple choice, typing, French gender and spaced repetition (`/wl`).

## Данные и лицензии

Названия и строки игры — из пакетов Forever Rosetta Stone enUS, ruRU и frFR (`WordLens/Rosetta-License.md`); игровые тексты © Blizzard Entertainment. `WordLens/build.py` собирает `Lexicon.lua`, `tools/build_examples.py` по нему собирает `Examples.lua`: примеры, род французских существительных, переводы обычных слов и выбор значений. Шрифт Geist: SIL Open Font License (`WordLens/Fonts/Geist-OFL.txt`). Текстуры: `tools/build_media.py`.

## Проверки

- `lua5.1 tests/run_wordlens.lua`: 86 офлайн-проверок на заглушках WoW API с настоящими данными.
- `python3 tests/check_glyphs.py`: все символы, которые может показать аддон, есть в шрифте.

Это не замена проверки в клиенте.
