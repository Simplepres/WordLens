# WordLens · WoW Forever

Учи английский, русский и французский прямо в игре. Зажми **Alt** и наведи курсор на любой текст: предмет, заклинание, талант, задание, окно Polestar или моба. Слово подсвечивается, рядом появляется карточка с переводом, другими значениями и примерами из игры. **S** или клик сохраняет слово в словарь вместе с предложением, где оно встретилось.

- **Закреплённая подсказка.** Подсказка заклинания или предмета остаётся на месте, пока держишь Alt: можно водить мышью по словам описания и кликом сохранять их.
- **Больше, чем названия.** Формы слов (wolves → wolf, волков → волк), названия до 5 слов (Seal of the Crusader) и около 26 тыс. обычных слов, переведённых по параллельным текстам игры. Значение многозначного слова выбирается по тому, как его использует игра: «Seal» в заклинаниях — это «печать».
- **Французский с артиклями.** Артикль окрашен по роду (le голубой, la розовый), рядом строка «ж. р. · une épée · мн.: les épées». Отдельный режим практики «Род».
- **Словарь и практика** (`/wl`). Мои слова и недавние. Карточки, выбор из 4, «Впиши», «Род (FR)». Интервальное повторение: через день, 3 дня, неделю, 3 недели; дни подряд и повторения за сегодня.
- **На ходу.** Мини-окно с карточкой закрепляется на экране (`/wl mini` или булавка в шапке книги): идёшь и повторяешь. В полёте на грифоне появляется кнопка «Повторить».
- **Награды.** Верный ответ вспыхивает зелёным кругом с «+1», серии и достижения (10/50/100 слов, 5 и 15 подряд, дни подряд, урок в полёте) выезжают плашкой сверху.
- **Произношение и английский.** Транскрипция (IPA или русскими буквами), формы слов, около 200 частых слов, сокращения (can't, I'll) и фразовые глаголы (pick up, turn in).
- **Свой вид.** Тёплый графит, один фиолетовый акцент, шрифт Geist, иконки Lucide на кнопках, картинка-баннер в шапке книги, свой значок у миникарты.

Если что-то не переводится, включи `/wl debug` и подержи Alt над текстом: в чате появится, в чём причина.

## Установка

[Скачать WordLens 0.7.0](https://github.com/Simplepres/WordLens/archive/refs/heads/main.zip) (архив ветки main), из него скопировать папку `WordLens` в `World of Warcraft/_forever_/Interface/AddOns` и **полностью перезапустить игру**: новые файлы `/reload` не загружает. Раздел [Releases](https://github.com/Simplepres/WordLens/releases) пока содержит только старую 0.2.0.

## English

Hold Alt and point at any text in WoW Forever: the word is highlighted and a card shows its translation (EN, RU, FR), other meanings and examples from the game. Spell and item tooltips stay pinned while you hold the key, so you can move over their words. Press S or click to save; review with cards, multiple choice, typing, French gender and spaced repetition (`/wl`).

## Данные и лицензии

Названия и строки игры — из пакетов Forever Rosetta Stone enUS, ruRU и frFR (`WordLens/Rosetta-License.md`); игровые тексты © Blizzard Entertainment. `WordLens/build.py` собирает `Lexicon.lua`, `tools/build_examples.py` по нему собирает `Examples.lua`: примеры, род французских существительных, переводы обычных слов и выбор значений. Формы слов, переводы по выравниванию и транскрипции собирают `tools/build_forms.py`, `tools/build_wikt.py` (Wiktionary через Kaikki, CC BY-SA) и `tools/build_ipa.py`; `tools/pack_forms.py` ужимает `Forms.lua` до слов игры. Шрифты Geist и Noto Sans (подмножество для IPA): SIL Open Font License (`WordLens/Fonts/`). Иконки: [Lucide](https://lucide.dev), ISC (`WordLens/Media/Icons/Lucide-LICENSE.txt`), `tools/build_icons.py`; значок аддона и баннер нарисованы для WordLens (`tools/make_hero.py картинка.png` ставит свою картинку в баннер). Текстуры окон: `tools/build_media.py`.

## Проверки

Нужен `pip install lupa pillow fonttools`.

- `python3 tests/test_lookup.py`: переводы, формы слов, транскрипции, французский, глаголы, вкладки книги.
- `python3 tests/test_english.py`: английское ядро, сокращения, фразовые глаголы, упакованные данные (29).
- `python3 tests/test_extras.py`: иконки, баннер, анимации, достижения, мини-окно, полёты (81).
- `python3 tests/check_glyphs.py`: все символы, которые может показать аддон, есть в шрифте.

Это не замена проверки в клиенте.
