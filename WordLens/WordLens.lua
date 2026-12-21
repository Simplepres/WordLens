-- WordLens: hold a key, point at text, see the word highlighted with its translation,
-- other meanings and examples from the game. Save words, review them as cards or a test.
local _,L=...
local db
local langs={'EN','RU','FR'}
local langNames={'английский','русский','французский'}
local locale=({ruRU=2,frFR=3})[GetLocale()] or 1
local keys={IsAltKeyDown,IsControlKeyDown,IsShiftKeyDown}
local keyNames={'Alt','Ctrl','Shift'}
-- Bundled Geist (OFL): the client's own font file lacks some of the characters shown
-- (·, —, accents, Cyrillic in some clients) and a font file never falls back to another.
local FONT='Interface\\AddOns\\WordLens\\Fonts\\Geist-Regular.ttf'
local FONT_MEDIUM='Interface\\AddOns\\WordLens\\Fonts\\Geist-Medium.ttf'
local FONT_IPA='Interface\\AddOns\\WordLens\\Fonts\\NotoSans-IPA.ttf'
-- Fonts are loaded during the loading screen, not on the first hover (where the first
-- card would be measured before its font is ready and redraw a moment later).
do
 local warm=CreateFrame('Frame',nil,UIParent); warm:SetSize(1,1); warm:SetPoint('TOPLEFT',-100,100); warm:SetAlpha(0)
 for _,file in ipairs({FONT,FONT_MEDIUM,FONT_IPA}) do
  for _,size in ipairs({10,11,12,13,14,15,17,19,24,30}) do
   local t=warm:CreateFontString(nil,'OVERLAY'); t:SetFont(file,size,''); t:SetText('Aa Яя Éé 0 ɛɔʁʃˈ'); t:SetPoint('TOPLEFT')
  end
 end
end

-- Text helpers ----------------------------------------------------------------------
local accents={}
local upper='АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯÀÂÄÆÇÉÈÊËÎÏÔÖÙÛÜŸŒ'
local lower='абвгдеёжзийклмнопрстуфхцчшщъыьэюяàâäæçéèêëîïôöùûüÿœ'
for i=1,#upper,2 do accents[upper:sub(i,i+1)]=lower:sub(i,i+1) end
-- Same fold as tools/build_examples.py and the sort order of L.index.
local function fold(s)
 return (s:gsub('[A-Z]',string.lower):gsub('[\194-\223][\128-\191]',accents))
end
local function split(s) return {strsplit('\t',s)} end
local function field(row,lang) return split(row)[lang] end
-- Game text without its escape codes: colours, |n line breaks, icons, links, ||, NBSP.
local function plain(s)
 return (s:gsub('|cn[^:]+:',''):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('|n','\n'):gsub('|T.-|t',''):gsub('|A.-|a',''):gsub('|H.-|h(.-)|h','%1'):gsub('|K.-|k','?'):gsub('|W',''):gsub('|w',''):gsub('||','|'):gsub('\194\160',' '):gsub('\226\128\175',' '))
end

-- Helper to index tab-separated EN/RU/FR lines without overwriting earlier entries.
local function loadDict(blob)
 local t={{},{},{}}
 for line in blob:gmatch('[^\n]+') do
  local parts=split(line)
  if #parts>=3 then
   for lang=1,3 do
    local k=fold(parts[lang]):gsub('’',"'")
    if k~='' and not t[lang][k] then t[lang][k]=line end
   end
  end
 end
 return t
end

-- Everyday words and menu terms the game data lacks or translates oddly (checked first).
local basic=loadDict([[
Damage	Урон	Dégâts
Armor	Броня	Armure
Strength	Сила	Force
Agility	Ловкость	Agilité
Intellect	Интеллект	Intelligence
Stamina	Выносливость	Endurance
Spirit	Дух	Esprit
Requires Level	Требуется уровень	Niveau requis
Sell Price	Цена продажи	Prix de vente
Binds when equipped	Становится персональным при надевании	Lié quand équipé
Binds when picked up	Становится персональным при поднятии	Lié quand ramassé
Accept	Принять	Accepter
Decline	Отклонить	Refuser
Quest Log	Журнал заданий	Journal des quêtes
Sword	Меч	Épée
Kill	Убить	Tuer
Slain	Убито	Tué
Bring	Принести	Apporter
Collect	Собрать	Ramasser
Find	Найти	Trouver
Return	Вернуться	Retourner
Speak	Говорить	Parler
Talk	Поговорить	Discuter
Deliver	Доставить	Livrer
Defeat	Победить	Vaincre
Gather	Собирать	Récolter
Travel	Путешествовать	Voyager
Report	Доложить	Faire un rapport
Destroy	Уничтожить	Détruire
Search	Искать	Chercher
Protect	Защищать	Protéger
Recover	Вернуть	Récupérer
Boar	Кабан	Sanglier
Wild	Дикий	Sauvage
Forest	Лес	Forêt
North	Север	Nord
South	Юг	Sud
West	Запад	Ouest
East	Восток	Est
Near	Рядом с	Près de
Behind	Позади	Derrière
Between	Между	Entre
With	С	Avec
From	Из	De
Meat	Мясо	Viande
Hide	Шкура	Peau
Reward	Награда	Récompense
Help	Помощь	Aide
Wolf	Волк	Loup
Chest	Грудь	Torse
Head	Голова	Tête
Health	Здоровье	Vie
Level	Уровень	Niveau
Backpack	Рюкзак	Sac à dos
Yes	Да	Oui
No	Нет	Non
Settings	Настройки	Paramètres
Graphics	Графика	Graphismes
General	Общие	Général
Advanced	Дополнительно	Avancé
Enable	Включить	Activer
Disable	Отключить	Désactiver
Display	Отобразить	Afficher
High	Высокий	Élevé
Shadow	Тень	Ombre
Without	Без	Sans
Go	Идти	Aller
Screen	Экран	Écran
Reduces	Уменьшает	Réduit
]])

-- English core (English.lua): the most frequent words of the game's English texts, contractions
-- and phrasal verbs. Checked first for English text, because in Lexicon.lua many of these
-- words are UI labels ("More" = «Подробностей», "Your" = «Ваш питомец»).
local core=loadDict(L.englishCore or '')
L.englishCore=nil

-- Extended vocabulary (checked after Lexicon.lua, before statistical L.auto):
-- multi-word French/UI expressions, menu terms, everyday verbs, adjectives, and short function words.
local extra=loadDict([[
Health Point	Очко здоровья	Point de vie
Health Points	Очки здоровья	Points de vie
Mana Points	Очки маны	Points de mana
Cooldown	Время восстановления	Temps de recharge
Game Menu	Главное меню	Menu du jeu
Exit Game	Выйти из игры	Quitter le jeu
Return to Game	Вернуться в игру	Retour au jeu
Quest Log	Журнал заданий	Journal de quêtes
Spellbook	Книга заклинаний	Livre de sorts
Adventure Guide	Путеводитель по приключениям	Guide de l'aventurier
Action Bar	Панель команд	Barre d'action
Action Bars	Панели команд	Barres d'action
ActionBars	Панели команд	Barres d'action
Key Bindings	Назначение клавиш	Raccourcis clavier
Keybindings	Назначение клавиш	Raccourcis
Windowed	Оконный	Fenêtré
Windowed Mode	Оконный режим	Mode fenêtré
Fullscreen	Полноэкранный	Plein écran
Borderless	Без рамки	Sans bordure
Vertical Sync	Вертикальная синхронизация	Synchronisation verticale
Graphics Quality	Качество графики	Qualité graphique
View Distance	Дальность видимости	Distance d'affichage
Render Scale	Масштаб прорисовки	Échelle de rendu
Ambient Occlusion	Затенение окружения	Occlusion ambiante
Texture Resolution	Разрешение текстур	Résolution des textures
Spell Density	Плотность заклинаний	Densité des sorts
Particle Density	Плотность частиц	Densité des particules
Shadow Quality	Качество теней	Qualité des ombres
Liquid Detail	Качество воды	Détail des liquides
Environment Detail	Детализация окружения	Détail de l'environnement
Ground Clutter	Плотность травы	Densité du sol
Outline Mode	Режим контура	Mode contour
Projected Textures	Проецирование текстур	Textures projetées
By Default	По умолчанию	Par défaut
Left Click	Левый клик	Clic gauche
Right Click	Правый клик	Clic droit
Middle Click	Средний клик	Clic milieu
Drag and Drop	Перетаскивание	Glisser-déposer
UI Scale	Масштаб интерфейса	Échelle de l'interface
Scaling	Масштабирование	Mise à l'échelle
Interact Key	Клавиша взаимодействия	Touche d'interaction
Auto Loot	Автоматический сбор добычи	Fouille automatique
Click-to-Move	Перемещение по клику	Déplacement au clic
Online	В сети	En ligne
Offline	Не в сети	Hors ligne
In Combat	В бою	En combat
Out of Combat	Вне боя	Hors combat
Subtitles	Субтитры	Sous-titres
Text to Speech	Озвучивание текста	Synthèse vocale
Voice Chat	Голосовой чат	Discussion vocale
Combat Text	Текст боя	Texte de combat
Nameplates	Индикаторы здоровья	Barres de nom
Unit Names	Имена персонажей	Noms des unités
Raid Frames	Рейдовые рамки	Cadres de raid
Chat Window	Окно чата	Fenêtre de discussion
Damage Taken	Полученный урон	Dégâts subis
Damage Dealt	Нанесённый урон	Dégâts infligés
Healing Received	Полученное исцеление	Soins reçus
Movement Speed	Скорость передвижения	Vitesse de déplacement
Hit Rating	Рейтинг меткости	Score de toucher
Critical Strike	Критический удар	Coup critique
Ranged	Дальний бой	À distance
Melee	Ближний бой	Au corps à corps
Real Time	В реальном времени	En temps réel
Per Second	В секунду	Par seconde
In Progress	В процессе	En cours
About	О программе	À propos
Instead of	Вместо	Au lieu de
Thanks to	Благодаря	Grâce à
In order to	Чтобы	Afin de
Because	Потому что	Parce que
Everyone	Все	Tout le monde
Of course	Конечно	Bien sûr
Okay	Хорошо	D'accord
At the bottom	Внизу	En bas
At the top	Вверху	En haut
On the left	Слева	À gauche
On the right	Справа	À droite
In the center	По центру	Au centre
Lower down	Ниже	Plus bas
Higher up	Выше	Plus haut
Later	Позже	Plus tard
Right away	Сразу	Tout de suite
Again	Снова	À nouveau
Not at all	Совсем нет	Pas du tout
At least	По крайней мере	Au moins
At most	Максимум	Au plus
As soon as	Как только	Dès que
Even if	Даже если	Même si
The	(артикль)	Le
The (fem.)	(артикль ж. р.)	La
The (pl.)	(артикль мн. ч.)	Les
A	Один / (артикль)	Un
An	Одна / (артикль)	Une
Some	Некоторые / (артикль)	Des
Of the	Из / (предлог + артикль)	Du
To the	К / в (предлог + артикль)	Au
To the (pl.)	К / в (мн. ч.)	Aux
Of	Из / о / (род. падеж)	De
To	К / в / на	À
In	В	Dans
In / into	В / на	En
On	На	Sur
Under	Под	Sous
By	Через / от / (кем)	Par
For	Для / за	Pour
Without	Без	Sans
Toward	К / по направлению к	Vers
At	В / у / на	À
At / near	У / в	Chez
Against	Против	Contre
Before	До / перед	Avant
After	После	Après
During	Во время	Pendant
Since	С (тех пор)	Depuis
Until	До / пока не	Jusque
Into	В (внутрь)	Dedans
Onto	На (поверхность)	Dessus
Upon	На / при	Sur
Through	Через / сквозь	Travers
Across	Через / поперёк	À travers
Within	В пределах / внутри	Au sein de
Above	Выше / над	Au-dessus
Below	Ниже / под	En dessous
Over	Над / поверх	Par-dessus
Around	Вокруг / около	Autour
Along	Вдоль	Le long de
Among	Среди	Parmi
According to	Согласно / по	Selon
Despite	Несмотря на	Malgré
Except	Кроме	Sauf
Outside	Вне / снаружи	Hors
And	И	Et
Or	Или	Ou
Where	Где / куда	Où
But	Но	Mais
Therefore	Итак / следовательно	Donc
Because / for	Потому что / ибо	Car
Neither / nor	Ни	Ni
That	Что / который	Que
Who	Кто / который	Qui
What	Что	Quoi
Whose / of which	Чей / о котором	Dont
If	Если	Si
When	Когда	Quand
As / like	Как	Comme
When / while	Когда / в то время как	Lorsque
Since / as	Поскольку	Puisque
While	Пока	Tandis que
This	Этот / это	Ce
This (before vowel)	Этот	Cet
This (fem.)	Эта	Cette
These	Эти	Ces
Those	Те	Ceux
The one (m.)	Тот	Celui
The one (f.)	Та	Celle
Those (f.)	Те (ж. р.)	Celles
I	Я	Je
You (sg.)	Ты	Tu
He / it	Он	Il
She / it	Она	Elle
One / we	Мы / (безличн.)	On
We	Мы	Nous
You	Вы	Vous
They	Они	Ils
They (f.)	Они (ж. р.)	Elles
Me	Меня / мне	Me
You (obj.)	Тебя / тебе	Te
Oneself	Себя / себе	Se
Him / her (to)	Ему / ей	Lui
Them (to)	Им	Leur
Their	Их	Leurs
My	Мой	Mon
My (f.)	Моя	Ma
My (pl.)	Мои	Mes
Your (sg.)	Твой	Ton
Your (sg. f.)	Твоя	Ta
Your (sg. pl.)	Твои	Tes
His / her / its	Его / её	Son
His / her (f.)	Его / её (ж. р.)	Sa
His / her (pl.)	Его / её (мн. ч.)	Ses
Our	Наш	Notre
Our (pl.)	Наши	Nos
Your	Ваш	Votre
Your (pl.)	Ваши	Vos
Me (stressed)	Меня / я	Moi
You (stressed)	Тебя / ты	Toi
Self	Себя	Soi
Them	Их / они	Eux
It	Оно / это	Cela
Its	Его / её	Son
Not	Не	Ne
Not (neg.)	Не / шаг	Pas
More	Больше / ещё	Plus
Never	Никогда	Jamais
Nothing	Ничего	Rien
Nobody	Никто	Personne
Always	Всегда	Toujours
Still / again	Ещё / снова	Encore
Already	Уже	Déjà
Also	Также / тоже	Aussi
Too	Тоже / слишком	Trop
Very	Очень	Très
Little / few	Мало / немного	Peu
Much / many	Много	Beaucoup
Enough	Достаточно	Assez
Well	Хорошо	Bien
Badly	Плохо	Mal
Better	Лучше	Mieux
Worse	Хуже	Pire
Less	Меньше	Moins
Most	Наиболее / большинство	Plupart
Least	Наименее	Moindre
All / everything	Всё / весь	Tout
All (pl.)	Все	Tous
All (f.)	Вся	Toute
All (f. pl.)	Все (ж. р.)	Toutes
Other	Другой	Autre
Others	Другие	Autres
Same	Тот же / сам	Même
Same (pl.)	Те же	Mêmes
Each	Каждый	Chaque
Every	Каждый / всякий	Tout
Some / a few	Некоторый	Quelque
Several	Несколько	Plusieurs
None / no	Никакой	Aucun
None (f.)	Никакая	Aucune
Certain	Определённый	Certain
Here	Здесь / сюда	Ici
There	Там / туда	Là
Now	Сейчас / теперь	Maintenant
Soon	Скоро	Bientôt
Late	Поздно	Tard
Early	Рано	Tôt
Often	Часто	Souvent
Sometimes	Иногда	Parfois
Only	Только	Seulement
Exclusively	Исключительно	Uniquement
Currently	В данный момент	Actuellement
Previously	Ранее	Précédemment
Automatically	Автоматически	Automatiquement
Manually	Вручную	Manuellement
Immediately	Немедленно	Immédiatement
Instead	Вместо этого	Plutôt
Then / next	Затем / далее	Ensuite
Then / so	Тогда / значит	Alors
Thus / so	Таким образом	Ainsi
However	Однако	Cependant
Yet	Тем не менее	Pourtant
Finally	Наконец	Enfin
Almost	Почти	Presque
About / approx.	Около / примерно	Environ
How	Как	Comment
Why	Почему / зачем	Pourquoi
How much	Сколько	Combien
Which	Какой / который	Quel
Which (f.)	Какая	Quelle
Which (pl.)	Какие	Quels
Which (f. pl.)	Какие (ж. р.)	Quelles
Here is	Вот	Voici
There is	Вот (там)	Voilà
Something	Что-то	Quelque chose
Someone	Кто-то	Quelqu'un
Setting	Настройка / параметр	Paramètre
Option	Параметр / опция	Option
Window	Окно	Fenêtre
Panel	Панель	Panneau
Tab	Вкладка	Onglet
Button	Кнопка	Bouton
Checkbox	Флажок / поле	Case
Cursor	Курсор	Curseur
Bar	Панель / полоса	Barre
Row	Строка	Ligne
Column	Столбец	Colonne
List	Список	Liste
Grid	Сетка	Grille
Frame	Рамка / окно	Cadre
Border	Граница / рамка	Bordure
Background	Фон	Fond
Backdrop	Задний план	Arrière-plan
Screen	Экран	Écran
Display (n.)	Отображение	Affichage
Resolution	Разрешение	Résolution
Scale	Масштаб	Échelle
Size	Размер	Taille
Width	Ширина	Largeur
Height	Высота	Hauteur
Opacity	Непрозрачность	Opacité
Transparency	Прозрачность	Transparence
Color	Цвет	Couleur
Colour	Цвет	Couleur
Font	Шрифт	Police
Text	Текст	Texte
Title	Заголовок / название	Titre
Name	Имя / название	Nom
Description	Описание	Description
Tooltip	Подсказка	Infobulle
Tooltip (hyph.)	Подсказка	Info-bulle
Icon	Значок	Icône
Image	Изображение	Image
Graphic	Графика	Graphisme
Quality	Качество	Qualité
Detail	Детализация / деталь	Détail
Density	Плотность	Densité
Distance	Дальность / дистанция	Distance
Shadows	Тени	Ombres
Texture	Текстура	Texture
Effect	Эффект	Effet
Particle	Частица	Particule
Light	Свет	Lumière
Liquid	Жидкость	Liquide
Environment	Окружение	Environnement
Scenery	Декорации / пейзаж	Décor
Ground	Земля / поверхность	Sol
Refresh rate	Частота обновления	Rafraîchissement
Rate	Частота / скорость	Fréquence
Framerate	Частота кадров	Images par seconde
FPS	Кадры в секунду	IPS
Latency	Задержка	Latence
Memory	Память	Mémoire
Performance	Производительность	Performance
Hardware	Оборудование	Matériel
Software	Программное обеспечение	Logiciel
Server	Сервер	Serveur
Account	Учётная запись	Compte
Profile	Профиль	Profil
Target	Цель	Cible
Ally	Союзник	Allié
Enemy	Противник	Ennemi
Group	Группа	Groupe
Friend	Друг	Ami
Chat	Чат / общение	Discussion
Channel	Канал	Canal
Message	Сообщение	Message
Voice	Голос	Voix
Key	Клавиша	Touche
Shortcut	Сочетание клавиш	Raccourci
Keybind	Назначение клавиши	Raccourci clavier
Hotkey	Горячая клавиша	Touche de raccourci
Keyboard	Клавиатура	Clavier
Mouse	Мышь	Souris
Click	Клик / нажатие	Clic
Scroll wheel	Колесо прокрутки	Molette
Camera	Камера	Caméra
Angle	Угол	Angle
Zoom	Приближение / зум	Zoom
Sensitivity	Чувствительность	Sensibilité
Movement	Движение	Mouvement
Motion	Перемещение	Déplacement
Direction	Направление	Direction
Position	Положение	Position
Center	Центр	Centre
Middle	Середина	Milieu
Corner	Угол	Coin
Edge	Край	Bord
Start	Начало	Début
End	Конец	Fin
Exit	Выход	Sortie
Search (n.)	Поиск	Recherche
Filter	Фильтр	Filtre
Sort	Сортировка	Tri
Order	Порядок	Ordre
Category	Категория	Catégorie
Section	Раздел	Section
Configuration	Конфигурация	Configuration
Adjustment	Регулировка	Réglage
Save (n.)	Сохранение	Sauvegarde
Modification	Изменение	Modification
Change	Изменение	Changement
Value	Значение	Valeur
Number	Число / номер	Nombre
Percentage	Процент	Pourcentage
Time	Время	Temps
Duration	Длительность	Durée
Second	Секунда	Seconde
Minute	Минута	Minute
Hour	Час	Heure
Day	День	Jour
Rank	Ранг / звание	Rang
Point	Очко / пункт	Point
Points	Очки / пункты	Points
Energy	Энергия	Énergie
Power	Сила / мощь	Puissance
Heal	Исцеление	Soin
Spell	Заклинание	Sort
Ability	Способность	Capacité
Skill	Навык	Compétence
Quest	Задание	Quête
Item	Предмет	Objet
Equipment	Экипировка	Équipement
Weapon	Оружие	Arme
Shield	Щит	Bouclier
Bag	Сумка	Sac
Slot	Ячейка / слот	Emplacement
Bank	Банк	Banque
Zone	Зона	Zone
Region	Регион	Région
World	Мир	Monde
Dungeon	Подземелье	Donjon
Arena	Арена	Arène
Attack	Атака	Attaque
Defense	Защита	Défense
Dodge	Уклонение	Esquive
Parry	Парирование	Parade
Block	Блокирование	Blocage
Resistance	Сопротивление	Résistance
Loot	Добыча	Butin
Experience	Опыт	Expérience
Reputation	Репутация	Réputation
Currency	Валюта	Monnaie
Gold	Золото	Or
Silver	Серебро	Argent
Copper	Медь	Cuivre
Price	Цена	Prix
Cost	Стоимость	Coût
Limit	Ограничение / предел	Limite
Maximum	Максимум	Maximum
Minimum	Минимум	Minimum
Style	Стиль	Style
Type	Тип	Type
Format	Формат	Format
Version	Версия	Version
Error	Ошибка	Erreur
Warning	Предупреждение	Avertissement
Alert	Оповещение	Alerte
Confirmation	Подтверждение	Confirmation
Success	Успех	Succès
Failure	Неудача	Échec
Status	Статус	Statut
State	Состояние	État
Progress	Прогресс	Progrès
Progression	Прогресс	Progression
Result	Результат	Résultat
Action	Действие	Action
Control	Управление / контроль	Contrôle
Command	Команда	Commande
Management	Управление	Gestion
Access	Доступ	Accès
Link	Ссылка	Lien
Input	Ввод	Entrée
Preview	Предпросмотр	Aperçu
Example	Пример	Exemple
Tip	Совет	Conseil
Hint	Подсказка / совет	Astuce
Information	Информация	Information
Statistics	Статистика	Statistiques
Data	Данные	Données
History	История	Historique
Journal	Журнал / дневник	Journal
Book	Книга	Livre
Guide	Руководство	Guide
Page	Страница	Page
Addon	Модификация (аддон)	Addon
Addons	Модификации (аддоны)	Addons
Extension	Расширение / аддон	Extension
Extensions	Расширения / аддоны	Extensions
Macro	Макрос	Macro
Key (obj.)	Ключ	Clé
Be	Быть	Être
Have	Иметь	Avoir
Do / make	Делать	Faire
Go	Идти / перейти	Aller
Can	Мочь	Pouvoir
Want	Хотеть	Vouloir
Must	Долженствовать	Devoir
Know	Знать	Savoir
See	Видеть	Voir
Come	Приходить	Venir
Take	Брать	Prendre
Give	Давать	Donner
Put / set	Класть / ставить	Mettre
Hold	Удерживать	Tenir
Render / restore	Делать / возвращать	Rendre
Leave / let	Оставлять / позволять	Laisser
Pass	Проходить	Passer
Stay	Оставаться	Rester
Become	Становиться	Devenir
Follow	Следовать	Suivre
Confirm	Подтвердить	Valider
Search (v.)	Искать	Rechercher
Hide (v.)	Скрыть	Masquer
Conceal	Спрятать	Cacher
Open	Открыть	Ouvrir
Close	Закрыть	Fermer
Quit	Выйти	Quitter
Cancel	Отменить	Annuler
Apply	Применить	Appliquer
Approve	Подтвердить	Confirmer
Reset	Сбросить	Réinitialiser
Restore	Восстановить	Restaurer
Save	Сохранить	Enregistrer
Save (backup)	Сохранить	Sauvegarder
Delete	Удалить	Supprimer
Erase	Стереть	Effacer
Add	Добавить	Ajouter
Remove	Убрать / удалить	Retirer
Modify	Изменить	Modifier
Change (v.)	Сменить	Changer
Choose	Выбрать	Choisir
Select	Выбрать	Sélectionner
Set / define	Задать / определить	Définir
Adjust	Настроить / отрегулировать	Régler
Tune	Настроить	Ajuster
Control (v.)	Управлять	Contrôler
Manage	Управлять	Gérer
Use	Использовать	Utiliser
Allow	Позволять / разрешать	Permettre
Prevent	Предотвращать	Empêcher
Click	Нажать (кликнуть)	Cliquer
Hold down	Удерживать	Maintenir
Press	Нажать	Appuyer
Drag	Перетаскивать	Glisser
Move	Перемещать	Déplacer
Turn	Поворачивать	Tourner
Invert	Инвертировать	Inverser
Lock	Заблокировать	Verrouiller
Unlock	Разблокировать	Déverrouiller
Block (v.)	Блокировать	Bloquer
Unblock	Разблокировать	Débloquer
Launch / cast	Запустить / применить	Lancer
Stop	Остановить	Arrêter
Start (v.)	Начать / запустить	Démarrer
Resume	Возобновить	Reprendre
Restart	Перезапустить	Redémarrer
Reload	Перезагрузить	Recharger
Filter (v.)	Фильтровать	Filtrer
Sort (v.)	Сортировать	Trier
Copy	Копировать	Copier
Paste	Вставить	Coller
Bind / link	Привязать	Lier
Unbind	Отвязать	Détacher
Assign	Назначить	Assigner
Attribute	Присвоить	Attribuer
Replace	Заменить	Remplacer
Reduce	Уменьшить / снизить	Réduire
Increase	Увеличить	Augmenter
Decrease	Уменьшить	Diminuer
Improve	Улучшить	Améliorer
Inflict / deal	Наносить	Infliger
Suffer / take	Получать (урон)	Subir
Heal (v.)	Исцелять	Soigner
Cure	Лечить	Guérir
Consume	Расходовать	Consommer
Gain / win	Получать / выигрывать	Gagner
Lose	Терять	Perdre
Obtain	Получить	Obtenir
Receive	Получать	Recevoir
Send	Отправить	Envoyer
Reply	Ответить	Répondre
Join	Присоединиться	Rejoindre
Invite	Пригласить	Inviter
Create	Создать	Créer
Build	Построить	Construire
Equip	Надеть	Équiper
Sell	Продать	Vendre
Buy	Купить	Acheter
Trade	Обменять	Échanger
Repair	Починить	Réparer
Learn	Выучить	Apprendre
Forget	Забыть	Oublier
Be familiar with	Знать	Connaître
Understand	Понимать	Comprendre
Try	Попробовать	Essayer
Continue	Продолжить	Continuer
Finish	Завершить	Terminer
End (v.)	Закончить	Finir
Begin	Начать	Commencer
Wait	Ждать	Attendre
Appear	Появляться	Apparaître
Disappear	Исчезать	Disparaître
Work / function	Работать	Fonctionner
Require	Требовать	Nécessiter
Need	Требовать	Requérir
Contain	Содержать	Contenir
Include	Включать	Inclure
Exclude	Исключать	Exclure
Match	Соответствовать	Correspondre
Depend	Зависеть	Dépendre
Indicate	Указывать	Indiquer
Show	Показывать	Montrer
Report / alert	Сообщать	Signaler
Warn	Предупреждать	Avertir
Play	Играть	Jouer
Listen	Слушать	Écouter
Read	Читать	Lire
Write	Писать	Écrire
Type (v.)	Печатать	Taper
Enter (text)	Ввести	Saisir
Check (box)	Отметить (галочкой)	Cocher
Uncheck	Снять отметку	Décocher
Toggle	Переключить	Basculer
Is	Есть / является	Est
Are	Являются / суть	Sont
Am	Являюсь	Suis
Are (we)	Являемся	Sommes
Are (you)	Являетесь	Êtes
Was	Был / была	Était
Were	Были	Étaient
Will be	Будет	Sera
Will be (pl.)	Будут	Seront
Be (subj.)	Будь / пусть будет	Soit
Been	Был	Été
Have (they)	Имеют	Ont
Have (you)	Имеете	Avez
Have (we)	Имеем	Avons
Had	Имел	Avait
Will have	Будет иметь	Aura
Had (pp.)	Имел	Eu
Does / makes	Делает	Fait
Do / make (pl.)	Делают	Font
Do (you)	Делаете	Faites
Can (sg.)	Может	Peut
Can (pl.)	Могут	Peuvent
Can (you)	Можете	Pouvez
Can (we)	Можем	Pouvons
Could	Мог	Pu
Must (sg.)	Должен	Doit
Must (pl.)	Должны	Doivent
Must (you)	Должны (вы)	Devez
Must (we)	Должны (мы)	Devons
Wants	Хочет	Veut
Want (pl.)	Хотят	Veulent
Want (you)	Хотите	Voulez
Goes	Идёт	Va
Go (pl.)	Идут	Vont
Go (you)	Идёте	Allez
Knows	Знает	Sait
Know (pl.)	Знают	Savent
Know (you)	Знаете	Savez
Sees	Видит	Voit
See (pl.)	Видят	Voient
See (you)	Видите	Voyez
Seen	Увидено	Vu
Comes	Приходит	Vient
Come (pl.)	Приходят	Viennent
Takes	Берёт	Prend
Take (pl.)	Берут	Prennent
Take (you)	Берёте	Prenez
Taken	Взято	Pris
Puts	Ставит	Met
Put (pl.)	Ставят	Mettent
Put (you)	Ставите	Mettez
Put (pp.)	Поставлено	Mis
Allows	Позволяет	Permet
Allow (pl.)	Позволяют	Permettent
Allowed	Разрешено	Permis
Holds	Держит	Tient
Hold (pl.)	Держат	Tiennent
Holds down	Удерживает	Maintient
Hold down (you)	Удерживайте	Maintenez
Hold (you)	Держите	Tenez
Come (you)	Приходите	Venez
Obtain (you)	Получаете	Obtenez
Contain (you)	Содержите	Contenez
Become (you)	Становитесь	Devenez
Contains	Содержит	Contient
Contain (pl.)	Содержат	Contiennent
Obtains	Получает	Obtient
Becomes	Становится	Devient
Follows	Следует	Suit
Follow (pl.)	Следуют	Suivent
Renders	Делает / возвращает	Rend
Render (pl.)	Делают / возвращают	Rendent
Opens	Открывает	Ouvre
Open (pl.)	Открывают	Ouvrent
Receives	Получает	Reçoit
Receive (pl.)	Получают	Reçoivent
Requires	Требует	Requiert
Reduces	Уменьшает	Réduit
Reduce (pl.)	Уменьшают	Réduisent
Appears	Появляется	Apparaît
Disappears	Исчезает	Disparaît
Reads	Читает	Lit
Read (pl.)	Читают	Lisent
Writes	Пишет	Écrit
Write (pl.)	Пишут	Écrivent
Will	Будет	Va
Would	Бы	Voudrait
Should	Следует / должен	Devrait
May	Может	Peut
Might	Мог бы	Pourrait
Chosen	Выбранный	Choisi
Shown	Показано	Affiché
Hidden	Скрыто	Masqué
Custom	Пользовательский	Personnalisé
Automatic	Автоматический	Automatique
Manual	Ручной	Manuel
Normal	Обычный	Normal
Standard	Стандартный	Standard
Low	Низкий	Faible
Medium	Средний	Moyen
Maximum (adj.)	Максимальный	Maximal
Minimum (adj.)	Минимальный	Minimal
Good	Хороший	Bon
Best	Лучший	Meilleur
New	Новый	Nouveau
New (f.)	Новая	Nouvelle
Old	Старый	Ancien
Current	Текущий	Actuel
Available	Доступный	Disponible
Unavailable	Недоступный	Indisponible
Active	Активный	Actif
Inactive	Неактивный	Inactif
Enabled	Включено	Activé
Disabled	Отключено	Désactivé
Visible	Видимый	Visible
Invisible	Невидимый	Invisible
Concealed	Спрятанный	Caché
Open (adj.)	Открытый	Ouvert
Closed	Закрытый	Fermé
Locked	Заблокированный	Verrouillé
Free	Свободный	Libre
Full	Полный	Plein
Empty	Пустой	Vide
Complete	Полный	Complet
Fast	Быстрый	Rapide
Slow	Медленный	Lent
Short	Короткий	Court
Long	Длинный	Long
Large / big	Большой	Grand
Small	Маленький	Petit
Heavy	Тяжёлый	Lourd
Light (weight)	Лёгкий	Léger
Strong	Сильный	Fort
Close / near	Близкий	Proche
Far	Далёкий	Loin
Alone / single	Один / единственный	Seul
Common	Обычный	Commun
Rare	Редкий	Rare
Epic	Эпический	Épique
Legendary	Легендарный	Légendaire
True	Истина / верно	Vrai
False	Ложь / неверно	Faux
Possible	Возможный	Possible
Impossible	Невозможный	Impossible
Necessary	Необходимый	Nécessaire
Required	Требуемый	Requis
Mandatory	Обязательный	Obligatoire
Optional	Необязательный	Facultatif
Recommended	Рекомендуемый	Recommandé
Temporary	Временный	Temporaire
Permanent	Постоянный	Permanent
Main / primary	Основной	Principal
Secondary	Второстепенный	Secondaire
Additional	Дополнительный	Supplémentaire
Total	Общий / итого	Total
Global	Глобальный	Global
Local	Локальный	Local
Personal	Личный	Personnel
Public	Публичный	Public
Private	Личный / закрытый	Privé
Secure	Безопасный	Sécurisé
Protected	Защищённый	Protégé
Forbidden	Запрещено	Interdit
Authorized	Разрешённый	Autorisé
Compatible	Совместимый	Compatible
Incompatible	Несовместимый	Incompatible
Vertical	Вертикальный	Vertical
Horizontal	Горизонтальный	Horizontal
Dynamic	Динамический	Dynamique
Static	Статический	Statique
Smooth	Плавный	Fluide
Sharp / crisp	Чёткий	Net
Blurred	Размытый	Flou
Dark	Тёмный	Sombre
Bright / clear	Светлый / ясный	Clair
Luminous	Яркий	Lumineux
Transparent	Прозрачный	Transparent
Opaque	Непрозрачный	Opaque
Silent	Тихий	Silencieux
Muted	Без звука	Muet
External	Внешний	Externe
Internal	Внутренний	Interne
Next	Следующий	Suivant
Previous	Предыдущий	Précédent
First	Первый	Premier
Last	Последний	Dernier
Unique	Уникальный	Unique
Double	Двойной	Double
Triple	Тройной	Triple
Multiple	Множественный	Multiple
Different	Разный / другой	Différent
Similar	Похожий	Similaire
Identical	Одинаковый	Identique
Exact	Точный	Exact
Direct	Прямой	Direct
Indirect	Косвенный	Indirect
Simple	Простой	Simple
Complex	Сложный	Complexe
Basic	Базовый	Basique
Partial	Частичный	Partiel
Up	Вверх	Haut
Down	Вниз	Bas
Left	Влево	Gauche
Right	Вправо	Droite
Off	Выкл.	Désactivé
]])

-- Extra meanings for frequent EN words (shown before the ones found in the data).
local extraRU={boar='вепрь',bring='доставить',collect='собирать',find='отыскать',kill='убивать',['return']='вернуть',hide='прятаться',chest='сундук',damage='повреждение',slain='убит'}

-- Exact lookup: row and its position in L.index[lang] (for neighbouring meanings).
local function indexLookup(k,lang)
 local ix=L.index[lang]
 local lo,hi=1,#ix
 while lo<=hi do
  local m=math.floor((lo+hi)/2)
  local row=L.rows[ix[m]]
  local v=fold(field(row,lang))
  if v==k then
   -- several entries with the same text: the sense the game's own texts use most
   local to=db and db.target
   local id=to and L.prefer and L.prefer[lang] and L.prefer[lang][to] and L.prefer[lang][to][k]
   if id then return L.rows[id],m end
   return row,m
  elseif v<k then lo=m+1 else hi=m-1 end
 end
end
local function lookup(s,lang)
 local k=fold(s)
 local ks=k:gsub('’',"'")
 if lang==1 and core[1][ks] then return core[1][ks] end
 if basic[lang] and basic[lang][ks] then return basic[lang][ks] end
 local row,m=indexLookup(k,lang)
 if row then return row,m end
 if k:find('’',1,true) then
  row,m=indexLookup(ks,lang)
  if row then return row,m end
 elseif k:find("'",1,true) then
  row,m=indexLookup((k:gsub("'",'’')),lang)
  if row then return row,m end
 end
 if extra[lang] and extra[lang][ks] then return extra[lang][ks] end
end
-- Dictionary forms to try for an inflected word: wolves → wolf, killed → kill,
-- волков → волк, loups → loup, affichent → afficher. Language-specific to avoid cross-language clashes.
local endings={
 [1]={
  {'ies','y'},{'ves','f'},{'ves','fe'},{'es',''},{'s',''},{"'s",''},{'ied','y'},{'ed',''},{'ed','e'},{'ing',''},{'ing','e'},{'er',''},{'er','e'},{'est',''},{'est','e'},{'ly',''},
 },
 [2]={
  {'ами',''},{'ями','ь'},{'ями','я'},{'ого',''},{'его',''},{'ому',''},{'ему',''},{'ыми',''},{'ими',''},{'ах',''},{'ях','ь'},{'ях','я'},
  {'ов',''},{'ев','ь'},{'ей','ь'},{'ей','я'},{'ой','а'},{'ою','а'},{'ом',''},{'ем','ь'},{'ам',''},{'ям','ь'},{'ую','ая'},{'ый',''},{'ий',''},{'ая',''},{'ое',''},{'ые',''},{'ие',''},
  {'ы',''},{'ы','а'},{'и','ь'},{'и','а'},{'и','я'},{'у',''},{'у','а'},{'ю','ь'},{'ю','я'},{'е','а'},{'е',''},{'а',''},{'я','ь'},
 },
 [3]={
  {'eaux','eau'},{'aux','al'},{'euses','eux'},{'euse','eux'},{'ives','if'},{'ive','if'},
  {'elles','el'},{'elle','el'},{'ennes','en'},{'enne','en'},{'ères','er'},{'ère','er'},
  {'trices','teur'},{'trice','teur'},{'ètes','et'},{'ète','et'},{'ales','al'},{'ale','al'},
  {'ées','é'},{'ée','é'},{'és','é'},{'ées','er'},{'ée','er'},{'és','er'},{'é','er'},
  {'aient','er'},{'eront','er'},{'era','er'},{'ent','er'},{'ons','er'},{'ez','er'},{'ant','er'},{'es','er'},{'e','er'},
  {'issent','ir'},{'issez','ir'},{'issons','ir'},{'issant','ir'},{'ies','i'},{'ie','i'},{'is','i'},{'ies','ir'},{'ie','ir'},{'is','ir'},{'it','ir'},{'i','ir'},{'ez','ir'},{'ons','ir'},{'ent','ir'},{'ant','ir'},
  {'ues','u'},{'ue','u'},{'us','u'},{'ent','re'},{'ez','re'},{'ons','re'},{'ant','re'},
  {'s',''},{'x',''},{'es','e'},{'e',''},
 },
}
local function stems(word,lang)
 local out,seen={},{}
 local minBase=lang==2 and 4 or 2
 local minCand=lang==2 and 4 or 3
 local function add(s) if #s>=minCand and s~=word and not seen[s] then seen[s]=true; out[#out+1]=s end end
 word=word:gsub('’',"'")
 local list=endings[lang] or endings[1]
 for _,e in ipairs(list) do
  local tail=e[1]
  if #word>#tail and word:sub(-#tail)==tail then
   local base=word:sub(1,-#tail-1)
   if #base>=minBase then
    add(base..e[2])
    if lang==1 and e[2]=='' and #base>=3 and base:sub(-1)==base:sub(-2,-2) and (tail=='ing' or tail=='ed' or tail=='er' or tail=='est') then
     add(base:sub(1,-2))
    end
   end
  end
 end
 -- Last resort for EN/FR: singular -> plural when the game lexicon stores only the plural (option -> options)
 if (lang==1 or lang==3) and #word>=4 and not word:find('[sx]$') then add(word..'s') end
 return out
end
-- "picks up", "handed in", "is turning in": the verb of a phrase in its dictionary form,
-- then the phrase is looked up again ("pick up", "hand in", "turn in").
local function englishPhrase(piece)
 local verb,rest=piece:match("^(%S+)%s+(.+)$")
 if not verb then return end
 local v=fold(verb)
 local tried={}
 local function try(base)
  if not base or tried[base] then return end
  tried[base]=true
  return lookup(base..' '..rest,1)
 end
 local f=L.forms and L.forms[1] and L.forms[1][v]
 local r=try(f and f:gsub('^!',''))
 if r then return r end
 for _,base in ipairs(stems(v,1)) do r=try(base); if r then return r end end
end
-- Ordinary words (Examples.lua, L.auto): learned from the 76k parallel rows. A row is built
-- on the fly and marked with a 4th field "~" so the card can say where it comes from.
local function autoRow(word,lang)
 local to=db and db.target
 local table_=to and L.auto and L.auto[lang] and L.auto[lang][to]
 if not table_ then return end
 local key=fold(word)
 local t=table_[key]
 if not t then
  for _,form in ipairs(stems(key,lang)) do t=table_[form]; if t then key=form break end end
 end
 if not t then return end
 local fields={'','',''}
 fields[lang]=word; fields[to]=t
 for other=1,3 do
  if other~=lang and other~=to then fields[other]=L.auto[lang][other] and L.auto[lang][other][key] or '' end
 end
 return table.concat(fields,'\t')..'\t~'
end
-- Wiktionary bilingual dictionary (Forms.lua, L.wikt, CC-BY-SA via Kaikki.org).
local function wiktRow(word,key,lang)
 local to=db and db.target
 local w=to and L.wikt and L.wikt[lang]
 local t=w and w[to] and w[to][key]
 if not t then return end
 local fields={'','',''}
 fields[lang]=word; fields[to]=t
 for other=1,3 do
  if other~=lang and other~=to then fields[other]=w[other] and w[other][key] or '' end
 end
 return table.concat(fields,'\t')
end
-- Aligned words (Forms.lua, L.align): IBM Model 1 on lemmas of the parallel rows, kept only
-- when both directions agree. key is a lemma; the row shows the hovered word itself.
local function alignRow(word,key,lang)
 local to=db and db.target
 local a=to and L.align and L.align[lang]
 local t=a and a[to] and a[to][key]
 if not t then return end
 local fields={'','',''}
 fields[lang]=word; fields[to]=t
 for other=1,3 do
  if other~=lang and other~=to then fields[other]=a[other] and a[other][key] or '' end
 end
 return table.concat(fields,'\t')..'\t~'
end
-- Dictionary form of a word from Forms.lua (spaCy / pymorphy3 at build time, no guessing):
-- lemma, and whether it should be tried before the exact entry ("est" = être, not East).
local function lemmaOf(word,lang)
 local f=L.forms and L.forms[lang] and L.forms[lang][(fold(word):gsub('’',"'"))]
 if not f then return end
 if f:sub(1,1)=='!' then return f:sub(2),true end
 return f,false
end
L.lemmaOf=lemmaOf
local function lookupWord(word,lang)
 local to=db and db.target
 local learned=to and L.auto and L.auto[lang] and L.auto[lang][to]
 local function exact(form)
  local row,pos=lookup(form,lang)
  -- a direct entry that means something else in game texts ("Seal" the animal, while
  -- spells say "Печать"): the learned sense wins, the entry stays among "also"
  if row and pos and learned and learned[fold(form)] then return alignRow(form,fold(form),lang) or autoRow(form,lang),pos end
  return row,pos
 end
 local key=fold(word):gsub('’',"'")
 local lemma,first=lemmaOf(word,lang)
 local row,pos
 if first then row,pos=exact(lemma); if row then return row,pos end end
 row,pos=exact(word)
 if row then return row,pos end
 if lemma and not first then row,pos=exact(lemma); if row then return row,pos end end
 -- Wiktionary bilingual dictionary on the form or its lemma (clean human definitions)
 row=(first and lemma and wiktRow(word,lemma,lang)) or wiktRow(word,key,lang) or (lemma and wiktRow(word,lemma,lang))
 if row then return row end
 -- learned translations of the form or its lemma: aligned first, then L.auto
 row=alignRow(word,key,lang) or (lemma and alignRow(word,lemma,lang))
 if row then return row end
 if learned and lemma and learned[lemma] then return autoRow(lemma,lang) end
 if learned and learned[key] then return autoRow(word,lang) end
 -- suffix rules: last resort for words the game texts never use (other addons' text)
 if not lemma then
  for _,form in ipairs(stems(key,lang)) do
   row,pos=exact(form)
   if row then return row,pos end
   row=wiktRow(word,form,lang) or alignRow(word,form,lang)
   if row then return row end
  end
 end
 return autoRow(word,lang)
end

local function sourceLang() return db.source==0 and locale or db.source end
local function stripPunct(s)
 s=s:gsub('^["%(«“]+',''):gsub('["%)»”]+$','')
 s=s:gsub('[%.!?,;:]+$',''):gsub('…+$','')
 return s:match('^ *(.-) *$')
end
local function stripFrenchElision(s)
 local sf=s:gsub('’',"'")
 return sf:match("^[%a][%a]?'(.+)$") or sf:match("^[Jj]usqu'(.+)$") or sf:match("^[Ll]orsqu'(.+)$") or sf:match("^[Pp]uisqu'(.+)$") or sf:match("^[Qq]uelqu'(.+)$")
end
-- Whole text (an item, a mob, a button) or its label before ":" / around a number.
local function translate(s,forceLang)
 if type(s)~='string' or issecretvalue and issecretvalue(s) then return end
 -- the chosen language first, then the game's own: someone learning French on an English
 -- client still gets English text translated (and practises it in French, see L.view)
 if not forceLang and locale~=sourceLang() then
  local r,l=translate(s,sourceLang())
  if r then return r,l end
  return translate(s,locale)
 end
 s=plain(s):gsub('[ \t\r\n]+',' '):match('^ *(.-) *$')
 if s=='' or #s>500 then return end
 local lang=forceLang or sourceLang()
 s=s:gsub('^%[%d+%+?%] *',''):gsub('^%d+/%d+ *',''):gsub(' *[:%-]? *%d+/%d+$','')
 s=s:gsub('^%[(.+)%]$','%1') -- [Item Link]
 L.lastWord=(not s:find(' ',1,true)) and stripPunct(s) or nil
 local function tryStr(t)
  if not t or t=='' then return end
  if t:find(' ') then return lookup(t,lang) or (lang==1 and englishPhrase(t)) or nil else return lookupWord(t,lang) end
 end
 local row=tryStr(s)
 if row then return row,lang end
 local clean=stripPunct(s)
 if clean~=s and clean~='' then
  row=tryStr(clean)
  if row then return row,lang end
  s=clean
 end
 local label=s:match('^([^:]+):') or s:match('^%+?[%d.,]+ +(.+)$') or s:match('^(.+) +%d+$')
 if label then
  label=label:match('^ *(.-) *$')
  row=tryStr(label)
  if row then return row,lang end
 end
 if lang==3 then
  -- l'épée, d'or, qu'un, jusqu'à: drop the elided prefix; le/la/les/un/une/des/du/au/aux before a noun
  local rest=stripFrenchElision(s)
  if rest then row=tryStr(rest); if row then return row,lang end end
  local art,noun=s:match('^(%S+) +(.+)$')
  if noun then
   local ARTICLES={le=1,la=1,les=1,un=1,une=1,des=1,du=1,au=1,aux=1}
   if ARTICLES[fold(art)] then row=tryStr(noun); if row then return row,lang end end
  end
 end
end
L.translate=translate

-- Other meanings: rows next to the match in the sorted index with the same source text.
local function variants(pair)
 local w=split(pair.row)
 local key=fold(w[pair.from])
 local _,m=lookup(w[pair.from],pair.from)
 local seen={[fold(w[pair.to])]=true}
 local out={}
 local function add(v)
  if v and v~='' and not seen[fold(v)] and #out<3 and #v<62 then out[#out+1]=v; seen[fold(v)]=true end
 end
 if pair.from==1 and pair.to==2 then add(extraRU[key]) end
 if m then
  local ix=L.index[pair.from]
  add(split(L.rows[ix[m]])[pair.to])
  for _,step in ipairs({1,-1}) do
   for i=m+step,m+step*12,step do
    if not ix[i] then break end
    local v=split(L.rows[ix[i]])
    if fold(v[pair.from])~=key then break end
    add(v[pair.to])
   end
  end
 end
 return out
end
-- Usage examples from the game (Examples.lua, built by tools/build_examples.py).
local function examples(pair)
 local list=L.examples and L.examples[pair.from]
 local ids=list and list[fold(field(pair.row,pair.from))]
 local out={}
 if not ids then return out end
 for id in ids:gmatch('%d+') do
  local v=split(L.rows[tonumber(id)])
  if v[pair.from]~='' and v[pair.to]~='' then out[#out+1]={v[pair.from],v[pair.to]} end
 end
 return out
end
-- French nouns: article, gender and plural ------------------------------------------
-- Gender comes from Examples.lua (L.gender) plus curated genders for added UI/common nouns.
local extraGender={
 ['écran']='m',['échelle']='f',['détail']='m',['densité']='f',['texture']='f',['fenêtre']='f',
 panneau='m',onglet='m',case='f',curseur='m',ligne='f',colonne='f',grille='f',cadre='m',
 bordure='f',fond='m',['arrière-plan']='m',affichage='m',largeur='f',hauteur='f',['opacité']='f',
 transparence='f',infobulle='f',['info-bulle']='f',['icône']='f',graphisme='m',particule='f',
 liquide='m',['décor']='m',['rafraîchissement']='m',['fréquence']='f',latence='f',performance='f',
 ['matériel']='m',logiciel='m',profil='m',molette='f',clic='m',['sensibilité']='f',['déplacement']='m',
 milieu='m',coin='m',bord='m',tri='m',['catégorie']='f',section='f',configuration='f',['réglage']='m',
 sauvegarde='f',modification='f',changement='m',pourcentage='m',['durée']='f',seconde='f',minute='f',
 heure='f',jour='m',point='m',['santé']='f',soin='m',emplacement='m',esquive='f',parade='f',
 blocage='m',monnaie='f',maximum='m',minimum='m',style='m',type='m',format='m',version='f',
 ['clé']='f',avertissement='m',confirmation='f',statut='m',['état']='m',['progrès']='m',
 progression='f',['contrôle']='m',gestion='f',['accès']='m',['aperçu']='m',exemple='m',astuce='f',
 ['donnée']='f',historique='m',extension='f',addon='m',raccourci='m',clavier='m',
 haut='M',hache='F',['héros']='M',['hâte']='F',
 -- Non-nouns that L.gender accidentally tagged from game sentences
 des=false,dans=false,sur=false,pour=false,que=false,qui=false,cette=false,leur=false,
 trop=false,peu=false,mieux=false,moins=false,tout=false,toute=false,certain=false,
 aller=false,sont=false,sera=false,soit=false,peuvent=false,veut=false,sait=false,
 mettez=false,permet=false,
}
local GENDER_COLOR={m='|cff73b3ff',f='|cffff85b3'} -- masculine blue, feminine rose (soft, not neon)
local GENDER_NAME={m='м. р.',f='ж. р.'}
local GENDER_RULES={
 {'tion','f'},{'sion','f'},{'té','f'},{'tée','f'},{'ure','f'},{'ance','f'},{'ence','f'},
 {'ette','f'},{'elle','f'},{'esse','f'},{'euse','f'},{'trice','f'},{'ie','f'},
 {'ment','m'},{'age','m'},{'eau','m'},{'isme','m'},{'oir','m'},{'eur','m'},{'ier','m'},{'et','m'},{'in','m'},{'on','m'},
}
local function genderRule(word,g)
 local k=fold(word)
 for _,r in ipairs(GENDER_RULES) do
  local tail,rg=r[1],r[2]
  local minLen=#tail<=2 and (#tail+2) or (#tail+1)
  if #k>=minLen and k:sub(-#tail)==tail then
   if rg==g then return 'на -'..tail..' → обычно '..GENDER_NAME[rg]
   else return 'исключение (на -'..tail..' обычно '..GENDER_NAME[rg]..')' end
  end
 end
end
local function french(word)
 if not word or word=='' or word:find(' ') then return end
 local key=fold(word)
 word=key -- with an article a noun is written in lower case: le loup, l'épée
 if extraGender[key]==false then return end
 local raw=(L.gender and L.gender[key]) or extraGender[key] or (L.wiktGender and L.wiktGender[key])
 if not raw then return end
 local vowel=key:find('^[aeiouy\195\197]')~=nil and key:sub(1,2)~='ç'
 local g=raw:lower()
 local elide=vowel or (key:sub(1,1)=='h' and raw==g) -- aspirated h (M/F) keeps le/la
 local plural
 if key:find('[sxz]$') then plural=word
 elseif key:find('al$') then plural=word:sub(1,-3)..'aux'
 elseif key:find('eau$') or key:find('au$') or key:find('eu$') then plural=word..'x'
 else plural=word..'s' end
 return {article=elide and "l'" or (g=='m' and 'le' or 'la'),gender=g,indefinite=g=='m' and 'un' or 'une',plural=plural}
end
-- "loup" -> "le loup", "épée" -> "l'épée (une)"; color=true paints the article by gender.
local function withArticle(word,lang,color)
 if lang~=3 then return word end
 local f=french(word)
 if not f then return word end
 word=fold(word)
 local art=f.article
 if color and f.gender then art=GENDER_COLOR[f.gender]..art..'|r' end
 if f.article=="l'" then
  if color and f.gender then return art..word..' |cff98a2b8('..f.indefinite..')|r' end
  return art..word
 end
 return art..' '..word
end
local function grammar(word,lang)
 if lang==3 then
  local f=french(word)
  if f and f.gender then
   word=fold(word)
   local out=GENDER_COLOR[f.gender]..GENDER_NAME[f.gender]..'|r · '..f.indefinite..' '..word..' · мн.: les '..f.plural
   if db and db.genderHint then
    local rule=genderRule(word,f.gender)
    if rule then out=out..'\n|cff98a2b8'..rule..'|r' end
   end
   return out
  end
 end
 if db and db.verbInfo and L.verbGrammar then return L.verbGrammar(word,lang) end
end
L.genderRule=genderRule
L.grammar=grammar

-- Verb conjugation hints (French 1st/2nd/3rd group + English irregular verbs) --------
do
 local FR_V={
  ['être']={'неправ.','suis','êtes','sont','est'},
  avoir={'неправ.','ai','avez','ont','a'},
  faire={'неправ.','fais','faites','font','fait'},
  aller={'неправ.','vais','allez','vont','va'},
  pouvoir={'неправ.','peux','pouvez','peuvent','peut'},
  vouloir={'неправ.','veux','voulez','veulent','veut'},
  devoir={'неправ.','dois','devez','doivent','doit'},
  savoir={'неправ.','sais','savez','savent','sait'},
  voir={'неправ.','vois','voyez','voient','voit'},
  venir={'неправ.','viens','venez','viennent','vient'},
  devenir={'неправ.','deviens','devenez','deviennent','devient'},
  tenir={'неправ.','tiens','tenez','tiennent','tient'},
  maintenir={'неправ.','maintiens','maintenez','maintiennent','maintient'},
  contenir={'неправ.','contiens','contenez','contiennent','contient'},
  obtenir={'неправ.','obtiens','obtenez','obtiennent','obtient'},
  prendre={'неправ.','prends','prenez','prennent','prend'},
  apprendre={'неправ.','apprends','apprenez','apprennent','apprend'},
  comprendre={'неправ.','comprends','comprenez','comprennent','comprend'},
  mettre={'неправ.','mets','mettez','mettent','met'},
  permettre={'неправ.','permets','permettez','permettent','permet'},
  ouvrir={'неправ.','ouvre','ouvrez','ouvrent','ouvre'},
  recevoir={'неправ.','reçois','recevez','reçoivent','reçoit'},
  ['réduire']={'неправ.','réduis','réduisez','réduisent','réduit'},
  construire={'неправ.','construis','construisez','construisent','construit'},
  ['détruire']={'неправ.','détruis','détruisez','détruisent','détruit'},
  suivre={'неправ.','suis','suivez','suivent','suit'},
  lire={'неправ.','lis','lisez','lisent','lit'},
  ['écrire']={'неправ.','écris','écrivez','écrivent','écrit'},
  dire={'неправ.','dis','dites','disent','dit'},
  ['connaître']={'неправ.','connais','connaissez','connaissent','connaît'},
  ['apparaître']={'неправ.','apparais','apparaissez','apparaissent','apparaît'},
  ['disparaître']={'неправ.','disparais','disparaissez','disparaissent','disparaît'},
  ['requérir']={'неправ.','requiers','requérez','requièrent','requiert'},
  vaincre={'неправ.','vaincs','vainquez','vainquent','vainc'},
  rejoindre={'неправ.','rejoins','rejoignez','rejoignent','rejoint'},
  rendre={'-re','rends','rendez','rendent','rend'},
  attendre={'-re','attends','attendez','attendent','attend'},
  perdre={'-re','perds','perdez','perdent','perd'},
  vendre={'-re','vends','vendez','vendent','vend'},
  ['répondre']={'-re','réponds','répondez','répondent','répond'},
  ['dépendre']={'-re','dépends','dépendez','dépendent','dépend'},
  correspondre={'-re','corresponds','correspondez','correspondent','correspond'},
  choisir={'-ir','choisis','choisissez','choisissent','choisit'},
  finir={'-ir','finis','finissez','finissent','finit'},
  ['définir']={'-ir','définis','définissez','définissent','définit'},
  ['guérir']={'-ir','guéris','guérissez','guérissent','guérit'},
  saisir={'-ir','saisis','saisissez','saisissent','saisit'},
  avertir={'-ir','avertis','avertissez','avertissent','avertit'},
  subir={'-ir','subis','subissez','subissent','subit'},
  ['réussir']={'-ir','réussis','réussissez','réussissent','réussit'},
 }
 local EN_V={
  be={'was/were','been'},have={'had','had'},['do']={'did','done'},go={'went','gone'},
  take={'took','taken'},give={'gave','given'},make={'made','made'},find={'found','found'},
  bring={'brought','brought'},speak={'spoke','spoken'},see={'saw','seen'},know={'knew','known'},
  get={'got','gotten'},come={'came','come'},hold={'held','held'},keep={'kept','kept'},
  leave={'left','left'},put={'put','put'},set={'set','set'},show={'showed','shown'},
  hide={'hid','hidden'},choose={'chose','chosen'},bind={'bound','bound'},['break']={'broke','broken'},
  build={'built','built'},buy={'bought','bought'},cast={'cast','cast'},catch={'caught','caught'},
  deal={'dealt','dealt'},draw={'drew','drawn'},drink={'drank','drunk'},eat={'ate','eaten'},
  fall={'fell','fallen'},feel={'felt','felt'},fight={'fought','fought'},fly={'flew','flown'},
  forget={'forgot','forgotten'},freeze={'froze','frozen'},grow={'grew','grown'},hear={'heard','heard'},
  hit={'hit','hit'},hurt={'hurt','hurt'},lead={'led','led'},lose={'lost','lost'},
  meet={'met','met'},pay={'paid','paid'},read={'read','read'},run={'ran','run'},
  say={'said','said'},sell={'sold','sold'},send={'sent','sent'},shoot={'shot','shot'},
  sit={'sat','sat'},sleep={'slept','slept'},stand={'stood','stood'},steal={'stole','stolen'},
  strike={'struck','struck'},swim={'swam','swum'},teach={'taught','taught'},tell={'told','told'},
  think={'thought','thought'},throw={'threw','thrown'},understand={'understood','understood'},
  wear={'wore','worn'},win={'won','won'},write={'wrote','written'},
 }
 local function frVerb(word)
  if not word or word=='' or word:find(' ',1,true) then return end
  local k=fold(word):gsub('’',"'")
  local inf=k
  if not FR_V[inf] then
   local lem=lemmaOf(k,3)
   if lem and (FR_V[lem] or (lem:sub(-2)=='er' and #lem>=4 and not french(lem))) then inf=lem
   else
    for _,st in ipairs(stems(k,3)) do
     if FR_V[st] or (st:sub(-2)=='er' and #st>=4 and not french(st) and lookup(st,3)) then inf=st break end
    end
   end
  end
  if FR_V[inf] then return inf,FR_V[inf] end
  if inf:sub(-2)=='er' and #inf>=4 and not french(inf) then
   local st=inf:sub(1,-3)
   return inf,{'-er',st..'e',st..'ez',st..'ent',st..'e'}
  end
 end
 local function enVerb(word)
  if not word or word=='' or word:find(' ',1,true) then return end
  local k=fold(word)
  local inf=EN_V[k] and k or lemmaOf(k,1)
  if inf and EN_V[inf] then return inf,EN_V[inf] end
 end
 L.frVerb=frVerb
 L.FR_VERBS=FR_V
 L.isVerb=function(word,lang)
  if lang==3 then return frVerb(word)~=nil end
  if lang==1 then return enVerb(word)~=nil end
 end
 L.verbGrammar=function(word,lang)
  if lang==3 then
   local inf,v=frVerb(word)
   if not v then return end
   local j=v[2]:find('^[aeiouyh\195\197]') and ("j'"..v[2]) or ('je '..v[2])
   return '|cffffbd40глагол ('..v[1]..')|r · '..j..' · vous '..v[3]..' · ils '..v[4]
  elseif lang==1 then
   local inf,v=enVerb(word)
   if not v then return end
   return '|cffffbd40глагол (неправ.)|r · '..inf..' · '..v[1]..' · '..v[2]
  end
 end
end
L.french,L.withArticle=french,withArticle
-- IPA pronunciation from Forms.lua (L.ipa, Wiktionary via Kaikki.org, rendered in NotoSans).
-- Supports 3 readable formats in Settings: 'ru' (Cyrillic, default), 'en' (English-style), 'ipa', or 'off'.
local FR_ELIDE_IPA={l='l',d='d',s='s',n='n',c='s',j='ʒ',m='m',t='t',qu='k'}
local function mapIpa(s,rules)
 local out,i,n={},1,#s
 while i<=n do
  local matched
  for _,r in ipairs(rules) do
   local pat=r[1]
   if s:sub(i,i+#pat-1)==pat then out[#out+1]=r[2]; i=i+#pat; matched=true break end
  end
  if not matched then
   local c=s:sub(i,i)
   if c==' ' or c=="'" or c=='-' then out[#out+1]=c end
   i=i+1
  end
 end
 return (table.concat(out):gsub('%-%-+','-'):gsub('^%-',''):gsub('%-$',''):gsub(' +',' '))
end
local IPA_RU={
 [1]={ -- English IPA -> readable Russian
  {'t͡ʃ','ч'},{'tʃ','ч'},{'ʧ','ч'},{'d͡ʒ','дж'},{'dʒ','дж'},{'ʤ','дж'},
  {'ɜːɹ','ёр'},{'ɜːr','ёр'},{'ɜɹ','ёр'},{'ɝ','ёр'},{'ɜː','ё'},{'ɜ','ё'},{'əɹ','эр'},{'ɚ','эр'},
  {'aɪ','ай'},{'eɪ','эй'},{'ɔɪ','ой'},{'aʊ','ау'},{'oʊ','оу'},{'əʊ','оу'},{'ɪə','иэ'},{'eə','эа'},{'ɛə','эа'},{'ʊə','уэ'},
  {'juː','ю'},{'ju','ю'},{'jʊ','ю'},{'jə','е'},{'jɛ','е'},{'ja','я'},{'jɔ','ё'},{'jo','ё'},
  {'iː','и'},{'uː','у'},{'ʊː','у'},{'ɔː','о'},{'ɑː','а'},{'ɛː','э'},{'aː','а'},
  {'θ','с'},{'ð','з'},{'ʃ','ш'},{'ʒ','ж'},{'ŋ','нг'},{'ɹ','р'},{'r','р'},{'ɫ','л'},{'l','л'},
  {'w','в'},{'j','й'},{'h','х'},{'ɡ','г'},{'g','г'},{'p','п'},{'b','б'},{'t','т'},{'d','д'},{'k','к'},
  {'f','ф'},{'v','в'},{'s','с'},{'z','з'},{'m','м'},{'n','н'},
  {'ɪ','и'},{'i','и'},{'ɛ','э'},{'e','э'},{'æ','э'},{'ʌ','а'},{'ə','э'},{'ɒ','о'},{'ɔ','о'},{'o','о'},{'ɑ','а'},{'a','а'},{'ʊ','у'},{'u','у'},
 },
 [2]={ -- Russian IPA -> readable Russian
  {'t͡s','ц'},{'ts','ц'},{'t͡ɕ','ч'},{'tɕ','ч'},{'ɕː','щ'},{'ɕ','щ'},{'ʂ','ш'},{'ʐ','ж'},
  {'⁽ʲ⁾','ь'},{'ʲ','ь'},{'j','й'},{'ɨ','ы'},{'ɐ','а'},{'ə','а'},{'ɪ','и'},{'ʊ','у'},{'ɛ','э'},{'ɫ','л'},{'x','х'},
  {'p','п'},{'b','б'},{'t','т'},{'d','д'},{'k','к'},{'ɡ','г'},{'g','г'},{'f','ф'},{'v','в'},{'s','с'},{'z','з'},{'m','м'},{'n','н'},{'l','л'},{'r','р'},
  {'a','а'},{'o','о'},{'u','у'},{'i','и'},{'e','е'},
 },
 [3]={ -- French IPA -> readable Russian
  {'wɛ̃','уэн'},{'wɑ̃','уан'},{'wa','уа'},{'wɑ','уа'},{'ɥi','юи'},{'jɛ̃','ьен'},
  {'ɑ̃','ан'},{'ɔ̃','он'},{'ɛ̃','эн'},{'œ̃','эн'},{'ã','ан'},{'õ','он'},{'ẽ','эн'},
  {'ja','я'},{'jɑ','я'},{'je','е'},{'jɛ','е'},{'jo','ё'},{'jɔ','ё'},{'ju','ю'},{'jy','ю'},{'jø','ё'},{'jœ','ё'},
  {'tʃ','ч'},{'dʒ','дж'},{'ɲ','нь'},{'ʃ','ш'},{'ʒ','ж'},{'ʁ','р'},{'ʀ','р'},{'r','р'},
  {'ø','ё'},{'œ','ё'},{'ə','ё'},{'y','ю'},{'e','э'},{'ɛ','э'},{'a','а'},{'ɑ','а'},{'o','о'},{'ɔ','о'},{'u','у'},{'i','и'},
  {'w','у'},{'ɥ','ю'},{'j','й'},{'‿',"'"},
  {'p','п'},{'b','б'},{'t','т'},{'d','д'},{'k','к'},{'ɡ','г'},{'g','г'},{'f','ф'},{'v','в'},{'s','с'},{'z','з'},{'m','м'},{'n','н'},{'l','л'},{'ŋ','нг'},{'h','х'},
 },
}
local IPA_EN={
 [1]={ -- English IPA -> readable English-style phonetic
  {'t͡ʃ','ch'},{'tʃ','ch'},{'ʧ','ch'},{'d͡ʒ','j'},{'dʒ','j'},{'ʤ','j'},
  {'ɜːɹ','ur'},{'ɜːr','ur'},{'ɜɹ','ur'},{'ɝ','ur'},{'ɜː','ur'},{'ɜ','ur'},{'əɹ','er'},{'ɚ','er'},
  {'aɪ','eye'},{'eɪ','ay'},{'ɔɪ','oy'},{'aʊ','ow'},{'oʊ','oh'},{'əʊ','oh'},{'ɪə','eer'},{'eə','air'},{'ɛə','air'},{'ʊə','oor'},
  {'iː','ee'},{'uː','oo'},{'ʊː','oo'},{'ɔː','aw'},{'ɑː','ah'},{'ɛː','eh'},{'aː','ah'},
  {'θ','th'},{'ð','dh'},{'ʃ','sh'},{'ʒ','zh'},{'ŋ','ng'},{'ɹ','r'},{'r','r'},{'ɫ','l'},{'l','l'},{'j','y'},{'ɡ','g'},
  {'ɪ','ih'},{'i','ee'},{'ɛ','eh'},{'e','eh'},{'æ','a'},{'ʌ','uh'},{'ə','uh'},{'ɒ','aw'},{'ɔ','aw'},{'o','oh'},{'ɑ','ah'},{'a','ah'},{'ʊ','oo'},{'u','oo'},
  {'.','-'},{'p','p'},{'b','b'},{'t','t'},{'d','d'},{'k','k'},{'g','g'},{'f','f'},{'v','v'},{'s','s'},{'z','z'},{'m','m'},{'n','n'},{'w','w'},{'h','h'},
 },
 [2]={ -- Russian IPA -> readable English-style phonetic
  {'t͡s','ts'},{'ts','ts'},{'t͡ɕ','ch'},{'tɕ','ch'},{'ɕː','shch'},{'ɕ','shch'},{'ʂ','sh'},{'ʐ','zh'},
  {'⁽ʲ⁾',''},{'ʲ',''},{'j','y'},{'ɨ','y'},{'ɐ','a'},{'ə','uh'},{'ɪ','ih'},{'ʊ','oo'},{'ɛ','eh'},{'ɫ','l'},{'x','kh'},{'ɡ','g'},
  {'.','-'},{'p','p'},{'b','b'},{'t','t'},{'d','d'},{'k','k'},{'g','g'},{'f','f'},{'v','v'},{'s','s'},{'z','z'},{'m','m'},{'n','n'},{'l','l'},{'r','r'},
  {'a','a'},{'o','o'},{'u','oo'},{'i','ee'},{'e','eh'},
 },
 [3]={ -- French IPA -> readable English-style phonetic
  {'wɛ̃','wan'},{'wɑ̃','wahn'},{'wa','wah'},{'wɑ','wah'},{'ɥi','wee'},{'jɛ̃','yan'},
  {'ɑ̃','ahn'},{'ɔ̃','ohn'},{'ɛ̃','an'},{'œ̃','un'},{'ã','ahn'},{'õ','ohn'},{'ẽ','an'},
  {'tʃ','ch'},{'dʒ','j'},{'ɲ','ny'},{'ʃ','sh'},{'ʒ','zh'},{'ʁ','r'},{'ʀ','r'},{'r','r'},
  {'ø','uh'},{'œ','uh'},{'ə','uh'},{'y','oo'},{'e','ay'},{'ɛ','eh'},{'a','ah'},{'ɑ','ah'},{'o','oh'},{'ɔ','oh'},{'u','oo'},{'i','ee'},
  {'w','w'},{'ɥ','w'},{'j','y'},{'ɡ','g'},{'‿',"'"},{'.','-'},
  {'p','p'},{'b','b'},{'t','t'},{'d','d'},{'k','k'},{'g','g'},{'f','f'},{'v','v'},{'s','s'},{'z','z'},{'m','m'},{'n','n'},{'l','l'},{'ŋ','ng'},{'h','h'},
 },
}
local function formatIpa(raw,lang,mode)
 if not raw then return end
 mode=mode or (db and db.ipa) or 'ru'
 if mode=='off' then return end
 if mode=='ipa' then return '['..raw..']' end
 local rules=(mode=='en' and IPA_EN or IPA_RU)[lang]
 if not rules then return '['..raw..']' end
 local s=mapIpa(raw,rules)
 return s~='' and ('['..s..']') or ('['..raw..']')
end
local function wordIpa(word,lang)
 local tbl=L.ipa and L.ipa[lang]
 if not tbl then return end
 local key=fold(word):gsub('’',"'"):gsub('^["%(«“]+',''):gsub('["%)»”%.!?,;:]+$','')
 if key=='' then return end
 if tbl[key] then return tbl[key] end
 if lang==3 then
  local pre,rest=key:match("^(qu)'(.+)$")
  if not pre then pre,rest=key:match("^([ldsnjcmt])'(.+)$") end
  if pre and tbl[rest] then return FR_ELIDE_IPA[pre]..'‿'..tbl[rest] end
 end
 local lem=lemmaOf(key,lang)
 if lem and tbl[lem] then return tbl[lem] end
end
local function transcription(text,lang,mode)
 mode=mode or (db and db.ipa) or 'ru'
 if mode=='off' or not text or text=='' then return end
 local tbl=L.ipa and L.ipa[lang]
 if not tbl then return end
 local clean=plain(text):gsub('[ \t\r\n]+',' '):match('^ *(.-) *$')
 local key=fold(clean):gsub('’',"'")
 if tbl[key] then return formatIpa(tbl[key],lang,mode) end
 if not clean:find(' ',1,true) then
  local w=wordIpa(clean,lang)
  return formatIpa(w,lang,mode)
 end
 -- Multi-word phrase: assemble word-by-word (up to 6 words)
 local out={}
 for tok in clean:gmatch('%S+') do
  if #out>=6 then return end
  local w=wordIpa(tok,lang)
  if not w then return end
  out[#out+1]=w
 end
 if #out>0 then return formatIpa(table.concat(out,' '),lang,mode) end
end
L.ipa_for=transcription
L.lookupWord,L.variants,L.examples_for,L.fold=lookupWord,variants,examples,fold

-- Look ------------------------------------------------------------------------------
-- WordLens's own style, after the Blans app: warm neutral greys, one violet accent only
-- for what is selected or active, Geist type, thin 1 px lines, rounded corners (radius 12
-- for panels, 7 for controls), a soft shadow, generous spacing (4/8/12/16/24).
local MEDIA='Interface\\AddOns\\WordLens\\Media\\'
local C={
 panel={.072,.082,.118,.985},   -- deep night blue, like the winter banner
 raised={.118,.133,.185,1},    -- controls
 hover={.160,.180,.245,1},
 line={1,1,1,.09},
 text={.94,.95,.98},            -- primary
 sub={.66,.70,.80},             -- secondary
 faint={.45,.49,.60},
 accent={.20,.42,1},            -- vivid blue
 accentText={.58,.74,1},
 masc={.45,.70,1}, fem={1,.52,.70}, verb={1,.74,.25},
 good={.24,.86,.50}, bad={1,.36,.40},
}
L.C=C
local function fontString(f,size,color,justify,medium)
 local t=f:CreateFontString(nil,'OVERLAY')
 t:SetFont(medium and FONT_MEDIUM or FONT,size,'')
 t:SetShadowOffset(0,-1); t:SetShadowColor(0,0,0,.6)
 t:SetJustifyH(justify or 'LEFT')
 local c=color or C.text
 t:SetTextColor(c[1],c[2],c[3])
 return t
end
-- Nine-slice from one square texture: corners keep their size, edges and centre stretch.
local function nineSlice(f,file,size,corner,outset,layer,sub)
 local set={}
 local k=corner/size
 local cells={ -- point, x, y, left, right, top, bottom of the texture
  {'TOPLEFT',-1,1,0,k,0,k},{'TOPRIGHT',1,1,1-k,1,0,k},{'BOTTOMLEFT',-1,-1,0,k,1-k,1},{'BOTTOMRIGHT',1,-1,1-k,1,1-k,1},
 }
 for i,c in ipairs(cells) do
  local t=f:CreateTexture(nil,layer,nil,sub)
  t:SetTexture(MEDIA..file); t:SetTexCoord(c[4],c[5],c[6],c[7]); t:SetSize(corner,corner)
  t:SetPoint(c[1],f,c[1],c[2]*outset,c[3]*outset)
  set[i]=t
 end
 local tl,tr,bl,br=set[1],set[2],set[3],set[4]
 local function piece(l,r,t2,b2,a1,a2)
  local t=f:CreateTexture(nil,layer,nil,sub)
  t:SetTexture(MEDIA..file); t:SetTexCoord(l,r,t2,b2)
  t:SetPoint('TOPLEFT',a1[1],a1[2]); t:SetPoint('BOTTOMRIGHT',a2[1],a2[2])
  set[#set+1]=t
 end
 piece(k,1-k,0,k,{tl,'TOPRIGHT'},{tr,'BOTTOMLEFT'})         -- top
 piece(k,1-k,1-k,1,{bl,'TOPRIGHT'},{br,'BOTTOMLEFT'})       -- bottom
 piece(0,k,k,1-k,{tl,'BOTTOMLEFT'},{bl,'TOPRIGHT'})         -- left
 piece(1-k,1,k,1-k,{tr,'BOTTOMLEFT'},{br,'TOPRIGHT'})       -- right
 piece(k,1-k,k,1-k,{tl,'BOTTOMRIGHT'},{br,'TOPLEFT'})       -- centre
 function set.color(_,r,g,b,a) for _,t in ipairs(set) do t:SetVertexColor(r,g,b,a or 1) end end
 return set
end
L.nineSlice=nineSlice
local function skinPanel(f)
 f.fill:color(C.panel[1],C.panel[2],C.panel[3],C.panel[4])
 f.edge:color(C.line[1],C.line[2],C.line[3],C.line[4])
 f.shade:color(0,0,0,.55)
end
local function panel(w,h,parent)
 local f=CreateFrame('Frame',nil,parent or UIParent)
 f:SetSize(w,h); f:SetClampedToScreen(true)
 f.shade=nineSlice(f,'Shadow.tga',64,24,14,'BACKGROUND',-8)
 f.fill=nineSlice(f,'Fill.tga',64,16,0,'BACKGROUND',-7)
 f.edge=nineSlice(f,'Line.tga',64,16,0,'BORDER',-7)
 skinPanel(f); f:Hide()
 return f
end
local function control(f)
 f.fill=nineSlice(f,'FillSmall.tga',32,8,0,'BACKGROUND',-6)
 f.edge=nineSlice(f,'LineSmall.tga',32,8,0,'BORDER',-6)
end
local buttons={}
local function paintButton(b)
 -- no outlines: the fill alone shows a control; a switch segment has no fill of its own
 local fill=C.raised
 local c=b.mark or (b.on and {1,1,1}) or C.text
 if b.seg then
  fill=nil; c=b.mark or ((b.on or b.hover) and C.text) or C.sub
  if b.on then b.seg.target=b end
 elseif b.kind=='good' then
  local g=C.good; local k=b.hover and .62 or .5
  fill={g[1]*k,g[2]*k,g[3]*k,1}; c={.93,1,.95}
 elseif b.mark then fill={b.mark[1]*.28+.06,b.mark[2]*.28+.06,b.mark[3]*.28+.06,1}
 elseif b.on then fill={C.accent[1]*.62+.03,C.accent[2]*.62+.03,C.accent[3]*.62+.05,1}
 elseif b.kind=='ghost' then fill=b.hover and {1,1,1,.12} or nil
 elseif b.kind=='glass' then fill=b.hover and {1,1,1,.16} or {1,1,1,.07}
 elseif b.hover then fill=C.hover end
 if fill then b.fill:color(fill[1],fill[2],fill[3],fill[4]) else b.fill:color(0,0,0,0) end
 b.edge:color(0,0,0,0)
 b.label:SetTextColor(c[1],c[2],c[3])
 local ic=b.icon
 if ic then
  ic:SetVertexColor(c[1],c[2],c[3],(b.kind=='ghost' and not b.hover and not b.on) and .5 or (b.on and 1 or .85)); ic:ClearAllPoints()
  local text=b.label:GetText() or ''
  if b.iconOnly or text=='' then ic:SetPoint('CENTER')
  elseif b.leftAlign then
   -- menus and dropdowns: icon and label from the left edge
   ic:SetPoint('LEFT',b,'LEFT',9,0); b.label:ClearAllPoints(); b.label:SetPoint('LEFT',b,'LEFT',25,0); b.label:SetJustifyH('LEFT')
  else
   -- icon + label as one centred group
   local w=math.min(b.label:GetStringWidth(),b:GetWidth()-34)
   b.label:ClearAllPoints(); b.label:SetPoint('LEFT',b,'CENTER',-w/2+8,0); b.label:SetWidth(w+2)
   ic:SetPoint('RIGHT',b.label,'LEFT',-5,0)
  end
 end
end
local function button(f,x,y,w,h,title,fn)
 local b=CreateFrame('Button',nil,f)
 b:SetPoint('TOPLEFT',x,-y); b:SetSize(w,h)
 control(b)
 b.label=fontString(b,13,nil,'CENTER',true); b.label:SetPoint('LEFT',10,0); b.label:SetPoint('RIGHT',-10,0); b.label:SetWordWrap(false)
 b.label:SetText(title)
 b:RegisterForClicks('LeftButtonUp','RightButtonUp')
 b:SetScript('OnClick',fn)
 local g=b:CreateAnimationGroup(); local sc=g:CreateAnimation('Scale')
 if sc.SetScaleFrom then sc:SetScaleFrom(1,1); sc:SetScaleTo(1.03,1.03) else sc:SetScale(1.03,1.03) end
 sc:SetDuration(.12); sc:SetSmoothing('OUT'); sc:SetEndDelay(86400); if sc.SetOrigin then sc:SetOrigin('CENTER',0,0) end
 b.grow=g
 b:SetScript('OnEnter',function(s) s.hover=true; paintButton(s); if not s.seg and s:IsEnabled() then s.grow:Play() end; if s.tip then GameTooltip:SetOwner(s,'ANCHOR_RIGHT'); GameTooltip:SetText(s.tip,1,1,1,1,true); GameTooltip:Show() end end)
 b:SetScript('OnLeave',function(s) s.hover=false; s.grow:Stop(); paintButton(s); if s.tip then GameTooltip:Hide() end end)
 buttons[#buttons+1]=b; paintButton(b)
 return b
end
local function setOn(b,on) b.on=on and true or false; paintButton(b) end
L.paint=paintButton

-- Highlight: a rounded violet lens over exactly the text being translated, drawn above
-- the game's tooltips (their opaque background hid it before).
local mark=CreateFrame('Frame',nil,UIParent)
mark:SetFrameStrata('TOOLTIP'); mark:SetFrameLevel(5200); mark:EnableMouse(false); mark:Hide()
mark.fill=nineSlice(mark,'FillSmall.tga',32,6,0,'BACKGROUND',0)
mark.edge=nineSlice(mark,'LineSmall.tga',32,6,0,'BORDER',0)
local function paintMark(saved,gender)
 local c=saved and C.good or (gender=='m' and C.masc) or (gender=='f' and C.fem) or (gender=='v' and C.verb) or C.accent
 mark.fill:color(c[1],c[2],c[3],.24); mark.edge:color(c[1],c[2],c[3],.9)
end
paintMark(false)
-- rect: left, top, width, height in screen pixels (GetCursorPosition units).
local function showMark(rect)
 if not rect or not db.highlight then mark:Hide() return end
 local s=UIParent:GetEffectiveScale()
 mark:ClearAllPoints()
 mark:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',rect[1]/s-3,rect[2]/s+2)
 mark:SetSize(rect[3]/s+6,rect[4]/s+4)
 local top=0
 for _,name in ipairs({'GameTooltip','ItemRefTooltip','ShoppingTooltip1','ShoppingTooltip2'}) do
  local t=_G[name]; if t and t:IsShown() then top=math.max(top,t:GetFrameLevel()) end
 end
 if mark:GetFrameLevel()<=top then mark:SetFrameLevel(top+20) end
 mark:Show()
end
L.mark=mark

-- The hover card --------------------------------------------------------------------
local card=panel(300,80)
card:SetFrameStrata('TOOLTIP'); card:SetFrameLevel(5100)
local original=fontString(card,12,C.sub)
local phonetic=fontString(card,12,C.accentText); phonetic:SetFont(FONT_IPA,12,''); phonetic:SetWordWrap(true)
local result=fontString(card,19,C.text,nil,true)
local alt=fontString(card,12,C.sub)
local exTitle=fontString(card,11,C.faint,nil,true)
exTitle:SetText('В игре:')
local exLines={}
for i=1,3 do exLines[i]=fontString(card,12,C.text); exLines[i]:SetWordWrap(true) end
local gram=fontString(card,12,C.sub)
local hint=fontString(card,11,C.faint)
local star
local active

local own={} -- our frames: never scanned for text
own[card]=true; own[mark]=true

-- Learning data -------------------------------------------------------------------------
-- A word: {row, from, to, box 1-5, due (time), right, wrong, added, context}.
-- Review intervals per level (Leitner): 1 → now, 2 → 1 day, 3 → 3 days, 4 → 7, 5 → 21.
local DAY=86400
local INTERVAL={0,DAY,3*DAY,7*DAY,21*DAY}
local function today() return date('%Y-%m-%d') end
local function saved(p)
 for i,w in ipairs(db.words) do if w.row==p.row and w.from==p.from and w.to==p.to then return i end end
end
local function save(p)
 local i=saved(p)
 if i then
  if p.context and not db.words[i].context then db.words[i].context=p.context end
  return i,false
 end
 db.words[#db.words+1]={row=p.row,from=p.from,to=p.to,box=1,due=time(),right=0,wrong=0,added=time(),context=p.context}
 return #db.words,true
end
local function words(p) local v=split(p.row); return v[p.from],v[p.to] end
-- Practice in the pair you chose (settings / onboarding): a row has all three languages, so a word
-- saved as EN -> RU is asked as FR -> RU once you learn French. If the row lacks a language, the
-- word's own pair is kept.
function L.view(p)
 local v=split(p.row)
 local src,tgt=sourceLang(),db.target
 local from,to=p.from,p.to
 local function has(l) return v[l] and v[l]~='' end
 if src~=tgt and has(src) and has(tgt) then from,to=src,tgt
 elseif has(tgt) and tgt~=from then to=tgt end
 if from==p.from and to==p.to then return p end
 return setmetatable({from=from,to=to},{__index=p})
end
local function dueCount()
 local n,now=0,time()
 for _,w in ipairs(db.words) do if (w.due or 0)<=now then n=n+1 end end
 return n
end
local function remember(p)
 -- recent look-ups (newest first, 40 at most) + lookup frequency counter + optional auto-save
 local key=p.from..':'..p.to..':'..fold(split(p.row)[p.from])
 db.seen[key]=(db.seen[key] or 0)+1
 for i,r in ipairs(db.recent) do if r.row==p.row and r.from==p.from and r.to==p.to then table.remove(db.recent,i) break end end
 table.insert(db.recent,1,{row=p.row,from=p.from,to=p.to,context=p.context})
 while #db.recent>40 do table.remove(db.recent) end
 if db.autoSave=='1' or (db.autoSave=='3' and db.seen[key]>=3) then
  local _,new=save(p)
  if new then
   if star then star.label:SetText('ok') end
   hint:SetText('|cff3ddc80Автосохранено в словарь|r')
   if L.book and L.book:IsShown() and L.refresh then L.refresh() end
  end
 end
end
L.remember=remember
-- FSRS (Free Spaced Repetition Scheduler, as in Anki 23.10+), version 4.5 with its default
-- weights. Each word has a stability S (days until recall drops to 90%) and a difficulty D (1-10).
-- The next review comes when recall would fall to the retention you chose (default 90%):
-- fewer reviews than SM-2 for the same memory. Two answers here: remembered (Good) or not (Again).
do
 local FW={0.4872,1.4003,3.7145,13.8206,5.1618,1.2298,0.8975,0.031,1.6474,0.1367,1.0461,2.1072,0.0793,0.3246,1.587,0.2272,2.8755}
 local DECAY,FACTOR=-0.5,19/81
 local function clampD(d) return math.max(1,math.min(10,d)) end
 local function D0(g) return clampD(FW[5]-math.exp(FW[6]*(g-1))+1) end
 function L.recall(w,now)
  if not w.S then return nil end
  local t=math.max(0,((now or time())-(w.last or now or time()))/DAY)
  return (1+FACTOR*t/w.S)^DECAY
 end
 function L.fsrsReview(w,ok,now)
  local G=ok and 3 or 1
  if not w.S and (w.ivl or 0)>0 then
   -- a word scheduled by the old intervals: carry its interval over as stability
   w.S=w.ivl; w.D=clampD(11-((w.ease or 2.5)-1.3)*5); w.last=(w.due or now)-w.ivl*DAY
  end
  if not w.S then
   w.S=FW[G]; w.D=D0(G)
  else
   local R=L.recall(w,now)
   if ok then
    w.S=w.S*(math.exp(FW[9])*(11-w.D)*w.S^(-FW[10])*(math.exp(FW[11]*(1-R))-1)+1)
   else
    w.S=math.min(w.S,FW[12]*w.D^(-FW[13])*((w.S+1)^FW[14]-1)*math.exp(FW[15]*(1-R)))
   end
   w.D=clampD(FW[8]*D0(4)+(1-FW[8])*(w.D-FW[7]*(G-3)))
  end
  w.last=now
  local r=db.retention or .9
  return ok and math.max(1,math.floor(w.S/FACTOR*(r^(1/DECAY)-1)+.5)) or 0
 end
end
-- A new day of practice: the streak goes on from yesterday; a missed day can be covered by a
-- freeze (one is earned every 7 days of the streak, two at most), otherwise it starts again.
function L.rollDay(s)
 local d=today()
 if s.day==d then return end
 local y=date('%Y-%m-%d',time()-DAY)
 local y2=date('%Y-%m-%d',time()-2*DAY)
 if s.day==y then s.streak=(s.streak or 0)+1
 elseif s.day==y2 and (db.freezes or 0)>0 and (s.streak or 0)>0 then
  db.freezes=db.freezes-1; s.streak=(s.streak or 0)+1
  if L.toast then L.toast.show('Заморозка сохранила серию','Вчера без повторений, но серия идёт: '..s.streak..' дн. Осталось заморозок: '..db.freezes,'flame') end
 else s.streak=1 end
 if s.streak>0 and s.streak%7==0 and (db.freezes or 0)<2 then
  db.freezes=(db.freezes or 0)+1
  if L.toast then L.toast.show('Новая заморозка','7 дней подряд! Пропустишь день — серия не сгорит.','sparkles') end
 end
 s.day=d; s.today=0
end
local function grade(i,ok)
 local w=db.words[i]; if not w then return end
 -- the day's count is words, not clicks: a word answered again today does not count twice
 local firstToday=w.seen~=today()
 w.seen=today()
 L.statusVer=(L.statusVer or 0)+1
 local ivl=L.fsrsReview(w,ok,time())
 w.ivl=ivl
 -- the level (1-5) follows the interval: dots, achievements and the list use it
 w.box=(ivl<1 and 1) or (ivl<3 and 2) or (ivl<7 and 3) or (ivl<21 and 4) or 5
 -- first time at level 5: the word is learned (a bonus and a toast)
 if w.box>=5 and not w.learned then w.learned=true; if L.wordLearned then L.wordLearned(w) end end
 w.due=time()+(ivl<1 and 600 or ivl*DAY)
 if ok then w.right=(w.right or 0)+1 else w.wrong=(w.wrong or 0)+1; w.lapses=(w.lapses or 0)+1 end
 -- today's count and the streak of days in a row with practice
 local s=db.stats
 L.rollDay(s)
 if firstToday then s.today=(s.today or 0)+1 end
 if L.goalCheck then L.goalCheck() end
 if L.syncWindows then L.syncWindows(i,L.mini and L.mini.grading) end
end
-- The word's sentence with the word itself in gold.
local function contextLine(p)
 if not p.context then return '' end
 local a=words(p)
 local c=p.context
 -- saved from a tooltip title: the "sentence" is the word itself, nothing to add
 if #fold(c)<=#fold(a)+3 then return '' end
 local s,e=fold(c):find(fold(a),1,true)
 if s then c=c:sub(1,s-1)..'|cff94bcff'..c:sub(s,e)..'|r'..c:sub(e+1) end
 return c
end

-- Book: dictionary, practice, dialogues, settings ------------------------------------
local W,H=500,600
local book=panel(W,H)
book:SetPoint('CENTER'); book:SetFrameStrata('DIALOG'); book:EnableMouse(true); book:SetMovable(true)
book:RegisterForDrag('LeftButton')
book:SetScript('OnDragStart',book.StartMoving); book:SetScript('OnDragStop',book.StopMovingOrSizing)
_G.WordLensBook=book; tinsert(UISpecialFrames,'WordLensBook')
own[book]=true
-- the banner: painted art fading into the panel (tools/make_hero.py makes it, also from your own picture)
book.hero=book:CreateTexture(nil,'BACKGROUND',nil,-5)
book.hero:SetTexture(MEDIA..'Hero.tga'); book.hero:SetTexCoord(0,1,0,171/256)
book.hero:SetPoint('TOPLEFT',0,0); book.hero:SetPoint('TOPRIGHT',0,0); book.hero:SetHeight(W/3)
local heading=fontString(book,17,C.text,nil,true); heading:SetPoint('TOPLEFT',24,-21); heading:SetText('WordLens')
heading:SetShadowColor(0,0,0,.8); heading:SetShadowOffset(1,-1)
local sub=fontString(book,12,C.sub); sub:SetPoint('TOPLEFT',24,-42); sub:SetWidth(W-80); sub:Hide() -- kept for /wl status text
local closeB=button(book,W-48,16,28,28,'×',function() book:Hide() end); closeB.kind='ghost'
do -- progress in a dark pill beside the title: the banner art stays free of text
 local pill=CreateFrame('Frame',nil,book); pill:SetHeight(24); pill:SetPoint('LEFT',heading,'RIGHT',12,-1); control(pill)
 pill:EnableMouse(true); own[pill]=true
 local function txt(size,col) local f=pill:CreateFontString(nil,'OVERLAY'); f:SetFont(FONT_MEDIUM,size,''); f:SetTextColor(col[1],col[2],col[3]); return f end
 local function icon(name) local t=pill:CreateTexture(nil,'OVERLAY'); t:SetSize(12,12); t:SetTexture(MEDIA..'Icons\\'..name..'.tga'); return t end
 pill.lv=txt(11,C.text)
 pill.track=pill:CreateTexture(nil,'ARTWORK'); pill.track:SetColorTexture(1,1,1,.14); pill.track:SetSize(54,4)
 pill.fillT=pill:CreateTexture(nil,'ARTWORK',nil,1); pill.fillT:SetHeight(4); pill.fillT:SetPoint('LEFT',pill.track,'LEFT')
 pill.goalI=icon('goal'); pill.goal=txt(11,C.text)
 pill.flameI=icon('flame'); pill.flame=txt(11,C.text)
 local function w(f) local v=f:GetStringWidth(); return type(v)=='number' and v or 30 end
 function L.updateHeader()
  pill.fill:color(.02,.03,.07,.62); pill.edge:color(1,1,1,.08)
  local n,cur,need=L.level()
  local done,goal=L.goalProgress()
  local streak=db.stats.streak or 0
  pill.lv:SetText('Ур. '..n)
  pill.fillT:SetWidth(math.max(1,54*math.min(1,cur/math.max(1,need)))); pill.fillT:SetColorTexture(C.accentText[1],C.accentText[2],C.accentText[3],1)
  pill.goal:SetText(goal>0 and (done..' / '..goal) or tostring(done))
  local gc=goal>0 and done>=goal and C.good or C.accentText
  pill.goalI:SetVertexColor(gc[1],gc[2],gc[3]); pill.goal:SetTextColor(goal>0 and done>=goal and C.good[1] or C.text[1],goal>0 and done>=goal and C.good[2] or C.text[2],goal>0 and done>=goal and C.good[3] or C.text[3])
  pill.flame:SetText(tostring(streak)); pill.flameI:SetVertexColor(streak>0 and 1 or .5,streak>0 and .62 or .52,streak>0 and .25 or .6)
  local x=10
  local function put(f,gap,dy) f:ClearAllPoints(); f:SetPoint('LEFT',pill,'LEFT',x,dy or 0); x=x+(f.GetStringWidth and w(f) or f:GetWidth())+gap end
  put(pill.lv,7); put(pill.track,12); put(pill.goalI,4); put(pill.goal,12); put(pill.flameI,4); put(pill.flame,10)
  pill:SetWidth(x)
  pill.tip=string.format('Уровень %d: %d из %d XP до %d-го\nСегодня %d из %d\nДней подряд: %d%s\nВыучено %d из %d слов',
   n,cur,need,n+1,done,goal,streak,(db.freezes or 0)>0 and ('  (заморозок: '..db.freezes..')') or '',L.learnedCount(),#db.words)
 end
 pill:SetScript('OnEnter',function(f) GameTooltip:SetOwner(f,'ANCHOR_BOTTOM'); GameTooltip:SetText(f.tip or '',1,1,1,1,true); GameTooltip:Show() end)
 pill:SetScript('OnLeave',function() GameTooltip:Hide() end)
 L.updateGoalBar=function() L.updateHeader() end
end
local pages,tabs={},{}
local pageID=1
for i=1,4 do pages[i]=CreateFrame('Frame',nil,book); pages[i]:SetAllPoints(book) end
local list,practice,settings=pages[1],pages[2],pages[4]
local refresh

-- Dialogues page (pages[3]): captured NPC speech & quest text in raised cards, hoverable word-by-word
do
 local dlg=pages[3]
 dlg.page=1
 dlg.info=fontString(dlg,12,C.sub); dlg.info:SetPoint('TOPLEFT',20,-104); dlg.info:SetWidth(W-130)
 dlg.clearB=button(dlg,W-110,98,90,26,'Очистить',function() wipe(db.npcLog); dlg.page=1; dlg.starts={1}; refresh() end); dlg.clearB.kind='ghost'
 dlg.rows,dlg.cards,dlg.speakers={},{},{}
 dlg.starts={1}
 -- cards as tall as their text: the speaker as a small caption, the line itself at reading size
 for i=1,8 do
  local cf=CreateFrame('Frame',nil,dlg)
  cf:SetPoint('TOPLEFT',20,-134); cf:SetSize(W-40,60)
  control(cf); cf.fill:color(C.raised[1],C.raised[2],C.raised[3],1); cf.edge:color(C.line[1],C.line[2],C.line[3],C.line[4])
  own[cf]=true
  local sp=fontString(cf,11,C.accentText); sp:SetFont(FONT_MEDIUM,11,''); sp:SetPoint('TOPLEFT',14,-10); sp:SetWidth(W-68); sp:SetWordWrap(false)
  local fs=fontString(cf,14,C.text); fs:SetPoint('TOPLEFT',14,-27); fs:SetWidth(W-68); fs:SetWordWrap(true); fs:SetJustifyV('TOP'); fs:SetSpacing(2)
  dlg.cards[i]=cf; dlg.rows[i]=fs; dlg.speakers[i]=sp
 end
 dlg.prevB=button(dlg,20,H-48,60,28,'',function() dlg.page=dlg.page-1; refresh() end)
 L.dlg=dlg
 dlg.nextB=button(dlg,W-80,H-48,60,28,'',function() dlg.page=dlg.page+1; refresh() end)
 dlg.pageText=fontString(dlg,12,C.faint,'CENTER'); dlg.pageText:SetPoint('TOPLEFT',W/2-100,-(H-42)); dlg.pageText:SetWidth(200)
end

-- Dictionary page: my words / recent look-ups
local PER=9
local listRows,listPage,listMode={},1,'mine'
local mineB=button(list,20,100,(W-50)/2,28,'',function() listMode='mine'; listPage=1; refresh() end)
local recentB=button(list,30+(W-50)/2,100,(W-50)/2,28,'',function() listMode='recent'; listPage=1; refresh() end)
local listInfo=fontString(list,12,C.sub); listInfo:SetPoint('TOPLEFT',20,-136); listInfo:SetWidth(W-40)
for i=1,PER do
 local b=button(list,20,156+(i-1)*38,W-40,32,'',function(self,mouse)
  if not self.id then return end
  if listMode=='recent' then
   local r=db.recent[self.id]; if r then save(r) end
  elseif mouse=='RightButton' then table.remove(db.words,self.id)
  else practice.cursor=self.id; practice.mode='cards'; practice.shown=false; pageID=2 end
  refresh()
 end)
 b.label:ClearAllPoints(); b.label:SetPoint('LEFT',12,0); b.label:SetJustifyH('LEFT')
 b.right=fontString(b,12,C.sub,'RIGHT'); b.right:SetPoint('RIGHT',-12,0); b.right:SetWidth(200); b.right:SetWordWrap(false)
 b.label:SetPoint('RIGHT',b.right,'LEFT',-8,0)
 b:HookScript('OnEnter',function(self)
  local p=self.id and (listMode=='recent' and db.recent[self.id] or db.words[self.id])
  if not p then return end
  local a,t=words(p)
  GameTooltip:SetOwner(self,'ANCHOR_RIGHT'); GameTooltip:SetText(a..' — '..t,.93,.925,.918)
  if p.context then GameTooltip:AddLine(contextLine(p),.85,.85,.8,true) end
  GameTooltip:AddLine(listMode=='recent' and 'ЛКМ — добавить в словарь' or 'ЛКМ — повторить, ПКМ — удалить',.6,.7,.8)
  GameTooltip:Show()
 end)
 b:HookScript('OnLeave',function() GameTooltip:Hide() end)
 listRows[i]=b
end
local prevPage=button(list,20,H-48,60,28,'<',function() listPage=listPage-1; refresh() end)
local nextPage=button(list,W-80,H-48,60,28,'>',function() listPage=listPage+1; refresh() end)
local pageText=fontString(list,12,C.faint,'CENTER'); pageText:SetPoint('TOPLEFT',W/2-100,-(H-42)); pageText:SetWidth(200)

-- Practice page: cards, a 4-choice test and typing the answer
practice.mode='cards'; practice.cursor=1; practice.shown=false; practice.score={0,0}; practice.reverse=false
local modeW=(W-40-24)/5
local function setMode(m)
 if m=='auto' then practice.auto=true; L.autoNext() else practice.auto=false; practice.mode=m end
 practice.question=nil; refresh()
end
local modeCards=button(practice,20,100,modeW,28,'Карточки',function() setMode('cards') end)
local modeTest=button(practice,20+(modeW+6),100,modeW,28,'Выбор',function() setMode('test') end)
local modeType=button(practice,20+(modeW+6)*2,100,modeW,28,'Впиши',function() setMode('type') end)
local modeGender=button(practice,20+(modeW+6)*3,100,modeW,28,'Род (FR)',function() setMode('gender') end)
modeGender.tip='Французский: le или la, un или une'
practice.modeVerbs=button(practice,20+(modeW+6)*4,100,modeW,28,'Глаголы',function() setMode('verbs') end)
practice.modeVerbs.tip='Французские глаголы: спряжение (je, il, vous, ils)'
local dirB=button(practice,W-118,104,98,28,'',function() practice.reverse=not practice.reverse; practice.question=nil; practice.shown=false; refresh() end)
dirB.tip='Направление: с изучаемого языка или на него'
local qWord=fontString(practice,30,C.text,'CENTER',true); qWord:SetPoint('TOPLEFT',20,-176); qWord:SetWidth(W-40)
practice.ipa=fontString(practice,13,C.accentText,'CENTER'); practice.ipa:SetFont(FONT_IPA,13,''); practice.ipa:SetPoint('TOPLEFT',20,-206); practice.ipa:SetWidth(W-40)
local qInfo=fontString(practice,12,C.faint,'CENTER'); qInfo:SetPoint('TOPLEFT',20,-226); qInfo:SetWidth(W-40)
local qContext=fontString(practice,13,C.sub,'CENTER'); qContext:SetPoint('TOPLEFT',30,-246); qContext:SetWidth(W-60); qContext:SetWordWrap(true)
local qAnswer=fontString(practice,17,C.accentText,'CENTER',true); qAnswer:SetPoint('TOPLEFT',20,-284); qAnswer:SetWidth(W-40); qAnswer:SetWordWrap(true)
local qExample=fontString(practice,12,C.sub,'CENTER'); qExample:SetPoint('TOPLEFT',30,-328); qExample:SetWidth(W-60); qExample:SetWordWrap(true)
local stats=fontString(practice,12,C.faint,'CENTER'); stats:SetPoint('TOPLEFT',20,-(H-34)); stats:SetWidth(W-40)
local cardButtons,testButtons={},{}
-- Next word: due words first (oldest due), else words with a low level more often.
local function pickNext(avoid)
 local n=#db.words
 if n==0 then return end
 local now,best,bestDue=time(),nil,nil
 for i,w in ipairs(db.words) do
  if (w.due or 0)<=now and i~=avoid and (not bestDue or (w.due or 0)<bestDue) then best,bestDue=i,(w.due or 0) end
 end
 if best then return best end
 local total=0
 for i,w in ipairs(db.words) do if i~=avoid or n==1 then total=total+2^(5-math.min(5,w.box or 1)) end end
 local r=math.random()*total
 for i,w in ipairs(db.words) do
  if i~=avoid or n==1 then r=r-2^(5-math.min(5,w.box or 1)); if r<=0 then return i end end
 end
 return n
end
-- What is asked and what is answered, by direction.
-- What is asked and what is answered, by direction. French nouns come with their article.
local function sides(p)
 p=L.view(p)
 local a,t=words(p)
 local from,to=p.from,p.to
 if practice.reverse then a,t,from,to=t,a,to,from end
 return withArticle(a,from),withArticle(t,to),from,to,a,t
end
cardButtons.prev=button(practice,W/2-84,(H-80)-146,48,32,'<',function() practice.cursor=(practice.cursor-2)%#db.words+1; practice.shown=false; refresh() end)
cardButtons.flip=button(practice,W/2-36,(H-80)-146,72,32,'',function() practice.shown=not practice.shown; refresh() end)
cardButtons.next=button(practice,W/2+36,(H-80)-146,48,32,'>',function() practice.cursor=practice.cursor%#db.words+1; practice.shown=false; refresh() end)
cardButtons.no=button(practice,20,(H-80)-98,(W-50)/2,40,'Не помню',function() grade(practice.cursor,false); L.feedback(false,qWord); practice.cursor=pickNext(practice.cursor) or 1; practice.shown=false; if practice.auto then L.autoNext() end; refresh() end)
cardButtons.yes=button(practice,30+(W-50)/2,(H-80)-98,(W-50)/2,40,'Помню',function() grade(practice.cursor,true); L.feedback(true,qWord); practice.cursor=pickNext(practice.cursor) or 1; practice.shown=false; if practice.auto then L.autoNext() end; refresh() end)
local function randomWord(lang,avoid)
 for _=1,60 do
  local v=split(L.rows[math.random(#L.rows)])
  local t=v[lang]
  if t and t~='' and not t:find(' ') and #t<24 and not avoid[fold(t)] then return t end
 end
end
-- French nouns with known gender for "Род (FR)": saved, recent, and common UI/game nouns,
-- with Leitner spaced repetition (db.genderSRS) so missed nouns come back immediately.
local function frenchNoun(p)
 if p.from~=3 and p.to~=3 then return end
 local word=split(p.row)[3]
 local f=french(word)
 if f and f.gender then return word,f end
end
local function genderPool()
 local out,seen={},{}
 local function addItem(word,other,id,tier)
  local k=fold(word)
  if seen[k] then return end
  local f=french(word)
  if not f or not f.gender then return end
  seen[k]=true
  out[#out+1]={word=word,key=k,other=other,id=id,f=f,tier=tier}
 end
 for i,w in ipairs(db.words) do
  local word=frenchNoun(w)
  if word then local v=split(w.row); addItem(word,w.to==3 and v[w.from] or v[w.to],i,1) end
 end
 for _,r in ipairs(db.recent) do
  local word=frenchNoun(r)
  if word then local v=split(r.row); addItem(word,r.to==3 and v[r.from] or v[r.to],nil,2) end
 end
 for _,dict in ipairs({basic,extra}) do
  for _,row in pairs(dict[3]) do
   local v=split(row)
   if v[3] and not v[3]:find(' ') then addItem(v[3],v[2]~='' and v[2] or v[1],nil,3) end
  end
 end
 return out
end
local function newGenderQuestion()
 local pool=genderPool()
 if #pool==0 then practice.question={empty=true} return end
 local last=practice.question and practice.question.word and fold(practice.question.word)
 local srs=db.genderSRS
 local now=time()
 -- 1. Due/missed nouns first (oldest due); 2. weighted by saved/recent & low Leitner box
 local best,bestDue
 for _,item in ipairs(pool) do
  local st=srs[item.key]
  if st and (st.due or 0)<=now and item.key~=last and (not bestDue or (st.due or 0)<bestDue) then
   best,bestDue=item,(st.due or 0)
  end
 end
 if not best then
  local total=0
  for _,item in ipairs(pool) do
   if item.key~=last or #pool==1 then
    local st=srs[item.key]
    local box=st and st.box or 1
    local tierW=item.tier==1 and 4 or (item.tier==2 and 3 or 1)
    item.w=tierW*(2^(5-math.min(5,box)))
    total=total+item.w
   end
  end
  local r=math.random()*total
  for _,item in ipairs(pool) do
   if item.w then r=r-item.w; if r<=0 then best=item break end end
  end
  best=best or pool[1]
 end
 local f=best.f
 local elided=f.article=="l'"
 local opts=elided and {'un','une'} or {'le','la'}
 local right=elided and f.indefinite or f.article
 practice.question={id=best.id,options=opts,right=right,word=best.word,other=best.other,gender=f.gender}
 if best.id then practice.cursor=best.id end
end
local function newVerbQuestion()
 local pool,seen={},{}
 local function addV(inf,ru)
  if seen[inf] then return end
  local _,v=L.frVerb(inf)
  if not v then return end
  seen[inf]=true
  pool[#pool+1]={inf=inf,v=v,ru=ru or ''}
 end
 for inf in pairs(L.FR_VERBS) do
  local row=lookup(inf,3)
  local ru=row and field(row,2) or (L.wikt and L.wikt[3] and L.wikt[3][2] and L.wikt[3][2][inf]) or ''
  addV(inf,ru)
 end
 for _,inf in ipairs({'afficher','activer','désactiver','modifier','utiliser','cliquer','appuyer','chercher','trouver','parler','quitter','fermer','ajouter','supprimer','changer','lancer','augmenter','soigner','jouer','montrer','envoyer','donner','rester','passer','commencer','terminer'}) do
  local row=lookup(inf,3)
  addV(inf,row and field(row,2) or '')
 end
 if #pool==0 then practice.question={empty=true} return end
 local last=practice.question and practice.question.inf
 local srs=db.verbSRS
 local now=time()
 local best,bestDue
 for _,item in ipairs(pool) do
  local st=srs[item.inf]
  if st and (st.due or 0)<=now and item.inf~=last and (not bestDue or (st.due or 0)<bestDue) then
   best,bestDue=item,(st.due or 0)
  end
 end
 if not best then
  local total=0
  for _,item in ipairs(pool) do
   if item.inf~=last or #pool==1 then
    local st=srs[item.inf]
    item.w=2^(5-math.min(5,st and st.box or 1))
    total=total+item.w
   end
  end
  local r=math.random()*total
  for _,item in ipairs(pool) do
   if item.w then r=r-item.w; if r<=0 then best=item break end end
  end
  best=best or pool[1]
 end
 local slots={{'je',2},{'vous',3},{'ils',4},{'il / elle',5}}
 local pick=slots[math.random(#slots)]
 local right=best.v[pick[2]]
 local pron=pick[1]=='je' and (right:find('^[aeiouyh\195\197]') and "j'" or 'je ') or (pick[1]..' ')
 local opts,used={right},{[right]=true}
 for _,idx in ipairs({2,3,4,5}) do
  local f=best.v[idx]
  if not used[f] and #opts<4 then opts[#opts+1]=f; used[f]=true end
 end
 local tries=0
 while #opts<4 and tries<40 do
  tries=tries+1
  local alt=pool[math.random(#pool)].v[pick[2]]
  if alt and not used[alt] then opts[#opts+1]=alt; used[alt]=true end
 end
 for k=#opts,2,-1 do local j=math.random(k); opts[k],opts[j]=opts[j],opts[k] end
 practice.question={inf=best.inf,ru=best.ru,pron=pron,options=opts,right=right}
end
local function newQuestion()
 if practice.mode=='gender' then return newGenderQuestion() end
 if practice.mode=='verbs' then return newVerbQuestion() end
 if practice.mode=='cloze' then return L.newClozeQuestion() end
 local i=type(practice.forceId)=='number' and practice.forceId or pickNext(practice.question and practice.question.id); practice.forceId=nil
 if not i or not db.words[i] then practice.question=nil return end
 local p=db.words[i]
 local _,right,_,toLang=sides(p)
 local opts,avoid={right},{[fold(right)]=true}
 local pool={}
 for j,w in ipairs(db.words) do
  if j~=i then local _,t,_,wto=sides(w); local _,_,_,pto=sides(p); if wto==pto then pool[#pool+1]=t end end
 end
 for k=#pool,2,-1 do local j=math.random(k); pool[k],pool[j]=pool[j],pool[k] end
 for _,t in ipairs(pool) do if #opts<4 and not avoid[fold(t)] then opts[#opts+1]=t; avoid[fold(t)]=true end end
 while #opts<4 do local t=randomWord(toLang,avoid); if not t then break end; t=withArticle(t,toLang); opts[#opts+1]=t; avoid[fold(t)]=true end
 for k=#opts,2,-1 do local j=math.random(k); opts[k],opts[j]=opts[j],opts[k] end
 local _,_,_,_,_,bare=sides(p)
 practice.question={id=i,options=opts,right=right,bare=bare~=right and bare or nil}
 practice.cursor=i
end
local function answer(text)
 local q=practice.question
 if not q then return end
 -- a click on an answered choice: the next word now, no waiting
 if q.answered then
  if practice.mode~='type' then if practice.auto then L.autoNext() end; newQuestion(); refresh() end
  return
 end
 q.answered=text
 -- typing: case, ё/е, extra spaces and a final dot do not matter
 local function norm(s) return (fold(s or ''):gsub('ё','е'):gsub('’',"'"):gsub("' +","'"):gsub('%s+',' '):gsub('[%s%.!]+$',''):gsub('^%s+','')) end
 q.ok=norm(text)==norm(q.right)
 if not q.ok and practice.mode=='type' and q.id and db.words[q.id] then q.ok=L.typedMatches(text,L.meanings(db.words[q.id])) end
 -- French: the noun alone is not enough, the article is part of the answer
 q.noArticle=(not q.ok and q.bare and norm(text)==norm(q.bare)) or nil
 if practice.mode=='verbs' and q.inf then
  local st=db.verbSRS[q.inf] or {box=1,right=0,wrong=0}
  st.box=q.ok and math.min(5,(st.box or 1)+1) or 1
  st.due=time()+INTERVAL[st.box]
  if q.ok then st.right=(st.right or 0)+1 else st.wrong=(st.wrong or 0)+1 end
  db.verbSRS[q.inf]=st
  local s=db.stats
  L.rollDay(s)
  s.today=(s.today or 0)+1
  if L.goalCheck then L.goalCheck() end
 elseif practice.mode=='gender' and q.word then
  local k=fold(q.word)
  local st=db.genderSRS[k] or {box=1,right=0,wrong=0}
  st.box=q.ok and math.min(5,(st.box or 1)+1) or 1
  st.due=time()+INTERVAL[st.box]
  if q.ok then st.right=(st.right or 0)+1 else st.wrong=(st.wrong or 0)+1 end
  db.genderSRS[k]=st
  if q.id then grade(q.id,q.ok)
  else
   local s=db.stats
   L.rollDay(s)
   s.today=(s.today or 0)+1
   if L.goalCheck then L.goalCheck() end
  end
 else
  grade(q.id,q.ok)
 end
 practice.score[1]=practice.score[1]+(q.ok and 1 or 0); practice.score[2]=practice.score[2]+1
 practice.history=practice.history or {}
 table.insert(practice.history,q.ok and true or false)
 if #practice.history>20 then table.remove(practice.history,1) end
 refresh()
 if L.feedback then L.feedback(q.ok,qWord) end
 -- a choice moves on by itself (typing keeps Enter / "Дальше")
 if practice.mode~='type' then
  local mode=practice.mode
  C_Timer.After(q.ok and .7 or 1.3,function()
   if practice.question==q and practice.mode==mode then if practice.auto then L.autoNext() end; newQuestion(); refresh() end
  end)
 end
end
for k=1,4 do
 testButtons[k]=button(practice,20,250+(k-1)*38,W-40,32,'',function(self) answer(self.text) end)
end
local input=CreateFrame('EditBox',nil,practice)
input:SetPoint('TOPLEFT',60,-300); input:SetSize(W-120,32); input:SetAutoFocus(false)
input:SetFont(FONT,16,''); input:SetTextInsets(10,10,0,0); input:SetJustifyH('CENTER')
control(input)
input.fill:color(.055,.065,.10,1); input.edge:color(C.accent[1],C.accent[2],C.accent[3],.6)
input:SetTextColor(C.text[1],C.text[2],C.text[3])
input:SetScript('OnEnterPressed',function(self)
 if practice.question and practice.question.answered then if practice.auto then L.autoNext() end; newQuestion(); self:SetText(''); refresh() else answer(self:GetText()) end
end)
input:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
testButtons.input=input
own[input]=true
book:HookScript('OnHide',function() input:ClearFocus() end)
book:HookScript('OnShow',function() C_Timer.After(.05,function() if book:IsShown() then L.refresh(); L.retext() end end); C_Timer.After(.5,function() if book:IsShown() then L.refresh(); L.retext() end end) end)
do
 input:SetSize(W-80,46); input:SetFont(FONT,17,''); input:SetTextInsets(20,54,0,0)
 input.fill:color(0,0,0,0); input.edge:color(0,0,0,0)
 input.glow=nineSlice(input,'Shadow.tga',64,24,12,'BACKGROUND',-8)
 input.pill=nineSlice(input,'Fill.tga',64,16,0,'BACKGROUND',-6)
 input.ring=nineSlice(input,'Line.tga',64,16,0,'BORDER',-6)
 input.hint=fontString(input,15,C.faint,'CENTER'); input.hint:SetPoint('LEFT',20,0); input.hint:SetPoint('RIGHT',-54,0); input.hint:SetText('Впиши перевод')
 input.go=button(practice,0,0,36,36,'',function() local e=input; if practice.question and practice.question.answered then if practice.auto then L.autoNext() end; newQuestion(); e:SetText(''); refresh(); e:SetFocus() else answer(e:GetText()) end end)
 input.go:SetParent(input); input.go:ClearAllPoints(); input.go:SetPoint('RIGHT',-5,0); input.go:SetFrameLevel(input:GetFrameLevel()+2)
 input.go.tip='Проверить (Enter)'
 function L.paintInput()
  local q=practice.question
  local c,ring,glow=C.accent,.0,0
  local fill={.055,.065,.10,1}
  if q and q.answered then
   c=q.ok and C.good or (q.noArticle and {.91,.71,.35}) or C.bad
   fill={c[1]*.16+.06,c[2]*.16+.06,c[3]*.16+.06,1}; ring=.85; glow=.25
  elseif input:HasFocus() then ring=.9; glow=.32
  elseif input.hover then ring=.18; c={1,1,1} end
  input.pill:color(fill[1],fill[2],fill[3],fill[4]); input.ring:color(c[1],c[2],c[3],ring); input.glow:color(c[1],c[2],c[3],glow)
  local empty=(input:GetText() or '')==''
  input.hint:SetShown(empty and not input:HasFocus() and not (q and q.answered))
  -- the round button inside: arrow to check, or "next" once answered
  input.go.kind=((q and q.answered) or not empty) and 'good' or nil
  L.iconize(input.go,(q and q.answered) and 'next' or 'yes',true)
 end
 input:SetScript('OnEditFocusGained',function() L.paintInput() end)
 input:SetScript('OnEditFocusLost',function() L.paintInput() end)
 input:SetScript('OnTextChanged',function() L.paintInput() end)
 input:SetScript('OnEnter',function(e) e.hover=true; L.paintInput() end)
 input:SetScript('OnLeave',function(e) e.hover=false; L.paintInput() end)
end
testButtons.next=button(practice,W/2-80,(H-80)-96,160,32,'Дальше',function() newQuestion(); input:SetText(''); refresh(); if practice.mode=='type' then input:SetFocus() end end)

-- Settings page: 3x2 selector grid + grouped toggles
local function setting(x,y,w,h,fn,tip)
 local b=button(settings,x,y,w,h,'',fn); b.label:SetJustifyH('LEFT'); b.tip=tip
 return b
end
local function change()
 if sourceLang()==db.target then db.target=db.target%3+1 end
 card:Hide(); mark:Hide()
 refresh()
end
do
 local h1=fontString(settings,13,C.sub,nil,true); h1:SetPoint('TOPLEFT',22,-100); h1:SetText('Языки и клавиша')
 local h3=fontString(settings,13,C.sub,nil,true); h3:SetPoint('TOPLEFT',22,-190); h3:SetText('Учёба')
 local h2=fontString(settings,13,C.sub,nil,true); h2:SetPoint('TOPLEFT',22,-284); h2:SetText('Подсказка и окна')
end
local sourceB=setting(20,118,(W-50)/2,28,function() db.source=(db.source+1)%4; change() end,'Язык текста, который переводится. "Как в игре" берёт язык клиента.')
local targetB=setting(30+(W-50)/2,118,(W-50)/2,28,function() repeat db.target=db.target%3+1 until db.target~=sourceLang(); change() end,'Язык перевода на карточке.')
local keyB=setting(20,152,(W-50)/2,28,function() db.key=db.key%3+1; change() end,'Держи (или нажми в режиме переключателя) и наводи курсор на текст.')
local sizeB=setting(30+(W-50)/2,152,(W-50)/2,28,function() db.scale=({[85]=100,[100]=115,[115]=130,[130]=85})[db.scale] or 100; change() end,'Масштаб окна и карточки перевода.')
settings.ipaB=setting(20,208,(W-50)/2,28,function() db.ipa=({ru='en',en='ipa',ipa='off',off='ru'})[db.ipa] or 'ru'; change() end,'Как показывать произношение: русскими буквами, латиницей (EN), IPA или выключить.')
settings.autoB=setting(30+(W-50)/2,208,(W-50)/2,28,function() db.autoSave=({off='3', ['3']='1', ['1']='off'})[db.autoSave] or 'off'; change() end,'Автоматически добавлять просмотренные слова в словарь: выкл., после 3 просмотров или сразу.')
settings.setupB=button(settings,W-170,94,150,22,'Пройти настройку',function() book:Hide(); L.onboarding() end); settings.setupB.kind='ghost'
settings.setupB.label:SetFont(FONT_MEDIUM,11,''); settings.setupB.tip='Языки, клавиша, цель на день и окна — по шагам'
settings.goalB=setting(20,242,(W-50)/2,28,function() db.goal=({[5]=10,[10]=20,[20]=30,[30]=0,[0]=5})[db.goal or 10] or 10; L.updateGoalRing(); change() end,'Сколько повторений в день. Кольцо вокруг значка у миникарты заполняется до цели.')
settings.voiceB=setting(30+(W-50)/2,242,(W-50)/2,28,function() db.retention=({[.85]=.9,[.9]=.95,[.95]=.85})[db.retention or .9] or .9; change() end,'Сколько слов ты хочешь помнить. 90% — как в Anki по умолчанию; 95% — больше повторений, 85% — меньше.')
-- the voice test: a small speaker next to the group's title
settings.voiceTest=button(settings,110,186,26,22,'',function() if L.canSpeak() then local src=sourceLang(); L.speak(({'Hello, adventurer!','Привет, путник!','Bonjour, aventurier !'})[src],src) end end)
settings.voiceTest.kind='ghost'; settings.voiceTest.tip='Проверить голос (встроенная озвучка игры)'
local toggles={}
for i,opt in ipairs({{'pin','Закреплять подсказку, пока клавиша активна'},{'questWords','Предлагать слова из текста задания'},{'toggleKey','Переключатель клавиши (нажать вместо удержания)'},{'highlight','Подсвечивать переводимый текст'},{'word','Слова и фразы внутри текста'},{'everywhere','Искать текст во всех окнах (Polestar и др.)'},{'original','Показывать оригинал'},{'genderHint','Подсказка правила рода (-tion, -ment…)'},{'verbInfo','Спряжение глаголов на карточке'},{'variants','Другие значения'},{'examples','Примеры из игры'},{'save','Кнопка "+" и клавиша S на подсказке'}}) do
 local k=opt[1]
 local b=button(settings,20,302+(i-1)*23,W-40,21,'',function() db[k]=not db[k]; change() end)
 b.label:SetJustifyH('LEFT')
 b.caption=opt[2]
 b.label:SetPoint('RIGHT',-56,0)
 -- a small switch on the right: violet track when on, the knob slides across
 local sw=CreateFrame('Frame',nil,b); sw:SetSize(30,16); sw:SetPoint('RIGHT',-12,0)
 b.track=nineSlice(sw,'FillSmall.tga',32,8,0,'ARTWORK',1)
 local knob=CreateFrame('Frame',nil,sw); knob:SetSize(12,12)
 b.knob=nineSlice(knob,'FillSmall.tga',32,6,0,'OVERLAY',2)
 b.knobFrame=knob
 toggles[k]=b
 b.key=k; settings.toggleOrder=settings.toggleOrder or {}; settings.toggleOrder[#settings.toggleOrder+1]=b
end
-- French-only switches are hidden from someone who does not learn French
function L.layoutToggles()
 local y=302
 for _,b in ipairs(settings.toggleOrder) do
  local show=not ((b.key=='genderHint' or b.key=='verbInfo') and practice.frShown==false)
  b:SetShown(show)
  if show then b:ClearAllPoints(); b:SetPoint('TOPLEFT',20,-y); y=y+23 end
 end
end

local function open(i)
 pageID=i
 if i==2 and practice.mode~='cards' and not practice.question then newQuestion() end
 refresh(); book:Show()
end
for i,name in ipairs({'Словарь','Практика','Диалоги','Настройки'}) do
 local tw=(W-58)/4
 tabs[i]=button(book,20+(i-1)*(tw+6),62,tw,30,name,function() open(i) end)
end

do -- icons, celebrations, mini window, flights (kept in a block: the main chunk is near Lua's 200-locals limit)
-- Icons on buttons (Lucide, Media/Icons/*.tga) --------------------------------------
-- An icon sits left of the label and takes the label's colour; icon-only buttons centre it.
local ICONS=MEDIA..'Icons\\'
local function iconize(b,name,only)
 if not b then return end
 if not b.icon then b.icon=b:CreateTexture(nil,'OVERLAY'); b.icon:SetSize(11,11) end
 b.icon:SetTexture(ICONS..name..'.tga'); b.iconOnly=only
 if only then b.label:SetText('') end
 paintButton(b)
end
L.iconize=iconize
iconize(settings.voiceTest,'speak',true)
iconize(closeB,'close',true)
for i,name in ipairs({'book','practice','dialogs'}) do iconize(tabs[i],name) end
iconize(modeCards,'cards'); iconize(modeTest,'choice'); iconize(modeType,'type'); iconize(modeGender,'gender'); iconize(practice.modeVerbs,'lang')
iconize(dirB,'swap'); iconize(cardButtons.prev,'prev',true); iconize(cardButtons.next,'next',true)
iconize(cardButtons.flip,'show'); iconize(cardButtons.no,'no'); cardButtons.yes.kind='good'; iconize(cardButtons.yes,'yes')

-- Switches: a dark track, a thumb that slides to the chosen segment
local function segmented(parent,x,y,w,h,list)
 local t=CreateFrame('Frame',nil,parent); t:SetPoint('TOPLEFT',x,-y); t:SetSize(w,h); control(t)
 t.fill:color(.045,.055,.09,.88); t.edge:color(0,0,0,0)
 local th=CreateFrame('Frame',nil,t); control(th); th:SetFrameLevel(t:GetFrameLevel()+1)
 th.fill:color(C.accent[1]*.66+.03,C.accent[2]*.66+.03,C.accent[3]*.66+.05,1); th.edge:color(0,0,0,0)
 th:Hide()
 for _,b in ipairs(list) do b:SetParent(t); b:SetFrameLevel(t:GetFrameLevel()+2); b.seg=t end
 function t.layout(vis)
  local sw=(w-6)/#vis; t.sw=sw; t.x=nil
  th:SetSize(sw,h-6)
  for _,b in ipairs(list) do b:Hide() end
  for i,b in ipairs(vis) do b:Show(); b:ClearAllPoints(); b:SetPoint('TOPLEFT',t,'TOPLEFT',3+(i-1)*sw,-3); b:SetSize(sw,h-6); b.segIndex=i end
 end
 t.layout(list)
 t:SetScript('OnUpdate',function(s,el)
  local b=s.target; if not b or not b:IsShown() or not b.on then th:Hide(); s.x=nil; return end
  local tx=3+(b.segIndex-1)*s.sw
  if not s.x or not th:IsShown() then s.x=tx else s.x=s.x+(tx-s.x)*math.min(1,el*16) end
  if math.abs(s.x-tx)<.4 then s.x=tx end
  th:ClearAllPoints(); th:SetPoint('TOPLEFT',s,'TOPLEFT',s.x,-3); th:Show()
 end)
 return t
end
L.segmented=segmented
segmented(book,20,62,W-40,34,{tabs[1],tabs[2],tabs[3]})
-- settings: a gear in the header instead of a fourth tab
tabs[4]:ClearAllPoints(); tabs[4]:SetPoint('TOPLEFT',W-116,-16); tabs[4]:SetSize(28,28); tabs[4].tip='Настройки'; tabs[4].kind='ghost'; iconize(tabs[4],'settings',true)
local modeCloze=button(practice,0,0,10,10,'Пропуск',function() setMode('cloze') end); iconize(modeCloze,'cloze')
local modeAuto=button(practice,0,0,10,10,'Авто',function() setMode('auto') end); iconize(modeAuto,'auto')
modeAuto.tip='Авто: упражнение по уровню слова — новое узнаёшь, знакомое вспоминаешь, почти выученное пишешь сам'; practice.modeAuto=modeAuto
modeCloze.tip='Пропуск: вставь слово в предложение из игры'; practice.modeCloze=modeCloze
modeCards.label:SetText('Карты'); modeGender.label:SetText('Род'); practice.modeVerbs.label:SetText('Глаголы')
modeCards.tip='Карточки: вспомни перевод'; modeTest.tip='Выбор из 4 вариантов'; modeType.tip='Впиши перевод'
for _,b in ipairs({modeAuto,modeCards,modeTest,modeType,modeCloze,modeGender,practice.modeVerbs}) do b.label:SetFont(FONT_MEDIUM,12,'') end
-- Dictionary page: switch (my words / recent), search, filter, rows with level dots
do
 list.kindSeg=segmented(list,20,104,W-40,32,{mineB,recentB})
 L.iconize(mineB,'book'); L.iconize(recentB,'repeat')
 local sb=CreateFrame('EditBox',nil,list); sb:SetAutoFocus(false); sb:SetPoint('TOPLEFT',20,-144); sb:SetSize(W-40-258,34)
 sb:SetFont(FONT,14,''); sb:SetTextInsets(34,12,0,0); sb:SetTextColor(C.text[1],C.text[2],C.text[3])
 sb.pill=nineSlice(sb,'FillSmall.tga',32,8,0,'BACKGROUND',-6); sb.ring=nineSlice(sb,'LineSmall.tga',32,8,0,'BORDER',-6)
 sb.icon=sb:CreateTexture(nil,'OVERLAY'); sb.icon:SetSize(15,15); sb.icon:SetPoint('LEFT',12,0); sb.icon:SetTexture(MEDIA..'Icons\\search.tga')
 sb.hint=fontString(sb,13,C.faint); sb.hint:SetPoint('LEFT',34,0); sb.hint:SetText('Найти слово')
 local function paintSearch()
  local focus=sb:HasFocus()
  sb.pill:color(.05,.06,.095,1); sb.ring:color(C.accent[1],C.accent[2],C.accent[3],focus and .8 or 0)
  local c=focus and C.accentText or C.faint; sb.icon:SetVertexColor(c[1],c[2],c[3])
  sb.hint:SetShown((sb:GetText() or '')=='' and not focus)
 end
 sb:SetScript('OnEditFocusGained',paintSearch); sb:SetScript('OnEditFocusLost',paintSearch)
 sb:SetScript('OnTextChanged',function(_,user) paintSearch(); if user then listPage=1; refresh() end end)
 sb:SetScript('OnEscapePressed',function(e) e:SetText(''); e:ClearFocus(); refresh() end)
 sb:SetScript('OnEnterPressed',function(e) e:ClearFocus() end)
 book:HookScript('OnHide',function() sb:ClearFocus() end)
 own[sb]=true; list.search=sb; paintSearch()
 list.filter='all'
 local function setFilter(f) list.filter=f; listPage=1; refresh() end
 local fAll=button(list,0,0,10,10,'Все',function() setFilter('all') end)
 local fDue=button(list,0,0,10,10,'Учить',function() setFilter('due') end); fDue.tip='Ждут повторения'
 local fDone=button(list,0,0,10,10,'Выучено',function() setFilter('done') end); fDone.tip='Слова на 5-м уровне'
 for _,b in ipairs({fAll,fDue,fDone}) do b.label:SetFont(FONT_MEDIUM,12,'') end
 list.filterSeg=segmented(list,W-20-250,144,250,34,{fAll,fDue,fDone})
 list.fButtons={all=fAll,due=fDue,done=fDone}
 listInfo:ClearAllPoints(); listInfo:SetPoint('TOPLEFT',20,-260); listInfo:SetJustifyH('CENTER')
 for i,b in ipairs(listRows) do
  b:ClearAllPoints(); b:SetPoint('TOPLEFT',20,-(188+(i-1)*38))
  b.right:ClearAllPoints(); b.right:SetPoint('RIGHT',-64,0)
  b.dots={}
  for k=1,5 do
   local t=b:CreateTexture(nil,'ARTWORK'); t:SetTexture(MEDIA..'Dot.tga'); t:SetSize(6,6)
   t:SetPoint('RIGHT',b,'RIGHT',-12-(5-k)*9,0); b.dots[k]=t
  end
 end
end
function L.drawList(n)
 local mine=listMode=='mine'
 mineB.label:SetText('Мои слова ('..n..')'); recentB.label:SetText('Недавние ('..#db.recent..')')
 setOn(mineB,mine); setOn(recentB,not mine)
 for f,b in pairs(list.fButtons) do setOn(b,list.filter==f) end
 list.fButtons.done.label:SetText('Выучено '..L.learnedCount())
 list.filterSeg:SetShown(mine)
 list.search:SetWidth(mine and (W-40-258) or (W-40))
 local qt=list.search:GetText(); if type(qt)~='string' then qt='' end
 local q=fold(qt)
 local now=time()
 local items={}
 for i,p in ipairs(mine and db.words or db.recent) do
  local a,t=words(p)
  local ok=true
  if q~='' then ok=(a and fold(a):find(q,1,true)) or (t and fold(t):find(q,1,true)) end
  if ok and mine and list.filter=='due' then ok=(p.due or 0)<=now end
  if ok and mine and list.filter=='done' then ok=(p.box or 1)>=5 end
  if ok then items[#items+1]={p=p,i=i} end
 end
 local pagesN=math.max(1,math.ceil(#items/PER))
 listPage=math.max(1,math.min(listPage,pagesN))
 L.lastListItems=items
 if #items>0 then listInfo:SetText('')
 elseif q~='' then listInfo:SetText('Ничего не нашлось по «'..qt..'»')
 elseif not mine then listInfo:SetText('Здесь появятся слова, которые ты смотрел с '..keyNames[db.key]..'.')
 elseif list.filter=='due' and n>0 then listInfo:SetText('Всё повторено. Новые слова к повторению появятся позже.')
 elseif list.filter=='done' and n>0 then listInfo:SetText('Слово считается выученным на 5-м уровне. Повторяй, и они появятся здесь.')
 else listInfo:SetText('Зажми '..keyNames[db.key]..', наведи на слово и нажми S или «+».') end
 for i,b in ipairs(listRows) do
  local it=items[(listPage-1)*PER+i]
  local p=it and it.p
  b:SetShown(p~=nil); b.id=it and it.i
  if p then
   local a,t=words(p)
   b.label:SetText(a)
   if not mine then
    local sn=db.seen and db.seen[p.from..':'..p.to..':'..fold(a)] or 0
    b.right:SetText(t..(sn>=2 and ('  '..sn..'×') or ''))
    local isSaved=saved(p)~=nil
    b.label:SetTextColor((isSaved and C.good or C.text)[1],(isSaved and C.good or C.text)[2],(isSaved and C.good or C.text)[3])
    for _,d in ipairs(b.dots) do d:Hide() end
   else
    b.right:SetText(t)
    local lvl=math.min(5,p.box or 1)
    for k,d in ipairs(b.dots) do
     local c=k<=lvl and (lvl>=5 and C.good or C.accentText) or {.26,.30,.40}
     d:SetVertexColor(c[1],c[2],c[3],1); d:Show()
    end
   end
  end
 end
 pageText:SetText(pagesN>1 and (listPage..' / '..pagesN) or '')
 prevPage:SetShown(listPage>1); nextPage:SetShown(listPage<pagesN)
 L.iconize(prevPage,'prev',true); L.iconize(nextPage,'next',true)
end
-- the dot row at the bottom of the practice page
local dotRow=CreateFrame('Frame',nil,practice); dotRow:SetSize(W-40,16); dotRow:SetPoint('TOPLEFT',20,-((H-80)-38)); dotRow:EnableMouse(true)
dotRow.tex={}
dotRow.more=fontString(dotRow,11,C.faint,'LEFT')
dotRow.msg=fontString(dotRow,12,C.good,'CENTER'); dotRow.msg:SetPoint('CENTER')
function L.drawDots(list,msg,tip)
 local n=math.min(#list,24)
 for i=n+1,#dotRow.tex do dotRow.tex[i]:Hide() end
 dotRow.msg:SetText(n==0 and (msg or '') or '')
 local more=#list-n
 local step=14
 local x0=(W-40-(n*step-6)-(more>0 and 30 or 0))/2
 for i=1,n do
  local t=dotRow.tex[i]
  if not t then t=dotRow:CreateTexture(nil,'ARTWORK'); t:SetTexture(MEDIA..'Dot.tga'); dotRow.tex[i]=t end
  local d=list[i]; local sz=d.current and 11 or 8
  t:SetSize(sz,sz); t:ClearAllPoints(); t:SetPoint('CENTER',dotRow,'LEFT',x0+(i-1)*step+4,0)
  local c=(d.state=='done' and C.good) or (d.state=='bad' and C.bad) or (d.current and C.accentText) or {.32,.36,.46}
  t:SetVertexColor(c[1],c[2],c[3],1); t:Show()
 end
 dotRow.more:ClearAllPoints(); dotRow.more:SetPoint('LEFT',dotRow,'LEFT',x0+n*step,0); dotRow.more:SetText(more>0 and ('+'..more) or '')
 dotRow.tip=tip; dotRow.count=n
end
dotRow:SetScript('OnEnter',function(f) if f.tip then GameTooltip:SetOwner(f,'ANCHOR_TOP'); GameTooltip:SetText(f.tip,1,1,1,1,true); GameTooltip:Show() end end)
dotRow:SetScript('OnLeave',function() GameTooltip:Hide() end)
L.dotRow=dotRow
do -- the exercise is chosen from a menu ("Авто ▾"), so the card gets the room of a whole row
 local all={modeAuto,modeCards,modeTest,modeType,modeCloze,modeGender,practice.modeVerbs}
 local icons={[modeAuto]='auto',[modeCards]='cards',[modeTest]='choice',[modeType]='type',[modeCloze]='cloze',[modeGender]='gender',[practice.modeVerbs]='lang'}
 local subs={[modeAuto]='по уровню слова',[modeCards]='помнишь перевод?',[modeTest]='один из четырёх',[modeType]='напиши сам',[modeCloze]='слово в предложении',[modeGender]='le или la',[practice.modeVerbs]='спряжение'}
 local mb=button(practice,20,104,150,28,'Авто',function() L.bookMenu() end); mb.kind='glass'; mb.leftAlign=true
 mb.label:SetFont(FONT_MEDIUM,12,''); iconize(mb,'auto'); mb.tip='Упражнение'
 mb.chev=mb:CreateTexture(nil,'OVERLAY'); mb.chev:SetSize(10,10); mb.chev:SetPoint('RIGHT',-9,0); mb.chev:SetTexture(MEDIA..'Icons\\down.tga')
 local m=CreateFrame('Frame',nil,practice); m:SetFrameStrata('FULLSCREEN'); m:SetPoint('TOPLEFT',mb,'BOTTOMLEFT',0,-4); m:SetWidth(230)
 m.fill=nineSlice(m,'FillSmall.tga',32,8,0,'BACKGROUND',0); m.shade=nineSlice(m,'Shadow.tga',64,24,10,'BACKGROUND',-1)
 m:EnableMouse(true); m:Hide()
 for _,b in ipairs(all) do
  b:SetParent(m); b.leftAlign=true; b.kind=nil; b.label:SetWidth(80)
  b.sub=b.sub or fontString(b,10,C.faint,'RIGHT'); b.sub:SetPoint('RIGHT',-10,0); b.sub:SetText(subs[b])
  b:HookScript('OnClick',function() m:Hide() end)
 end
 local vis=all
 practice.modeSeg={layout=function(list)
  vis=list
  for _,b in ipairs(all) do b:Hide() end
  for i,b in ipairs(list) do b:ClearAllPoints(); b:SetPoint('TOPLEFT',m,'TOPLEFT',4,-(4+(i-1)*28)); b:SetSize(222,26); b:Show() end
  m:SetHeight(8+#list*28)
 end}
 practice.modeSeg.layout(all)
 function L.bookMenu()
  if m:IsShown() then m:Hide() return end
  m.fill:color(.065,.075,.11,.98); m.shade:color(0,0,0,.5); m:Show()
 end
 -- the button shows the current exercise with its icon
 function L.bookModeLabel()
  local cur=practice.auto and modeAuto or nil
  if not cur then for _,b in ipairs(vis) do if b.on then cur=b break end end end
  cur=cur or modeCards
  mb.label:SetText(cur.label:GetText()); iconize(mb,icons[cur])
  local c=C.faint; mb.chev:SetVertexColor(c[1],c[2],c[3])
 end
 m:SetScript('OnShow',function(f) f.armed=false; C_Timer.After(.05,function() f.armed=true end) end)
 m:SetScript('OnUpdate',function(f)
  if f.armed and (IsMouseButtonDown('LeftButton') or IsMouseButtonDown('RightButton')) and not f:IsMouseOver() and not mb:IsMouseOver() then f:Hide() end
 end)
 practice:HookScript('OnHide',function() m:Hide() end)
end
-- practice page helpers (kept out of refresh: Lua allows it only 60 upvalues)
function L.frModes()
 -- French modes only for someone who uses French
 local fr=sourceLang()==3 or db.target==3
 if not fr then for _,w in ipairs(db.words) do if w.from==3 or w.to==3 then fr=true break end end end
 if practice.frShown~=fr then
  practice.frShown=fr
  practice.modeSeg.layout(fr and {practice.modeAuto,modeCards,modeTest,modeType,practice.modeCloze,modeGender,practice.modeVerbs} or {practice.modeAuto,modeCards,modeTest,modeType,practice.modeCloze})
 end
 if not fr and (practice.mode=='gender' or practice.mode=='verbs') then practice.mode='cards'; practice.question=nil end
 if practice.auto==nil then practice.auto=true; L.autoNext() end -- the book starts in auto
 setOn(practice.modeCloze,practice.mode=='cloze' and not practice.auto)
end
function L.layoutPractice(mode,n)
 if mode~='cloze' then qContext:SetFont(FONT,13,''); qContext:SetTextColor(C.sub[1],C.sub[2],C.sub[3]) end
 practice.speakB:SetShown(n>0 and mode~='gender' and L.canSpeak())
 input:ClearAllPoints(); input:SetPoint('TOPLEFT',40,-((H-80)-150)); L.paintInput()
 -- the question block is centred in the free space above the controls
 do
  local PH=H-80
  local bottom=({cards=PH-152,test=PH-212,verbs=PH-212,cloze=PH-212,gender=PH-106,type=PH-154})[mode] or PH-152
  local top=146
  local items={{qWord,0},{practice.ipa,4},{qInfo,6},{qContext,10},{qAnswer,12},{qExample,8}}
  local total,first=0,true
  for _,it in ipairs(items) do
   local t=it[1]:GetText(); it.on=t~=nil and t~=''
   if it.on then
    it.h=it[1]:GetStringHeight()
    -- a font not loaded yet measures 0: count one line of its size so nothing overlaps
    if type(it.h)~='number' or it.h<1 then local _,size=it[1]:GetFont(); it.h=(type(size)=='number' and size or 14)*1.3 end
    total=total+it.h+(first and 0 or it[2]); first=false end
  end
  local y=top+math.max(0,(bottom-top-total)/2); first=true
  for _,it in ipairs(items) do
   if it.on then
    if not first then y=y+it[2] end
    local fs=it[1]; fs:ClearAllPoints(); fs:SetPoint('TOPLEFT',(fs==qContext or fs==qExample) and 30 or 20,-y)
    if fs==qWord then
     -- the speaker sits right after the word, like in the mini window
     local sw=qWord:GetStringWidth(); local half=math.min((type(sw)=='number' and sw or 0)/2,(W-40)/2-40)
     practice.speakB:ClearAllPoints(); practice.speakB:SetPoint('LEFT',practice,'TOPLEFT',W/2+half+6,-(y+it.h/2))
    end
    y=y+it.h; first=false
   end
  end
 end
 -- dots: today's words, green once reviewed (French drills: this session's answers)
 do
  local list,doneN={},0
  if mode=='gender' or mode=='verbs' then
   for _,ok in ipairs(practice.history or {}) do list[#list+1]={state=ok and 'done' or 'bad'} end
  else
   local now,d=time(),today()
   local todo={}
   for i,w in ipairs(db.words) do
    local cur=(mode=='cards' and i==practice.cursor) or (practice.question and practice.question.id==i) or false
    if w.seen==d then list[#list+1]={state='done',current=cur}; doneN=doneN+1
    elseif (w.due or 0)<=now then todo[#todo+1]={state='todo',current=cur} end
   end
   for _,t in ipairs(todo) do list[#list+1]=t end
  end
  local st=db.stats
  L.drawDots(list,n>0 and 'Всё повторено на сегодня' or '',
   string.format('Сегодня повторено: %d из %d\nДней подряд: %d',doneN,#list,st.streak or 0))
 end
end
iconize(prevPage,'prev',true); iconize(nextPage,'next',true); iconize(L.dlg.prevB,'prev',true); iconize(L.dlg.nextB,'next',true)

-- Celebrations: a burst on a right answer, a shake on a wrong one, toasts for achievements
practice.combo=0; practice.inFlight=false; practice.flightReviews=0
local fx=CreateFrame('Frame',nil,UIParent); fx.pool={}; fx:SetFrameStrata('TOOLTIP'); fx:SetFrameLevel(5400); fx:SetSize(1,1); fx:EnableMouse(false)
-- a ring that grows and fades, with a check in the middle and "+1" floating up
local function burst(anchor,ok)
 if not anchor or not anchor:IsVisible() then return end
 local c=ok and C.good or C.bad
 local f=fx.pool and table.remove(fx.pool)
 if not f then
  f=CreateFrame('Frame',nil,fx); f:SetSize(64,64)
  f.ring=f:CreateTexture(nil,'ARTWORK'); f.ring:SetAllPoints(f); f.ring:SetTexture(MEDIA..'Ring.tga')
  f.glyph=f:CreateTexture(nil,'OVERLAY'); f.glyph:SetSize(28,28); f.glyph:SetPoint('CENTER')
  f.plus=fontString(f,13,C.good,'CENTER',true); f.plus:SetWidth(120); f.plus:SetPoint('BOTTOM',f,'TOP',0,-6)
  f.anim=f:CreateAnimationGroup()
  local grow=f.anim:CreateAnimation('Scale'); grow:SetDuration(.45); grow:SetSmoothing('OUT')
  if grow.SetScaleFrom then grow:SetScaleFrom(.6,.6); grow:SetScaleTo(1.25,1.25) else grow:SetScale(1.6,1.6) end
  local rise=f.anim:CreateAnimation('Translation'); rise:SetOffset(0,18); rise:SetDuration(.7); rise:SetSmoothing('OUT')
  local fade=f.anim:CreateAnimation('Alpha'); fade:SetFromAlpha(1); fade:SetToAlpha(0); fade:SetStartDelay(.35); fade:SetDuration(.4)
  f.anim:SetScript('OnFinished',function() f:Hide(); fx.pool=fx.pool or {}; fx.pool[#fx.pool+1]=f end)
 end
 f.ring:SetVertexColor(c[1],c[2],c[3],.9)
 f.glyph:SetTexture(ICONS..(ok and 'yes' or 'no')..'.tga'); f.glyph:SetVertexColor(c[1],c[2],c[3],1)
 f.plus:SetText(ok and ('+'..(practice.lastXP or 10)..' XP'..((practice.combo or 0)>1 and ('  x'..practice.combo) or '')) or '')
 f:ClearAllPoints(); f:SetPoint('CENTER',anchor,'CENTER',0,0); f:SetAlpha(1); f:Show()
 f.anim:Stop(); f.anim:Play()
end
local function shake(region)
 if not region or not region.GetParent then return end
 local host=region.shakeHost
 if not host then
  host=region:CreateAnimationGroup()
  for i,dx in ipairs({-6,12,-10,7,-3}) do local t=host:CreateAnimation('Translation'); t:SetOffset(dx,0); t:SetDuration(.05); t:SetOrder(i) end
  region.shakeHost=host
 end
 host:Stop(); host:Play()
end
-- Achievement toast: slides down from the top, trophy and sparkles, then leaves.
local toast=panel(320,64); toast:SetFrameStrata('FULLSCREEN_DIALOG'); toast:SetPoint('TOP',UIParent,'TOP',0,-110); own[toast]=true
toast.icon=toast:CreateTexture(nil,'OVERLAY'); toast.icon:SetSize(28,28); toast.icon:SetPoint('LEFT',18,0); toast.icon:SetTexture(ICONS..'trophy.tga')
toast.spark=toast:CreateTexture(nil,'OVERLAY'); toast.spark:SetSize(16,16); toast.spark:SetPoint('TOPLEFT',toast.icon,'TOPRIGHT',-6,6); toast.spark:SetTexture(ICONS..'sparkles.tga')
toast.title=fontString(toast,14,C.text,nil,true); toast.title:SetPoint('TOPLEFT',58,-14); toast.title:SetWidth(246)
toast.text=fontString(toast,12,C.sub); toast.text:SetPoint('TOPLEFT',58,-34); toast.text:SetWidth(246); toast.queue={}
toast.anim=toast:CreateAnimationGroup()
do
 local inA=toast.anim:CreateAnimation('Alpha'); inA:SetFromAlpha(0); inA:SetToAlpha(1); inA:SetDuration(.25); inA:SetOrder(1)
 local inT=toast.anim:CreateAnimation('Translation'); inT:SetOffset(0,-14); inT:SetDuration(.35); inT:SetSmoothing('OUT'); inT:SetOrder(1)
 local hold=toast.anim:CreateAnimation('Alpha'); hold:SetFromAlpha(1); hold:SetToAlpha(1); hold:SetDuration(2.6); hold:SetOrder(2)
 local out=toast.anim:CreateAnimation('Alpha'); out:SetFromAlpha(1); out:SetToAlpha(0); out:SetDuration(.5); out:SetOrder(3)
 toast.anim:SetScript('OnFinished',function() toast:Hide(); if toast.queue and #toast.queue>0 then local n=table.remove(toast.queue,1); toast.show(n[1],n[2],n[3]) end end)
 toast.sparkAnim=toast:CreateAnimationGroup(); toast.sparkAnim:SetLooping('BOUNCE')
 local tw=toast.sparkAnim:CreateAnimation('Alpha'); tw:SetFromAlpha(.3); tw:SetToAlpha(1); tw:SetDuration(.4); tw:SetTarget(toast.spark)
end
function toast.show(title,text,icon)
 if toast:IsShown() and toast.anim:IsPlaying() then toast.queue=toast.queue or {}; toast.queue[#toast.queue+1]={title,text,icon}; return end
 toast.title:SetText(title); toast.text:SetText(text or '')
 toast.icon:SetTexture(ICONS..(icon or 'trophy')..'.tga'); toast.icon:SetVertexColor(1,.84,.45)
 toast.spark:SetVertexColor(C.accentText[1],C.accentText[2],C.accentText[3])
 toast:SetAlpha(0); toast:Show(); toast.anim:Stop(); toast.anim:Play(); toast.sparkAnim:Play()
 if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then pcall(PlaySound,SOUNDKIT.UI_EPICLOOT_TOAST) end
end
L.toast=toast
-- Achievements, each shown once per character (db.achievements).
local ACHIEVEMENTS={
 {'first','Первое слово','Начало положено: слово в словаре.','star',function() return #db.words>=1 end},
 {'words10','10 слов','Десять слов в словаре.','book',function() return #db.words>=10 end},
 {'words50','50 слов','Полсотни слов. Отличный запас.','book',function() return #db.words>=50 end},
 {'words100','100 слов','Сотня слов в словаре!','trophy',function() return #db.words>=100 end},
 {'learned1','Выучено!','Первое слово дошло до уровня 5.','trophy',function() for _,w in ipairs(db.words) do if (w.box or 1)>=5 then return true end end end},
 {'combo5','5 подряд','Пять верных ответов без ошибок.','flame',function() return (practice.combo or 0)>=5 end},
 {'combo15','15 подряд','Пятнадцать верных подряд. Ты в ударе!','flame',function() return (practice.combo or 0)>=15 end},
 {'day20','20 за день','Двадцать повторений за сегодня.','sparkles',function() return db.stats.day==today() and (db.stats.today or 0)>=20 end},
 {'streak3','3 дня подряд','Занимаешься три дня подряд.','flame',function() return (db.stats.streak or 0)>=3 end},
 {'streak7','Неделя подряд','Семь дней подряд. Так держать!','trophy',function() return (db.stats.streak or 0)>=7 end},
 {'flight','Урок в полёте','Повторил слова во время полёта.','plane',function() return practice.inFlight and (practice.flightReviews or 0)>=3 end},
}
local function checkAchievements()
 if not db then return end
 db.achievements=db.achievements or {}
 for _,a in ipairs(ACHIEVEMENTS) do
  if not db.achievements[a[1]] and a[5]() then db.achievements[a[1]]=time(); toast.show(a[2],a[3],a[4]) end
 end
end
L.checkAchievements=checkAchievements
-- Every graded answer comes here (cards, choice, typing, gender, verbs, the mini window).
-- XP: 10 for a right answer (+5 in a streak of 5), 2 for trying; level n needs 50*n*(n-1) in total
function L.level(xp)
 xp=xp or db.xp or 0
 local n=1
 while xp>=50*(n+1)*n do n=n+1 end
 local from,to=50*n*(n-1),50*(n+1)*n
 return n,xp-from,to-from
end
-- after the daily goal every answer is worth more: x1.2, and x1.5 after twice the goal
function L.xpBonus()
 local done,goal=L.goalProgress()
 if goal<=0 or done<goal then return 1 end
 return done>=2*goal and 1.5 or 1.2
end
function L.addXP(n)
 local before=L.level()
 db.xp=(db.xp or 0)+n
 local after=L.level()
 if after>before then L.toast.show('Уровень '..after,'Так держать! До следующего: '..select(3,L.level())-select(2,L.level())..' XP','star') end
end
function L.learnedCount()
 local n=0
 for _,w in ipairs(db.words) do if (w.box or 1)>=5 then n=n+1 end end
 return n
end
function L.wordLearned(w)
 L.addXP(25)
 local a=words(w)
 L.toast.show('Слово выучено','«'..(a or '')..'» — уже на 5-м уровне. +25 XP','trophy')
end
function L.feedback(ok,anchor)
 practice.combo=ok and (practice.combo or 0)+1 or 0
 local base=ok and (10+((practice.combo or 0)>=5 and 5 or 0)) or 2
 practice.lastXP=math.floor(base*L.xpBonus()+.5)
 L.addXP(practice.lastXP)
 if practice.inFlight then practice.flightReviews=(practice.flightReviews or 0)+1 end
 -- a right answer gets the green burst; a miss only a soft shake, no cross
 if ok then burst(anchor or qWord,true) else shake(anchor or qWord) end
 checkAchievements()
end

-- Mini practice: a small window that stays on screen while you walk or fly -----------
-- One job: go over your words. A switch picks how: cards (recall), choice (pick of 4),
-- dictionary (just browse). Under the word, one line says what to do; a bar shows today.
-- A sentence where the word is used, with its translation: the sentence you met it in
-- (if the game has its translation), else the shortest example from the game's texts.
local function markWord(text,word,color)
 if not text or not word or word=='' then return text end
 local ft,fw=fold(text),fold(word)
 local s,e=ft:find(fw,1,true)
 if not s then
  -- Russian and French endings change: try the word without its last letter or two
  local chars={}
  for ch in fw:gmatch('[%z\1-\127\194-\244][\128-\191]*') do chars[#chars+1]=ch end
  local cut=(#chars>=6 and 2) or (#chars>=4 and 1) or 0
  if cut>0 then s,e=ft:find(table.concat(chars,'',1,#chars-cut),1,true) end
  if s then while e<#text and text:sub(e+1,e+1):match('[%a\128-\255]') do e=e+1 end end
 end
 if not s then return text end
 return text:sub(1,s-1)..color..text:sub(s,e)..'|r'..text:sub(e+1)
end
function L.usage(p)
 p=L.view(p)
 local a,t=words(p)
 if not a then return end
 local src,tr,own
 local c=p.context
 if c and #fold(c)>#fold(a)+3 and fold(c):find(fold(a),1,true) then
  local row=translate(c)
  local v=row and split(row)
  if v and v[p.from] and fold(v[p.from])==fold(c) and v[p.to] and v[p.to]~='' then src,tr,own=c,v[p.to],true end
 end
 if not src then
  -- a real sentence (4+ words), about 60 characters: long enough to show use, short to read
  local best,bestScore
  for _,ex in ipairs(examples(p)) do
   local n=select(2,ex[1]:gsub('%S+',''))
   if #ex[1]<=140 then
    local score=math.abs(#ex[1]-60)+(n<4 and 1000 or 0)
    if not best or score<bestScore then best,bestScore=ex,score end
   end
  end
  if best then src,tr=best[1],best[2] end
 end
 if not src then return end
 return markWord(src,a,'|cff94bcff'),markWord(tr,t,'|cffcfe0ff'),own
end
local MW=300
local mini=panel(MW,134); mini:SetFrameStrata('MEDIUM'); mini:EnableMouse(true); mini:SetMovable(true); mini:SetClampedToScreen(true)
mini:RegisterForDrag('LeftButton'); own[mini]=true
mini:SetScript('OnDragStart',mini.StartMoving)
mini:SetScript('OnDragStop',function(f) f:StopMovingOrSizing(); local p,_,rp,x,y=f:GetPoint(); db.miniPos={p,rp,x,y} end)
-- a little see-through, like the game's own panels: it should sit in the HUD, not over it
function L.skinMini()
 skinPanel(mini); mini.fill:color(C.panel[1],C.panel[2],C.panel[3],.84); mini.edge:color(1,1,1,.06); mini.shade:color(0,0,0,.35)
 mini.hero:SetAlpha(.85)
end
mini.hero=mini:CreateTexture(nil,'BACKGROUND',nil,-6); mini.hero:SetTexture(MEDIA..'Hero.tga')
mini.hero:SetTexCoord(0,1,0,(86*512/MW)/256)  -- full width: the picture's own rounded corners fit the window
mini.hero:SetPoint('TOPLEFT',0,0); mini.hero:SetPoint('TOPRIGHT',0,0); mini.hero:SetHeight(86)
mini.fade=mini:CreateTexture(nil,'BACKGROUND',nil,-5); mini.fade:SetTexture(MEDIA..'Fade.tga')
mini.fade:SetPoint('BOTTOMLEFT',mini.hero,'BOTTOMLEFT',0,0); mini.fade:SetPoint('BOTTOMRIGHT',mini.hero,'BOTTOMRIGHT',0,0); mini.fade:SetHeight(54)
mini.fade:SetVertexColor(C.panel[1],C.panel[2],C.panel[3],1)
mini.mode=nil
-- how to go over the words: a small menu on the mode's name
local MODES={{'auto','Авто','auto','Сам по уровню слова'},{'cards','Карты','cards','Помнишь перевод?'},{'test','Выбор','choice','Один из четырёх'},
 {'type','Впиши','type','Напиши перевод'},{'radio','Радио','radio','Слушать по кругу'},{'dict','Словарь','book','Просто листай'}}
local modeB=button(mini,8,9,100,22,'',function() L.miniMenu() end); modeB.kind='glass'; modeB.label:SetFont(FONT_MEDIUM,11,''); modeB.leftAlign=true
modeB.chev=modeB:CreateTexture(nil,'OVERLAY'); modeB.chev:SetSize(9,9); modeB.chev:SetPoint('RIGHT',-7,0); modeB.chev:SetTexture(MEDIA..'Icons\\down.tga')
modeB.tip='Как повторять'
local menu=CreateFrame('Frame',nil,mini); menu:SetFrameStrata('DIALOG'); menu:SetSize(176,4+#MODES*26+4); menu:SetPoint('TOPLEFT',modeB,'BOTTOMLEFT',0,-4)
menu.fill=nineSlice(menu,'FillSmall.tga',32,8,0,'BACKGROUND',0); menu.shade=nineSlice(menu,'Shadow.tga',64,24,10,'BACKGROUND',-1)
menu:EnableMouse(true); menu:Hide()
menu.items={}
local function setMiniMode(m) db.miniMode=m; mini.mode=m; mini.shown=false; mini.q=nil; mini.tq=nil; menu:Hide(); L.refreshMini(); if m=='radio' then L.radioStart() end end
for i,md in ipairs(MODES) do
 local b=button(menu,4,4+(i-1)*26,168,24,md[2],function() setMiniMode(md[1]) end)
 b.leftAlign=true; iconize(b,md[3]); b.label:SetFont(FONT_MEDIUM,12,''); b.label:SetWidth(70)
 b.sub=fontString(b,10,C.faint,'RIGHT'); b.sub:SetPoint('RIGHT',-8,0); b.sub:SetText(md[4])
 b.mode=md[1]; menu.items[i]=b
end
function L.miniMenu()
 if menu:IsShown() then menu:Hide() return end
 menu.fill:color(.065,.075,.11,.98); menu.shade:color(0,0,0,.5)
 for _,b in ipairs(menu.items) do
  setOn(b,b.mode==mini.mode)
 end
 menu:Show()
end
mini:HookScript('OnHide',function() menu:Hide() end)
menu:SetScript('OnShow',function(f) f.armed=false; C_Timer.After(.05,function() f.armed=true end) end)
menu:SetScript('OnUpdate',function(f)
 -- a click anywhere outside the menu (and its button) closes it
 if f.armed and (IsMouseButtonDown('LeftButton') or IsMouseButtonDown('RightButton')) and not f:IsMouseOver() and not modeB:IsMouseOver() then f:Hide() end
end)
local miniDir=button(mini,114,10,70,20,'',function() practice.reverse=not practice.reverse; mini.shown=false; mini.q=nil; L.refreshMini(); if book:IsShown() then refresh() end end)
miniDir.tip='Направление перевода'; miniDir.label:SetFont(FONT_MEDIUM,10,''); miniDir.kind='glass'
local miniOpen=button(mini,MW-54,9,22,22,'',function() open(2) end); miniOpen:ClearAllPoints(); miniOpen:SetPoint('TOPRIGHT',-32,-9); iconize(miniOpen,'expand',true); miniOpen.tip='Открыть большое окно'; miniOpen.kind='ghost'
local miniClose=button(mini,MW-30,9,22,22,'',function() L.toggleMini(false) end); miniClose:ClearAllPoints(); miniClose:SetPoint('TOPRIGHT',-8,-9); iconize(miniClose,'close',true); miniClose.tip='Убрать мини-окно'; miniClose.kind='ghost'
mini.word=fontString(mini,17,C.text,'CENTER',true); mini.word:SetPoint('TOPLEFT',30,-38); mini.word:SetPoint('TOPRIGHT',-30,-38); mini.word:SetWordWrap(false)
-- hover the word: the sentence where you met it (its translation only once the answer is open)
mini.wordHover=CreateFrame('Frame',nil,mini); mini.wordHover:SetPoint('TOPLEFT',mini.word,'TOPLEFT',0,4); mini.wordHover:SetPoint('BOTTOMRIGHT',mini.word,'BOTTOMRIGHT',0,-4)
mini.wordHover:SetScript('OnEnter',function(f)
 local p=mini.cursor and db.words[mini.cursor]; if not p then return end
 local src,tr=L.usage(p)
 local line=contextLine(p); if line=='' then line=src or '' end
 if line=='' then return end
 local open=mini.shown or (mini.q and mini.q.answered) or (mini.tq and mini.tq.answered) or mini.radioPhase==1 or mini.mode=='dict'
 GameTooltip:SetOwner(f,'ANCHOR_TOP')
 GameTooltip:SetText(words(L.view(p)) or '',1,1,1)
 GameTooltip:AddLine(line,C.text[1],C.text[2],C.text[3],true)
 local same=src and (line==src or src==p.context)
 if open and same and tr and tr~='' then GameTooltip:AddLine(tr,C.sub[1],C.sub[2],C.sub[3],true)
 elseif not open and same and tr then GameTooltip:AddLine('Перевод предложения — после ответа',C.faint[1],C.faint[2],C.faint[3]) end
 GameTooltip:Show()
end)
mini.wordHover:SetScript('OnLeave',function() GameTooltip:Hide() end)
-- the word still drags the window, like the rest of it
mini.wordHover:RegisterForDrag('LeftButton')
mini.wordHover:SetScript('OnDragStart',function() GameTooltip:Hide(); local f=mini:GetScript('OnDragStart'); if f then f(mini) end end)
mini.wordHover:SetScript('OnDragStop',function() local f=mini:GetScript('OnDragStop'); if f then f(mini) end end)
mini.word:SetShadowColor(0,0,0,.85); mini.word:SetShadowOffset(1,-1)
-- the speaker sits right after the word
local miniSpeak=button(mini,0,0,20,20,'',function()
 local p=mini.cursor and db.words[mini.cursor]
 if p then local _,_,from,_,a=sides(p); L.speak(a,from) end
end)
iconize(miniSpeak,'speak',true); miniSpeak.tip='Произнести'; miniSpeak.kind='ghost'
mini.hint=fontString(mini,13,C.sub,'CENTER'); mini.hint:SetPoint('TOPLEFT',14,-62); mini.hint:SetPoint('TOPRIGHT',-14,-62); mini.hint:SetWordWrap(false)
mini.hint:SetShadowColor(0,0,0,.85); mini.hint:SetShadowOffset(1,-1)
-- the translation under frosted glass: the text is smeared (copies with small offsets),
-- you see its length, not its letters; a click shows it
local rv=CreateFrame('Button',nil,mini); rv:SetHeight(22); rv:SetPoint('TOP',mini,'TOP',0,-60)
rv.fill=nineSlice(rv,'FillSmall.tga',32,8,0,'BACKGROUND',0)
rv.icon=rv:CreateTexture(nil,'OVERLAY'); rv.icon:SetSize(11,11); rv.icon:SetPoint('LEFT',9,0); rv.icon:SetTexture(MEDIA..'Icons\\show.tga')
-- the hidden translation: a rounded bar for each word, as long as the word, no letters
rv.text=fontString(rv,12,C.text,'LEFT'); rv.text:SetPoint('LEFT',26,0); rv.text:SetText('Показать перевод')
rv.measure=fontString(rv,13,C.accentText,'LEFT'); rv.measure:SetPoint('LEFT',-2000,0); rv.measure:SetAlpha(0)
rv.bars={}
function L.setReveal(text)
 local x,n=26,0
 for word in (text or ''):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gmatch('%S+') do
  n=n+1; if n>8 then break end
  rv.measure:SetText(word); local w=rv.measure:GetStringWidth(); if type(w)~='number' then w=30 end
  w=math.max(10,w)
  local b=rv.bars[n]
  if not b then b=CreateFrame('Frame',nil,rv); b.fill=nineSlice(b,'FillSmall.tga',32,4,0,'ARTWORK',0); rv.bars[n]=b end
  b:SetSize(w,8); b:ClearAllPoints(); b:SetPoint('LEFT',rv,'LEFT',x,0); b:Show()
  x=x+w+5
 end
 for i=n+1,#rv.bars do rv.bars[i]:Hide() end
 return x-5+14
end
rv:SetScript('OnClick',function() mini.shown=true; L.refreshMini() end)
rv:SetScript('OnEnter',function(f) f.hover=true; L.paintReveal(); GameTooltip:SetOwner(f,'ANCHOR_TOP'); GameTooltip:SetText('Посмотреть перевод',1,1,1); GameTooltip:Show() end)
rv:SetScript('OnLeave',function(f) f.hover=false; L.paintReveal(); GameTooltip:Hide() end)
function L.paintReveal()
 rv.fill:color(1,1,1,rv.hover and .08 or 0)
 local c=rv.hover and C.text or C.faint; rv.icon:SetVertexColor(c[1],c[2],c[3])
 rv.text:SetAlpha(rv.hover and .9 or .5); rv.icon:SetAlpha(rv.hover and .9 or .5)
end
L.paintReveal(); rv:Hide()
-- today's progress: done / (done + still due)
mini.bar=CreateFrame('Frame',nil,mini); mini.bar:SetPoint('TOPLEFT',14,-88); mini.bar:SetSize(MW-28-46,3)
mini.bar.bg=mini.bar:CreateTexture(nil,'ARTWORK'); mini.bar.bg:SetAllPoints(); mini.bar.bg:SetColorTexture(1,1,1,.08)
mini.bar.fg=mini.bar:CreateTexture(nil,'OVERLAY'); mini.bar.fg:SetPoint('TOPLEFT'); mini.bar.fg:SetHeight(3); mini.bar.fg:SetColorTexture(C.good[1],C.good[2],C.good[3],.9)
mini.left=fontString(mini,10,C.faint,'RIGHT'); mini.left:SetPoint('LEFT',mini.bar,'RIGHT',6,0); mini.left:SetWidth(0); mini.left:Hide()
-- one line of numbers: today towards the goal on the left; level, XP and learned words on the right
mini.today=fontString(mini,10,C.sub,'LEFT'); mini.stats=fontString(mini,10,C.faint,'RIGHT')
mini.bar.target=0
mini.bar:SetScript('OnUpdate',function(b,el)
 local w=b.fg:GetWidth() or 0
 local t=b.target or 0
 if math.abs(w-t)<.5 then if w~=t then b.fg:SetWidth(math.max(.01,t)) end return end
 b.fg:SetWidth(math.max(.01,w+(t-w)*math.min(1,el*6)))
end)
local BY=104
local BH=28
local half=(MW-34)/2
local miniNo=button(mini,14,BY,half,BH,'Не помню',function() L.miniGrade(false) end); iconize(miniNo,'no')
local miniYes=button(mini,20+half,BY,half,BH,'Помню',function() L.miniGrade(true) end); miniYes.kind='good'; iconize(miniYes,'yes')
local miniPrev=button(mini,14,BY,half,BH,'Назад',function() mini.cursor=(mini.cursor-2)%#db.words+1; L.refreshMini() end); iconize(miniPrev,'prev')
local miniNext=button(mini,20+half,BY,half,BH,'Дальше',function() mini.cursor=mini.cursor%#db.words+1; L.refreshMini() end); iconize(miniNext,'next')
mini.radioToken=0; mini.radioPhase=0; mini.radioPaused=false
local miniPlay=button(mini,14,BY,half,BH,'Пауза',function() mini.radioPaused=not mini.radioPaused; L.refreshMini() end); iconize(miniPlay,'pause')
local radioNext=button(mini,20+half,BY,half,BH,'Дальше',function() mini.cursor=pickNext(mini.cursor); L.radioStart() end); iconize(radioNext,'next')
for _,b in ipairs({miniNo,miniYes,miniPrev,miniNext,miniPlay,radioNext}) do b.label:SetFont(FONT_MEDIUM,12,'') end
-- Radio: the word is said, a pause, the translation is said, the next word; no grading
function L.radioStart()
 mini.radioToken=(mini.radioToken or 0)+1
 local tok=mini.radioToken
 mini.radioPhase=0
 if not mini.cursor or not db.words[mini.cursor] then mini.cursor=pickNext() end
 local p=mini.cursor and db.words[mini.cursor]
 L.refreshMini()
 if not p then return end
 local _,_,from,to,a,t=sides(p)
 L.speak(a,from)
 local function wait(sec,fn)
  local passed=0
  local function tick()
   if mini.radioToken~=tok or mini.mode~='radio' or not mini:IsShown() then return end
   if not mini.radioPaused then passed=passed+.5 end
   if passed>=sec then fn() else C_Timer.After(.5,tick) end
  end
  C_Timer.After(.5,tick)
 end
 wait(2.5,function()
  mini.radioPhase=1; L.speak(t,to); L.refreshMini()
  wait(4,function() mini.cursor=pickNext(mini.cursor); L.radioStart() end)
 end)
end
local miniOpts={}
for k=1,4 do
 local col,row=(k-1)%2,math.floor((k-1)/2)
 miniOpts[k]=button(mini,14+col*(half+6),BY+row*(BH+5),half,BH,'',function(self) L.miniChoose(self.value) end)
 miniOpts[k].label:SetFont(FONT,12,'')
end
-- typing: a rounded field with a round check button inside
local mi=CreateFrame('EditBox',nil,mini); mi:SetAutoFocus(false); mi:SetPoint('TOPLEFT',14,-BY); mi:SetSize(MW-28,BH+2)
mi:SetFont(FONT,14,''); mi:SetTextInsets(18,112,0,0); mi:SetTextColor(C.text[1],C.text[2],C.text[3]); own[mi]=true
mi.pill=nineSlice(mi,'Fill.tga',64,15,0,'BACKGROUND',-6); mi.ring=nineSlice(mi,'Line.tga',64,15,0,'BORDER',-6)
mi.hint=fontString(mi,12,C.faint); mi.hint:SetPoint('LEFT',18,0); mi.hint:SetText('Впиши перевод')
mi.go=button(mi,0,0,24,24,'',function() L.miniType(mi:GetText()) end); mi.go:ClearAllPoints(); mi.go:SetPoint('RIGHT',-3,0)
mi.go:SetFrameLevel(mi:GetFrameLevel()+2); mi.go.tip='Проверить (Enter)'
mi.skip=button(mi,0,0,70,22,'Не знаю',function() L.miniSkip() end); mi.skip:ClearAllPoints(); mi.skip:SetPoint('RIGHT',mi.go,'LEFT',-4,0)
mi.skip:SetFrameLevel(mi:GetFrameLevel()+2); mi.skip.kind='ghost'; mi.skip.label:SetFont(FONT_MEDIUM,11,''); mi.skip.tip='Показать перевод и дальше'
function L.paintMiniInput()
 local q=mini.tq
 local c,ring=C.accent,mi:HasFocus() and .85 or 0
 local fill={0,0,0,.3}
 if q and q.answered then c=q.ok and C.good or C.bad; ring=.85; fill={c[1]*.16+.05,c[2]*.16+.05,c[3]*.16+.05,.9} end
 mi.pill:color(fill[1],fill[2],fill[3],fill[4]); mi.ring:color(c[1],c[2],c[3],ring)
 local t=mi:GetText(); mi.hint:SetShown((t==nil or t=='') and not mi:HasFocus() and not (q and q.answered))
 mi.go.kind=((t and t~='') or (q and q.answered)) and 'good' or nil
 iconize(mi.go,(q and q.answered) and 'next' or 'yes',true)
 mi.go.tip=(q and q.answered) and 'Дальше (Enter)' or 'Проверить (Enter)'
 mi.skip:SetShown(not (q and q.answered))
 local w=mi.skip.label.GetUnboundedStringWidth and mi.skip.label:GetUnboundedStringWidth() or mi.skip.label:GetStringWidth()
 if type(w)=='number' then mi.skip:SetWidth(math.floor(w+22)) end
end
function L.miniSkip()
 local q=mini.tq
 if not q or q.answered then return end
 local p=db.words[q.id]
 q.meanings=p and L.meanings(p) or {q.right}
 q.answered=''; q.ok=false; q.skipped=true
 mini.grading=true; grade(q.id,false); mini.grading=false
 L.refreshMini(); if book:IsShown() then refresh() end
 mi:SetFocus() -- Enter moves on
end
mi:SetScript('OnEditFocusGained',function() L.paintMiniInput() end)
mi:SetScript('OnEditFocusLost',function() L.paintMiniInput() end)
mi:SetScript('OnTextChanged',function() L.paintMiniInput() end)
mi:SetScript('OnEnterPressed',function(e) L.miniType(e:GetText()) end)
mi:SetScript('OnEscapePressed',function(e) e:ClearFocus() end)
mini:HookScript('OnHide',function() mi:ClearFocus() end)
mini.input=mi
-- check what was typed (case, ё/е, a final dot do not matter; any of the listed meanings counts)
function L.miniType(text)
 local q=mini.tq
 if not q then return end
 if q.answered then mini.cursor=pickNext(q.id); mini.tq=nil; mi:SetText(''); L.refreshMini(); return end
 if not text or text:match('^%s*$') then return end
 local p=db.words[q.id]
 q.meanings=p and L.meanings(p) or {q.right}
 local ok=L.typedMatches(text,q.meanings)
 q.answered=text; q.ok=ok
 mini.grading=true; grade(q.id,ok); mini.grading=false; L.feedback(ok,mini.word)
 L.refreshMini(); if book:IsShown() then refresh() end
 -- no timer: the answer and the example stay until Enter (or the arrow in the field)
end
local grip=CreateFrame('Button',nil,mini); grip:SetSize(14,14); grip:SetPoint('BOTTOMRIGHT',-3,3); grip:SetFrameLevel(mini:GetFrameLevel()+5)
grip.tex=grip:CreateTexture(nil,'OVERLAY'); grip.tex:SetAllPoints(); grip.tex:SetTexture(MEDIA..'Grip.tga'); grip.tex:SetVertexColor(1,1,1,.25)
grip:SetScript('OnEnter',function(g) g.tex:SetVertexColor(1,1,1,.7); GameTooltip:SetOwner(g,'ANCHOR_RIGHT'); GameTooltip:SetText('Потяни: ширина и высота',1,1,1); GameTooltip:Show() end)
grip:SetScript('OnLeave',function(g) g.tex:SetVertexColor(1,1,1,.25); GameTooltip:Hide() end)
grip:SetScript('OnMouseDown',function(g)
 local l,t=mini:GetLeft(),mini:GetTop()
 mini:ClearAllPoints(); mini:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',l,t) -- keep the top-left corner in place
 local cx,cy=GetCursorPosition()
 local k=mini:GetEffectiveScale()
 g.start={x=cx,y=cy,w=mini:GetWidth(),h=mini:GetHeight(),k=k}
 g:SetScript('OnUpdate',function()
  local x,y=GetCursorPosition()
  local st=g.start
  db.miniW=math.floor(math.max(260,math.min(600,st.w+(x-st.x)/st.k)))
  db.miniH=math.floor(math.max(90,math.min(500,st.h-(y-st.y)/st.k)))
  L.refreshMini()
 end)
end)
grip:SetScript('OnMouseUp',function(g)
 g:SetScript('OnUpdate',nil)
 local p,_,rp,x,y=mini:GetPoint(); db.miniPos={p,rp,x,y}
end)
mini.cursor=nil; mini.shown=false
-- the usage inset: a darker card under the buttons, a thin accent line on its left
mini.ex=CreateFrame('Frame',nil,mini); mini.ex:SetPoint('TOPLEFT',14,-(BY+BH+8)); mini.ex:SetSize(MW-28,40)
mini.ex.fill=nineSlice(mini.ex,'FillSmall.tga',32,8,0,'BACKGROUND',0)
mini.ex.bar=mini.ex:CreateTexture(nil,'ARTWORK'); mini.ex.bar:SetWidth(2); mini.ex.bar:SetPoint('TOPLEFT',10,-8); mini.ex.bar:SetPoint('BOTTOMLEFT',10,8)
mini.ex.src=fontString(mini.ex,11,C.text); mini.ex.src:SetPoint('TOPLEFT',20,-8); mini.ex.src:SetWidth(MW-28-30); mini.ex.src:SetSpacing(2)
mini.ex.tr=fontString(mini.ex,11,C.sub); mini.ex.tr:SetPoint('TOPLEFT',mini.ex.src,'BOTTOMLEFT',0,-4); mini.ex.tr:SetWidth(MW-28-30); mini.ex.tr:SetSpacing(2)
mini.ex:Hide()
-- show it (or not) under y and return the window height
local function finish(y,p,on,clueOnly)
 local src,tr
 if on then src,tr=L.usage(p) end
 if clueOnly and src then tr='|cffffbd40Трудное слово: вспомни по примеру|r' end
 if not src then mini.ex:Hide(); return y+10 end
 local W=db.miniW or MW
 mini.ex.src:SetWidth(W-58); mini.ex.tr:SetWidth(W-58)
 mini.ex.fill:color(0,0,0,.28); mini.ex.bar:SetColorTexture(C.accent[1],C.accent[2],C.accent[3],.8)
 mini.ex.src:SetText(src); mini.ex.tr:SetText(tr or '')
 local h=8+mini.ex.src:GetStringHeight()+4+mini.ex.tr:GetStringHeight()+8
 mini.ex:SetHeight(h); mini.ex:Show()
 return y+6+h+10,y+6
end
-- Lay the window out for its width and height. Extra height (beyond what the content needs)
-- goes half above the word and all above the buttons, so the word stays in the picture and the
-- buttons stay at the bottom.
-- Every meaning we know for a saved word: its translation (all parts), other rows of the
-- lexicon, aligned translations and Wiktionary. Typing any of them counts.
-- Meanings by part of speech for English words (Senses.lua, Wiktionary): {{pos='сущ.',words={...}},...}
local POS_RU={n='сущ.',v='гл.',a='прил.',r='нар.'}
function L.sensesFor(p)
 p=L.view(p)
 -- English words: Russian or French; French words: Russian or English
 local text
 if p.from==1 and (p.to==2 or p.to==3) then text=L.sensesText
 elseif p.from==3 and (p.to==2 or p.to==1) then text=L.sensesTextFR end
 if not text then return end
 local a=words(p)
 if not a or a:find(' ',1,true) then return end
 a=a:gsub("^[lL]['’]",'')
 local keys={fold(a)}
 local st=stems(fold(a),p.from); if type(st)=='table' then for _,k in ipairs(st) do keys[#keys+1]=fold(k) end end
 for _,k in ipairs(keys) do
  local s0=text:find('\n'..k..'\t',1,true)
  if s0 then
   local line=text:match('\n[^\n\t]+\t([^\n]*)',s0)
   local f1,f2=line:match('^([^\t]*)\t?(.*)$')
   local field=p.to==2 and f1 or f2
   if field and field~='' then
    local out={}
    for pos,list in field:gmatch('(%a):([^;]+)') do
     local ws={}
     for w in list:gmatch('[^,]+') do ws[#ws+1]=w end
     out[#out+1]={pos=POS_RU[pos] or pos,words=ws}
    end
    if #out>0 then return out end
   end
  end
 end
end
function L.meanings(p)
 p=L.view(p)
 local a,t=words(p)
 local out,seen={},{}
 local function add(v)
  for part in ((v or '')..','):gmatch('([^,;/]+)[,;/]') do
   part=part:gsub('^%s+',''):gsub('%s+$',''):gsub('%b()',''):gsub('%s+$','')
   local k=fold(part):gsub('ё','е')
   if part~='' and not seen[k] then seen[k]=true; out[#out+1]=part end
  end
 end
 add(t)
 for _,v in ipairs(variants(p)) do add(v) end
 for _,g in ipairs(L.sensesFor(p) or {}) do for _,w in ipairs(g.words) do add(w) end end
 local key=a and fold(a)
 if key then
  for _,src in ipairs({L.align,L.wikt}) do
   local d=src and src[p.from] and src[p.from][p.to]
   local v=d and d[key]
   if v then add(v) end
  end
 end
 return out
end
-- Other meanings for a word (not the main one), and which of them the sentence it was met in
-- uses: if the game has that sentence translated, the meaning found in the translation wins.
local function stemOf(x)
 local c={} for ch in fold(x):gsub('ё','е'):gmatch('[%z\1-\127\194-\244][\128-\191]*') do c[#c+1]=ch end
 local n=#c>=6 and #c-2 or (#c>=4 and #c-1 or #c)
 return table.concat(c,'',1,n)
end
function L.otherMeanings(p,main)
 local all=L.meanings(p)
 local mk=main and stemOf(main)
 local out={}
 for _,m in ipairs(all) do if #out<4 and stemOf(m)~=mk then out[#out+1]=m end end
 local here
 local c=p.context
 if c and #c<=500 then
  local row=translate(c)
  local v=row and split(row)
  local vp=L.view(p)
  local tr=v and v[vp.to]
  local fc=v and fold(v[vp.from] or '')
  if tr and tr~='' and fc~='' and #fc>#fold(words(p) or '')+3 then
   local ft=fold(tr):gsub('ё','е')
   for _,m in ipairs(all) do if ft:find(stemOf(m),1,true) then here=m break end end
  end
 end
 return out,here
end
function L.meaningLine(list,here,p)
 local groups=p and L.sensesFor(p)
 if groups then
  -- "сущ. медведь  ·  гл. носить, держать": the main translation plain, the sentence's meaning lit
  local hs=here and stemOf(here)
  local parts={}
  for _,g in ipairs(groups) do
   local ws={}
   for _,w in ipairs(g.words) do ws[#ws+1]=(hs and stemOf(w)==hs) and ('|cff94bcff'..w..'|r') or w end
   parts[#parts+1]='|cff6f7891'..g.pos..'|r '..table.concat(ws,', ')
  end
  return table.concat(parts,'   ')
 end
 if #list==0 then return '' end
 local parts={}
 for _,m in ipairs(list) do parts[#parts+1]=(m==here) and ('|cff94bcff'..m..'|r') or m end
 return 'ещё значения: '..table.concat(parts,'  ·  ')
end
-- typed vs expected: case, ё/е, punctuation, articles do not matter; a different ending of the
-- same word (Russian/French) is fine for longer words (припасы = припас)
function L.typedMatches(typed,meanings)
 local function norm(x)
  x=fold(x or ''):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('ё','е'):gsub('’',"'")
  x=x:gsub('[%.!%?,;:]',''):gsub('%s+',' '):gsub('^%s+',''):gsub('%s+$','')
  x=x:gsub("^l'",''):gsub('^(%S+) ',function(w) if w=='le' or w=='la' or w=='les' or w=='un' or w=='une' or w=='the' or w=='a' or w=='an' or w=='to' then return '' end end)
  return x
 end
 local function chars(x) local c={} for ch in x:gmatch('[%z\1-\127\194-\244][\128-\191]*') do c[#c+1]=ch end return c end
 local tv=norm(typed)
 if tv=='' then return false end
 local tc=chars(tv)
 for _,m in ipairs(meanings) do
  local mv=norm(m)
  if tv==mv then return true end
  local mc=chars(mv)
  if #tc>=5 and #mc>=5 and math.abs(#tc-#mc)<=2 and not tv:find(' ') and not mv:find(' ') then
   local n=math.min(#tc,#mc)-2
   if table.concat(tc,'',1,n)==table.concat(mc,'',1,n) then return true end
  end
 end
 return false
end
local function textW(fs)
 local w=(fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth()
 return type(w)=='number' and w or 40
end
function L.layoutMini(h0,exY)
 local W=db.miniW or MW
 -- the header buttons hug their text: icon + label + chevron, and "EN → RU"
 local lw=textW(modeB.label)
 modeB.label:SetWidth(lw+2); modeB:SetWidth(math.floor(25+lw+8+9+8)); L.paint(modeB)
 local dw=textW(miniDir.label)
 miniDir:SetWidth(math.floor(dw+22)); miniDir:ClearAllPoints(); miniDir:SetPoint('TOPLEFT',8+modeB:GetWidth()+6,-10); L.paint(miniDir)
 local H=math.max(h0,db.miniH or 0)
 local e2=H-h0; local e1=math.floor(e2/2)
 mini:SetSize(W,H)
 local heroH=math.min(86+e1,math.floor(W*168/512))
 mini.hero:SetHeight(heroH); mini.hero:SetTexCoord(0,1,0,(heroH*512/W)/256)
 mini.word:ClearAllPoints(); mini.word:SetPoint('TOPLEFT',30,-(38+e1)); mini.word:SetPoint('TOPRIGHT',-30,-(38+e1))
 mini.hint:ClearAllPoints(); mini.hint:SetPoint('TOPLEFT',14,-(62+e1)); mini.hint:SetPoint('TOPRIGHT',-14,-(62+e1))
 rv:ClearAllPoints(); rv:SetPoint('TOP',mini,'TOP',0,-(60+e1))
 local ww=mini.word:GetStringWidth()
 miniSpeak:ClearAllPoints(); miniSpeak:SetPoint('LEFT',mini,'TOP',(type(ww)=='number' and math.min(ww,W-80) or 0)/2+6,-(48+e1))
 mini.today:ClearAllPoints(); mini.today:SetPoint('TOPLEFT',14,-(82+e2))
 mini.stats:ClearAllPoints(); mini.stats:SetPoint('TOPRIGHT',-14,-(82+e2))
 mini.bar:ClearAllPoints(); mini.bar:SetPoint('TOPLEFT',14,-(96+e2)); mini.bar:SetWidth(W-28)
 local half=(W-34)/2
 local function put(b,x,y,w,h) b:ClearAllPoints(); b:SetPoint('TOPLEFT',x,-(y+e2)); b:SetSize(w,h); L.paint(b) end
 put(miniNo,14,BY,half,BH); put(miniYes,20+half,BY,half,BH)
 put(miniPrev,14,BY,half,BH); put(miniNext,20+half,BY,half,BH)
 put(miniPlay,14,BY,half,BH); put(radioNext,20+half,BY,half,BH)
 for k=1,4 do local col,row=(k-1)%2,math.floor((k-1)/2); put(miniOpts[k],14+col*(half+6),BY+row*(BH+5),half,BH) end
 mi:ClearAllPoints(); mi:SetPoint('TOPLEFT',14,-(BY+e2)); mi:SetWidth(W-28)
 if exY then mini.ex:ClearAllPoints(); mini.ex:SetPoint('TOPLEFT',14,-(exY+e2)); mini.ex:SetWidth(W-28) end
end
local function hideAll() for _,b in ipairs({miniNo,miniYes,miniPrev,miniNext,miniPlay,radioNext,miniOpts[1],miniOpts[2],miniOpts[3],miniOpts[4]}) do b:Hide() end; rv:Hide(); mi:Hide() end
-- four answers: the right one and three from your other words (or the lexicon)
local function makeChoice(i)
 local _,ans,_,to=sides(db.words[i])
 local opts,seen={ans},{[fold(ans)]=true}
 local order={}
 for j=1,#db.words do if j~=i then order[#order+1]=j end end
 for k=#order,2,-1 do local j=math.random(k); order[k],order[j]=order[j],order[k] end
 for _,j in ipairs(order) do
  if #opts>=4 then break end
  local _,o=sides(db.words[j])
  if o and not seen[fold(o)] then seen[fold(o)]=true; opts[#opts+1]=o end
 end
 for _=1,8 do
  if #opts>=4 then break end
  local o=randomWord(to,seen); if o then seen[fold(o)]=true; opts[#opts+1]=withArticle(o,to) end
 end
 for k=#opts,2,-1 do local j=math.random(k); opts[k],opts[j]=opts[j],opts[k] end
 return {id=i,right=ans,options=opts}
end
-- the right side of the mini stats line: bonus, level, XP, learned; parts that do not fit are dropped
-- a long answer on a small button: a smaller size first (down to 10), cut with "…" only after that
function L.fitLabel(b)
 local room=(type(b:GetWidth())=='number' and b:GetWidth() or 120)-14
 local fs=b.label
 fs:SetWidth(room); fs:SetWordWrap(false); fs:SetFont(FONT,12,'')
 local w=fs:GetStringWidth()
 if type(w)=='number' and w>room then
  -- too long for one line: a size smaller, on two lines (the button is tall enough)
  fs:SetFont(FONT,11,''); fs:SetWordWrap(true); if fs.SetMaxLines then fs:SetMaxLines(2) end
 end
end
function L.miniStats(bonus)
 local parts={}
 if bonus>1 then parts[#parts+1]='|cff3ddc80+'..math.floor((bonus-1)*100+.5)..'% XP|r' end
 parts[#parts+1]='ур. '..L.level()
 parts[#parts+1]=(db.xp or 0)..' XP'
 parts[#parts+1]='выуч. '..L.learnedCount()
 local function num(v,d) return type(v)=='number' and v or d end
 local room=num(mini:GetWidth(),260)-28-num(mini.today:GetStringWidth(),0)-12
 for k=#parts,1,-1 do
  mini.stats:SetText(table.concat(parts,' · ',1,k))
  if num(mini.stats:GetStringWidth(),0)<=room or k==1 then break end
 end
end
function L.refreshMini()
 if not mini:IsShown() then return end
 if db.miniAutoV~=16 then db.miniAutoV=16; if db.miniMode=='cards' then db.miniMode='auto' end end
 mini.mode=mini.mode or db.miniMode or 'auto'
 for _,md in ipairs(MODES) do if md[1]==mini.mode then modeB.label:SetText(md[2]); iconize(modeB,md[3]) end end
 local c=C.faint; modeB.chev:SetVertexColor(c[1],c[2],c[3])
 hideAll()
 local n=#db.words
 local s=db.stats; local done=(s.day==today() and s.today) or 0; local due=dueCount()
 local goal=db.goal or 10
 local total=goal>0 and goal or (done+due)
 mini.bar.target=(mini.bar:GetWidth() or 0)*math.min(1,done/math.max(1,total))
 local c=done>=total and total>0 and C.good or C.sub
 local bonus=L.xpBonus()
 mini.today:SetText('Сегодня '..done..' / '..total); mini.today:SetTextColor(c[1],c[2],c[3])
 L.miniStats(bonus)
 if n==0 then
  miniDir:Hide(); miniSpeak:Hide(); L.layoutMini(100)
  mini.word:SetText('Пока нет слов'); mini.hint:SetText('Зажми '..keyNames[db.key]..' над словом и нажми S'); mini.ex:Hide()
  return
 end
 if not mini.cursor or not db.words[mini.cursor] then mini.cursor=pickNext() or 1; mini.shown=false; mini.q=nil end
 local p=db.words[mini.cursor]
 local ask,ans,from,to=sides(p)
 local langs={'EN','RU','FR'}
 miniDir:Show(); miniDir.label:SetText((langs[from] or '?')..' → '..(langs[to] or '?')); L.paint(miniDir)
 mini.word:SetText(ask)
 miniSpeak:SetShown(L.canSpeak())
 local m=mini.mode
 if m=='auto' then
  -- the exercise is chosen once per word: grading changes its level, and a fresh choice
  -- would show the same word again as a card and count it twice
  if mini.autoFor~=mini.cursor then mini.autoFor=mini.cursor; mini.autoM=L.autoMode(p); if mini.autoM=='cloze' then mini.autoM='type' end end
  m=mini.autoM
 end
 local hard=(p.lapses or 0)>=4
 mini.hint:SetTextColor(C.accentText[1],C.accentText[2],C.accentText[3]); mini.hint:SetText('')
 if m=='radio' then
  mini.hint:SetText(mini.radioPhase==1 and ans or '')
  miniPlay.label:SetText(mini.radioPaused and 'Играть' or 'Пауза'); iconize(miniPlay,mini.radioPaused and 'play' or 'pause')
  miniPlay:Show(); radioNext:Show()
  L.layoutMini(finish(BY+BH,p,mini.radioPhase==1))
  return
 end
 if m=='dict' then
  mini.hint:SetText(ans)
  miniPrev:Show(); miniNext:Show()
  L.layoutMini(finish(BY+BH,p,true))
 elseif m=='test' then
  if not mini.q or mini.q.id~=mini.cursor then mini.q=makeChoice(mini.cursor) end
  local q=mini.q
  mini.hint:SetTextColor(C.sub[1],C.sub[2],C.sub[3]); mini.hint:SetText(q.answered and (q.ok and 'Верно' or ('Правильно: '..q.right)) or '')
  for k=1,4 do
   local b,o=miniOpts[k],q.options[k]
   if o then
    b.value=o; b.label:SetText(o); b:Show()
    L.fitLabel(b)
    b.mark=q.answered and ((o==q.right and C.good) or (o==q.answered and C.bad)) or nil
    b:Enable()
    L.paint(b)
   end
  end
  L.layoutMini(finish(BY+(#q.options>2 and (2*BH+5) or BH),p,q.answered~=nil))
 elseif m=='type' then
  if not mini.tq or mini.tq.id~=mini.cursor then mini.tq={id=mini.cursor,right=ans} end
  local q=mini.tq
  if q.answered then
   local c=q.ok and C.good or C.bad
   mini.hint:SetTextColor(c[1],c[2],c[3])
   local others={}
   for _,m in ipairs(q.meanings or {}) do if #others<3 and not L.typedMatches(m,{q.answered}) then others[#others+1]=m end end
   local more=#others>0 and ('  ·  также: '..table.concat(others,', ')) or ''
   mini.hint:SetText(q.ok and ('Верно'..more) or ('Правильно: '..table.concat(q.meanings or {ans},', ',1,math.min(3,#(q.meanings or {ans})))))
  end -- before the answer: nothing under the word, the field says what to do
  mi:Show(); L.paintMiniInput()
  L.layoutMini(finish(BY+BH+2,p,q.answered~=nil))
 else
  -- cards: grade right away; the translation waits under frosted glass until clicked
  if mini.shown then
   local more=L.otherMeanings(p,(select(2,words(L.view(p)))))
   mini.hint:SetText(ans..(#more>0 and ('|cff6f7891  ·  '..table.concat(more,', ',1,math.min(2,#more))..'|r') or ''))
  else
   rv:SetWidth(rv.text:GetStringWidth()+40); rv:Show(); L.paintReveal()
  end
  miniNo:Show(); miniYes:Show()
  if hard and not mini.shown then
   -- a word missed again and again: its own sentence as a clue, the translation still hidden
   L.layoutMini(finish(BY+BH,p,true,true))
  else L.layoutMini(finish(BY+BH,p,mini.shown)) end
 end
end
function L.miniGrade(ok)
 if not mini.cursor then return end
 mini.grading=true; grade(mini.cursor,ok); mini.grading=false; L.feedback(ok,mini.word)
 mini.cursor=pickNext(mini.cursor); mini.shown=false; mini.q=nil
 L.refreshMini(); if book:IsShown() then refresh() end
end
-- choice: answer, show right and wrong, then the next word by itself
function L.miniChoose(value)
 local q=mini.q; if not q then return end
 -- answered already: any answer button goes straight to the next word
 if q.answered then mini.cursor=pickNext(q.id); mini.q=nil; L.refreshMini(); if book:IsShown() then refresh() end return end
 q.answered=value; q.ok=value==q.right
 mini.grading=true; grade(q.id,q.ok); mini.grading=false; L.feedback(q.ok,mini.word)
 L.refreshMini()
 local function later()
  if mini.q~=q then return end
  mini.cursor=pickNext(q.id); mini.q=nil; L.refreshMini(); if book:IsShown() then refresh() end
 end
 C_Timer.After(q.ok and .8 or 1.4,later)
end
function L.toggleMini(on)
 if on==nil then on=not mini:IsShown() end
 db.miniOn=on
 if on then
  mini:ClearAllPoints(); mini:SetScale(1); db.miniScale=nil
  local p=db.miniPos
  if p then mini:SetPoint(p[1],UIParent,p[2],p[3],p[4]) else mini:SetPoint('RIGHT',UIParent,'RIGHT',-60,60) end
  mini:Show(); L.skinMini(); L.refreshMini()
  if book:IsShown() then book:Hide() end -- pinned: the big window is not needed now
 else mini:Hide() end
 if L.pinB then setOn(L.pinB,on) end
end
L.mini=mini
mini:HookScript('OnShow',function() C_Timer.After(.05,function() L.refreshMini(); L.retext() end); C_Timer.After(.5,function() L.refreshMini(); L.retext() end) end)
-- the pin in the book's header
local pinB=button(book,W-82,16,28,28,'',function() L.toggleMini() end); pinB.kind='ghost'; iconize(pinB,'pin',true)
pinB.tip='Закрепить мини-окно: повторяй слова на ходу'
L.pinB=pinB

-- In flight: offer to review words -----------------------------------------------------
local flight=panel(400,56); flight:SetFrameStrata('HIGH'); flight:SetPoint('TOP',UIParent,'TOP',0,-170); own[flight]=true
flight.icon=flight:CreateTexture(nil,'OVERLAY'); flight.icon:SetSize(22,22); flight.icon:SetPoint('LEFT',16,0); flight.icon:SetTexture(ICONS..'plane.tga')
flight.icon:SetVertexColor(C.accentText[1],C.accentText[2],C.accentText[3])
flight.text=fontString(flight,12,C.sub); flight.text:SetPoint('LEFT',48,0); flight.text:SetWidth(110)
local flightGo=button(flight,166,13,110,30,'Повторить',function()
 practice.inFlight=true; practice.flightReviews=0
 L.toggleMini(true); flight:Hide()
end)
iconize(flightGo,'repeat')
-- Radio for the flight: hands free, the words and translations are spoken until landing
local flightRadio=button(flight,282,13,106,30,'Слушать',function()
 practice.inFlight=true; practice.flightReviews=0
 mini.flightRadio=mini.mode or db.miniMode or 'auto'; mini.mode='radio'; mini.radioPaused=false
 L.toggleMini(true); flight:Hide(); L.radioStart()
end)
iconize(flightRadio,'radio')
flightRadio.tip='Радио: слово звучит, потом его перевод, и так до посадки'
local function onTaxi() return UnitOnTaxi and UnitOnTaxi('player') end
local watcher=CreateFrame('Frame')
watcher:RegisterEvent('PLAYER_CONTROL_LOST'); watcher:RegisterEvent('PLAYER_CONTROL_GAINED'); watcher:RegisterEvent('PLAYER_ENTERING_WORLD')
watcher:SetScript('OnEvent',function(_,event)
 if not db then return end
 if event=='PLAYER_CONTROL_GAINED' or not onTaxi() then
  -- the taxi starts a moment after control is lost: look again shortly
  if event=='PLAYER_CONTROL_LOST' then C_Timer.After(1.5,function() if onTaxi() then watcher:GetScript('OnEvent')(watcher,'TAXI_STARTED') end end) return end
  flight:Hide(); practice.inFlight=false
  -- landed: the radio started for the flight stops, the mini window goes back to its mode
  if mini.flightRadio then
   mini.mode=mini.flightRadio; mini.flightRadio=nil; mini.radioToken=(mini.radioToken or 0)+1
   if mini:IsShown() then L.refreshMini() end
  end
  return
 end
 if #db.words==0 or db.flightPrompt==false then return end
 local due=dueCount()
 flight.text:SetText(due>0 and ('В полёте. К повторению: '..due) or 'В полёте. Повторим слова?')
 if not mini:IsShown() then flight:Show(); skinPanel(flight) end
end)
L.flight=flight
end

do -- winter: snow falls in the book and the mini window (Dec 15 – Jan 15 by itself, or /wl snow)
local function season() local m,d=tonumber(date('%m')),tonumber(date('%d')); return (m==12 and d>=15) or (m==1 and d<=15) end
local function snowOn() if db.snow==nil then return season() end return db.snow end
local fields={}
-- flakes are textures on the window itself, between the banner and the buttons, so text stays readable
local function field(host,count)
 local fl={host=host}
 for i=1,count do
  local crystal=i%5==0
  local t=host:CreateTexture(nil,'BACKGROUND',nil,-4)
  t:SetTexture(MEDIA..(crystal and 'SnowCrystal.tga' or 'Snow.tga'))
  local s=crystal and math.random(6,9) or math.random(2,4)
  t:SetSize(s,s); t:SetBlendMode('ADD')
  fl[i]={tex=t,x=math.random()*host:GetWidth(),y=math.random()*host:GetHeight(),
   v=(crystal and 14 or 10)+math.random()*22,sway=4+math.random()*10,ph=math.random()*6.28,
   spin=crystal and (math.random()-.5)*1.2 or 0,a=.35+math.random()*.5,rot=0}
  t:Hide()
 end
 fields[#fields+1]=fl
 return fl
end
local function show(fl,on) for _,f in ipairs(fl) do f.tex:SetShown(on) end; fl.on=on end
local driver=CreateFrame('Frame')
local clock=0
driver:SetScript('OnUpdate',function(_,el)
 if el>.1 then el=.1 end
 clock=clock+el
 for _,fl in ipairs(fields) do
  local h=fl.host
  if fl.on and h:IsVisible() then
   local w,ht=h:GetWidth(),h:GetHeight()
   for _,f in ipairs(fl) do
    f.y=f.y+f.v*el
    if f.y>ht then f.y=-12; f.x=math.random()*w end
    local x=f.x+math.sin(clock*.8+f.ph)*f.sway
    f.tex:SetPoint('CENTER',h,'TOPLEFT',x,-f.y)
    -- brighter in the banner, melting towards the bottom of the window
    f.tex:SetAlpha(f.a*math.max(0,1-f.y/ht)^.7)
    if f.spin~=0 then f.rot=f.rot+f.spin*el; f.tex:SetRotation(f.rot) end
   end
  end
 end
end)
local bookSnow,miniSnow=field(book,46),field(L.mini,16)
function L.applySnow()
 local on=snowOn()
 show(bookSnow,on); show(miniSnow,on)
 -- one greeting per winter, keyed by the December's year
 local winter=tonumber(date('%Y'))-(date('%m')=='01' and 1 or 0)
 if on and season() and db.greeted~=winter then
  db.greeted=winter
  L.toast.show('С Рождеством и Новым годом!','Снег в книге до 15 января. /wl snow — выключить.','sparkles')
 end
end
function L.toggleSnow()
 db.snow=not snowOn()
 L.applySnow()
 DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r снег '..(db.snow and 'включён' or 'выключен'))
end
L.season=season
end

do -- Onboarding: five short steps on the first start (again: /wl setup or the button in settings)
local OW,OH=400,440
local ob=panel(OW,OH); ob:SetFrameStrata('FULLSCREEN_DIALOG'); ob:SetPoint('CENTER',0,40); ob:EnableMouse(true); own[ob]=true
ob:SetMovable(true); ob:RegisterForDrag('LeftButton'); ob:SetScript('OnDragStart',ob.StartMoving); ob:SetScript('OnDragStop',ob.StopMovingOrSizing)
ob.hero=ob:CreateTexture(nil,'BACKGROUND',nil,-5); ob.hero:SetTexture(MEDIA..'Hero.tga')
ob.hero:SetPoint('TOPLEFT'); ob.hero:SetPoint('TOPRIGHT'); ob.hero:SetHeight(120); ob.hero:SetTexCoord(0,1,0,(120*512/OW)/256)
ob.fade=ob:CreateTexture(nil,'BACKGROUND',nil,-4); ob.fade:SetTexture(MEDIA..'Fade.tga'); ob.fade:SetPoint('BOTTOMLEFT',ob.hero); ob.fade:SetPoint('BOTTOMRIGHT',ob.hero); ob.fade:SetHeight(60)
ob.fade:SetVertexColor(C.panel[1],C.panel[2],C.panel[3],1)
ob.step=fontString(ob,11,C.sub); ob.step:SetPoint('TOPLEFT',24,-22)
ob.title=fontString(ob,20,C.text,nil,true); ob.title:SetPoint('TOPLEFT',24,-62); ob.title:SetWidth(OW-48); ob.title:SetShadowColor(0,0,0,.8); ob.title:SetShadowOffset(1,-1)
ob.text=fontString(ob,13,C.sub); ob.text:SetPoint('TOPLEFT',24,-92); ob.text:SetWidth(OW-48); ob.text:SetSpacing(3)
local skip=button(ob,OW-40,14,26,26,'',function() db.onboarded=true; ob:Hide(); if db.miniOn then L.toggleMini(true) end end); L.iconize(skip,'close',true); skip.kind='ghost'; skip.tip='Пропустить'
-- choices: big rows with a title and a hint; picked one is lit
ob.opts={}
for i=1,5 do
 local b=button(ob,24,0,OW-48,40,'',function(self) if self.pick then self.pick() end; L.onbDraw() end)
 b.leftAlign=true; b.label:SetFont(FONT_MEDIUM,13,''); b.label:SetWidth(OW-48-120)
 b.sub=fontString(b,11,C.faint,'RIGHT'); b.sub:SetPoint('RIGHT',-14,0)
 ob.opts[i]=b
end
ob.dots={}
for i=1,5 do local t=ob:CreateTexture(nil,'ARTWORK'); t:SetTexture(MEDIA..'Dot.tga'); t:SetSize(7,7); t:SetPoint('BOTTOM',ob,'BOTTOM',(i-3)*14,76); ob.dots[i]=t end
local back=button(ob,24,OH-60,100,32,'Назад',function() ob.i=math.max(1,ob.i-1); L.onbDraw() end); back.kind='ghost'; L.iconize(back,'prev')
local nextB=button(ob,OW-24-140,OH-60,140,32,'Дальше',function()
 if ob.i<5 then ob.i=ob.i+1; L.onbDraw() else db.onboarded=true; ob:Hide(); if db.miniOn then L.toggleMini(true) end end
end)
nextB.kind='good'
local KEYS={{'Alt','держи Alt и наводи'},{'Ctrl','держи Ctrl и наводи'},{'Shift','держи Shift и наводи'}}
local STEPS={
 {'Что учим?','Выбери язык текста в игре и язык перевода. Поменять можно в любой момент в настройках.',function()
  local pairs={{1,2,'Английский → русский','EN → RU'},{3,2,'Французский → русский','FR → RU'},{2,1,'Русский → английский','RU → EN'},{1,3,'Английский → французский','EN → FR'}}
  local o={}
  for _,p in ipairs(pairs) do o[#o+1]={p[3],p[4],function() db.source=p[1]; db.target=p[2]; change() end,sourceLang()==p[1] and db.target==p[2],'lang'} end
  return o
 end},
 {'Как переводить','Зажми клавишу и наведи курсор на любой текст: подсказку, задание, предмет. Слово подсветится, рядом появится перевод.',function()
  local o={}
  for i,k in ipairs(KEYS) do o[#o+1]={k[1],k[2],function() db.key=i; change() end,db.key==i,'type'} end
  o[#o+1]={'Нажал — включено','без удержания: '..keyNames[db.key]..' включает и выключает',function() db.toggleKey=not db.toggleKey; change() end,db.toggleKey,'pin'}
  return o
 end},
 {'Сколько в день?','Цель на день: кольцо вокруг значка у миникарты заполняется, а после цели каждый ответ даёт больше опыта.',function()
  local o={}
  for _,g in ipairs({{5,'Лёгкий','5 слов · ~3 мин'},{10,'Обычный','10 слов · ~6 мин'},{20,'Серьёзный','20 слов · ~12 мин'},{30,'Интенсив','30 слов · ~20 мин'}}) do
   o[#o+1]={g[2],g[3],function() db.goal=g[1]; L.updateGoalRing(); change() end,(db.goal or 10)==g[1],'goal'}
  end
  return o
 end},
 {'Где повторять','Отметь, что включить. Всё это есть и в настройках.',function()
  return {
   {'Мини-окно на экране','повторять на ходу',function() db.miniOn=not db.miniOn; if not db.miniOn then L.toggleMini(false) end end,db.miniOn,'pin'},
   {'Слова из заданий','3 слова из текста квеста',function() db.questWords=not (db.questWords~=false); change() end,db.questWords~=false,'quest'},
   {'Повторять в полёте','кнопка на грифоне',function() db.flightPrompt=(db.flightPrompt==false) and true or false end,db.flightPrompt~=false,'plane'},
   {'Снег зимой','15 декабря — 15 января',function() local on=(db.snow==nil and L.season()) or db.snow==true; db.snow=not on; L.applySnow() end,(db.snow==nil and L.season()) or db.snow==true,'sparkles'},
  }
 end},
 {'Готово!','Попробуй прямо сейчас: зажми %s и наведи на любое слово. S или «+» — добавить в словарь. За верные ответы — опыт и уровни, за 5-й уровень слова — «выучено».',function() return {} end},
}
function L.onbDraw()
 local st=STEPS[ob.i]
 ob.step:SetText('Шаг '..ob.i..' из 5')
 ob.title:SetText(st[1]); ob.text:SetText(st[2]:format(keyNames[db.key]))
 local opts=st[3]()
 local y=92+ob.text:GetStringHeight()+16
 if type(y)~='number' then y=140 end
 for i,b in ipairs(ob.opts) do
  local o=opts[i]
  b:SetShown(o~=nil)
  if o then
   b:ClearAllPoints(); b:SetPoint('TOPLEFT',24,-y); y=y+46
   b.label:SetText(o[1]); b.sub:SetText(o[2]); b.pick=o[3]
   L.iconize(b,o[4] and 'yes' or o[5]); setOn(b,o[4] and true or false)
  end
 end
 for i,t in ipairs(ob.dots) do local c=i==ob.i and C.accentText or (i<ob.i and C.good or {.28,.32,.42}); t:SetVertexColor(c[1],c[2],c[3]) end
 back:SetShown(ob.i>1)
 nextB.label:SetText(ob.i<5 and 'Дальше' or 'Начать'); L.iconize(nextB,ob.i<5 and 'next' or 'yes'); L.paint(nextB)
end
function L.onboarding()
 ob.i=1; skinPanel(ob); ob:Show(); L.onbDraw()
end
L.onbPanel=ob
end

refresh=function()
 skinPanel(book); skinPanel(card)
 book:SetHeight(pageID==2 and H-80 or H)
 if L.mini:IsShown() then L.skinMini(); L.refreshMini() end
 setOn(L.pinB,L.mini:IsShown())
 for _,b in ipairs(buttons) do paintButton(b) end
 for i,p in ipairs(pages) do p:SetShown(i==pageID); setOn(tabs[i],i==pageID) end
 local n=#db.words
 local due=dueCount()
 sub:SetText(L.headerLine(langs[sourceLang()],langs[db.target]))
 L.updateGoalRing(); L.updateGoalBar()
 setOn(tabs[2],pageID==2); tabs[2].label:SetText(due>0 and ('Практика ('..due..')') or 'Практика')
 tabs[3].label:SetText(#db.npcLog>0 and ('Диалоги ('..#db.npcLog..')') or 'Диалоги')
 L.drawList(n)
 L.frModes()
 local mode=practice.mode
 local au=practice.auto
 setOn(modeCards,mode=='cards' and not au); setOn(modeTest,mode=='test' and not au); setOn(modeType,mode=='type' and not au); setOn(modeGender,mode=='gender'); setOn(practice.modeVerbs,mode=='verbs')
 setOn(practice.modeAuto,au and true or false)
 L.bookModeLabel()
 for _,b in pairs(cardButtons) do b:SetShown(mode=='cards' and n>0) end
 cardButtons.prev:Hide(); cardButtons.next:Hide()
 for _,b in pairs(testButtons) do b:SetShown(false) end
 for k=1,4 do
  local b=testButtons[k]; b:ClearAllPoints()
  -- answers sit at the bottom, above the dots; the question is centred above them
  if mode=='gender' then b:SetPoint('TOPLEFT',20+(k-1)*((W-50)/2+10),-((H-80)-98)); b:SetSize((W-50)/2,40)
  else b:SetPoint('TOPLEFT',20,-((H-80)-90-(4-k)*38)); b:SetSize(W-40,32) end
 end
 qExample:SetText(''); qContext:SetText(''); qAnswer:SetText(''); practice.ipa:SetText('')
 stats:SetText('')
 if n>0 then
  local p=L.view(db.words[math.max(1,math.min(practice.cursor,n))])
  dirB.label:SetText(practice.reverse and (langs[p.to]..' → '..langs[p.from]) or (langs[p.from]..' → '..langs[p.to]))
 end
 dirB:SetShown(n>0 and mode~='gender' and mode~='verbs')
 -- the asked side, French article coloured by gender
 local function shown(p,which)
  local _,_,from,to,a,t=sides(p)
  if which=='ask' then return withArticle(a,from,true) end
  return withArticle(t,to,true)
 end
 if mode=='verbs' then
  local q=practice.question
  if not q or (not q.empty and not q.inf) then newQuestion(); q=practice.question end
  if not q.empty then
   qWord:SetText(q.answered and (q.pron..q.right) or (q.pron..'___'))
   if q.answered and db.ipa~='off' then practice.ipa:SetText(L.ipa_for(q.right,3) or '') end
   qInfo:SetText(q.inf..(q.ru~='' and (' — '..q.ru:lower()) or ''))
   for k=1,4 do
    local b=testButtons[k]; local text=q.options[k]
    b:SetShown(text~=nil); b.text=text; b.label:SetText(text or '')
    b.mark=nil
    if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
    paintButton(b)
   end
   if q.answered then qContext:SetText(L.verbGrammar(q.inf,3) or '') end
   testButtons.next:SetShown(q.answered~=nil)
  end
 elseif mode=='gender' then
  local q=practice.question
  if not q or (not q.empty and not q.word) then newQuestion(); q=practice.question end
  if q.empty then
   qWord:SetText('Нет французских слов'); qInfo:SetText('Сохрани французские существительные: переводи с французского или на него.')
  else
   local other=q.other or ''
   qWord:SetText(q.answered and withArticle(q.word,3,true) or ('... '..q.word))
   if db.ipa~='off' then practice.ipa:SetText(L.ipa_for(q.word,3) or '') end
   qInfo:SetText(other)
   for k=1,2 do
    local b=testButtons[k]; local text=q.options[k]
    b:SetShown(true); b.text=text; b.label:SetText(text)
    b.mark=nil
    if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
    paintButton(b)
   end
   if q.answered then qAnswer:SetText(grammar(q.word,3) or '') end
   testButtons.next:SetShown(q.answered~=nil)
  end
 elseif mode=='cloze' and n>0 then
  L.drawCloze()
 elseif n==0 then
  qWord:SetText('Словарь пуст'); qInfo:SetText('Зажми '..keyNames[db.key]..', наведи на слово и нажми S.')
 elseif mode=='cards' then
  practice.cursor=math.max(1,math.min(practice.cursor,n))
  local p=db.words[practice.cursor]
  qWord:SetText(shown(p,'ask'))
  if db.ipa~='off' then local _,_,from,to,a,t=sides(p); practice.ipa:SetText((from~=2 and L.ipa_for(a,from)) or (practice.shown and to~=2 and L.ipa_for(t,to)) or '') end
  local hardWord=(p.lapses or 0)>=4 and not practice.shown
  qInfo:SetText(hardWord and '|cffffbd40Трудное слово — вспомни по примеру|r' or '')
  qContext:SetText(practice.reverse and '' or contextLine(p))
  if hardWord and qContext:GetText()=='' then local src=L.usage(p); qContext:SetText(src or '') end
  if practice.shown then
   local _,_,from,to,a,t=sides(p)
   local more,here=L.otherMeanings(p,t)
   qAnswer:SetText(shown(p,'answer')..(here and here~=t and ('  |cff98a2b8·|r  '..here..' |cff6f7891(в твоём предложении)|r') or ''))
   qInfo:SetText(L.meaningLine(more,here,p))
   local g=grammar(t,to) or grammar(a,from)
   local src,tr,own=L.usage(p)
   if own then qContext:SetText('') end -- the same sentence comes below, now with its translation
   qExample:SetText((g and (g..'\n') or '')..(src and (src..'\n'..(tr or '')) or ''))
  end
  cardButtons.flip.label:SetText(practice.shown and 'Скрыть' or 'Показать перевод')
  L.iconize(cardButtons.flip,practice.shown and 'hide' or 'show',true); cardButtons.flip.tip=practice.shown and 'Скрыть перевод' or 'Показать перевод'
 else
  local q=practice.question
  if not q or not db.words[q.id] then newQuestion(); q=practice.question end
  if q and db.words[q.id] then
   local p=db.words[q.id]
   qWord:SetText(shown(p,'ask'))
  if db.ipa~='off' then local _,_,from,to,a,t=sides(p); practice.ipa:SetText((from~=2 and L.ipa_for(a,from)) or (practice.shown and to~=2 and L.ipa_for(t,to)) or '') end
   qInfo:SetText('')
   qContext:SetText(practice.reverse and '' or contextLine(p))
   if mode=='test' then
    for k=1,4 do
     local b=testButtons[k]; local text=q.options[k]
     b:SetShown(text~=nil); b.text=text; b.label:SetText(text or '')
     b.mark=nil
     if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
     paintButton(b)
    end
   else
    input:Show()
    if q.answered then
     if q.ok then qAnswer:SetText('|cff3ddc80Верно!|r  '..shown(p,'answer'))
     elseif q.noArticle then qAnswer:SetText('|cffffbd40Нужен артикль:|r '..shown(p,'answer'))
     else qAnswer:SetText('|cffff5c66Правильно:|r '..shown(p,'answer')) end
    end
   end
   testButtons.next:SetShown(q.answered~=nil)
  end
 end
 testButtons.next:Hide() -- typing: the round button in the field and Enter move on
 L.layoutPractice(mode,n)
 -- dialogues
 do
  local log=db.npcLog or {}
  L.layoutDialogs(log)
 end
 -- settings
 sourceB.label:SetText('С:  '..(db.source==0 and ('как в игре ('..langs[locale]..')') or langNames[db.source]))
 targetB.label:SetText('На:  '..langNames[db.target])
 keyB.label:SetText('Клавиша:  '..keyNames[db.key])
 sizeB.label:SetText('Размер:  '..db.scale..'%')
 pages[4].ipaB.label:SetText('Транскр.:  '..(({ru='русскими',en='латиницей',ipa='IPA',off='выкл.'})[db.ipa] or 'русскими'))
 pages[4].autoB.label:SetText('Автосохр.:  '..(({off='выкл.', ['3']='после 3×', ['1']='сразу'})[db.autoSave] or 'выкл.'))
 pages[4].goalB.label:SetText('Цель:  '..((db.goal or 10)>0 and ((db.goal or 10)..' в день') or 'выкл.'))
 pages[4].voiceB.label:SetText('Помнить:  '..math.floor((db.retention or .9)*100+.5)..'%')
 pages[4].voiceTest:SetShown(L.canSpeak())
 L.layoutToggles()
 for k,b in pairs(toggles) do
  local on=db[k]
  b.label:SetText(b.caption); b.label:SetTextColor(C.text[1],C.text[2],C.text[3])
  if on then b.track:color(C.accent[1],C.accent[2],C.accent[3],1) else b.track:color(.30,.29,.28,1) end
  b.knob:color(on and 1 or .78,on and 1 or .76,on and 1 or .74,1)
  b.knobFrame:ClearAllPoints(); b.knobFrame:SetPoint(on and 'RIGHT' or 'LEFT',on and -2 or 2,0)
 end
 local scale=db.scale/100
 book:SetScale(scale); card:SetScale(scale)
end
L.refresh=refresh
-- set every button label again: text first drawn before its font loaded comes back
function L.retext()
 for _,b in ipairs(buttons) do
  local fs=b.label; local t=fs and fs:GetText()
  if t and t~='' then fs:SetText(''); fs:SetText(t) end
 end
end
-- The book and the mini window show the same dictionary: an answer in one updates the other.
-- Run a moment later, after the window that graded has moved on by itself.
function L.syncWindows(i,fromMini)
 C_Timer.After(0,function()
  if fromMini then
   local q=practice.question
   if q and q.id==i and not q.answered then practice.question=nil; if practice.auto then L.autoNext() end end
   if practice.cursor==i and not practice.shown then practice.cursor=pickNext(i) or practice.cursor end
   if book:IsShown() then refresh() end
  elseif L.mini:IsShown() then
   local m=L.mini
   if m.cursor==i and not (m.q and m.q.answered) and not (m.tq and m.tq.answered) then m.cursor=pickNext(i); m.q=nil; m.tq=nil; m.shown=false end
   L.refreshMini()
  end
 end)
end
for _,b in ipairs(buttons) do own[b]=true end
for _,p in ipairs(pages) do own[p]=true end

-- Saving from the card: "+" with the mouse, S on the keyboard (or a key binding) --------
local function saveActive()
 if not active then return end
 local _,new=save(active)
 paintMark(true); L.showGreens()
 star.label:SetText('ok')
 hint:SetText(new and '|cff3ddc80Добавлено в словарь|r' or 'Уже в словаре')
 refresh()
end
star=button(card,0,0,30,24,'+',saveActive)
star.tip='Сохранить в словарь (или S)'
own[star]=true
function WordLens_SaveHovered() if card:IsShown() then saveActive() end end
BINDING_HEADER_WORDLENS='WordLens'
BINDING_NAME_WORDLENS_SAVE='Сохранить слово под курсором'
BINDING_NAME_WORDLENS_BOOK='Открыть словарь'
function WordLens_ToggleBook() if book:IsShown() then book:Hide() else open(1) end end
-- While the card is up (and out of combat) S saves; every other key goes on to the game.
local keysCatcher=CreateFrame('Frame',nil,UIParent)
keysCatcher:SetScript('OnKeyDown',function(self,key)
 if key=='ESCAPE' and L.locked then
  L.locked=false
  if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
  return
 end
 local mine=key=='S' and card:IsShown() and db.save
 if not InCombatLockdown() then self:SetPropagateKeyboardInput(not mine) end
 if mine then saveActive() end
end)
local function catchKeys(on)
 if InCombatLockdown() or keysCatcher.on==on then return end
 keysCatcher.on=on
 keysCatcher:EnableKeyboard(on)
 if on then keysCatcher:SetPropagateKeyboardInput(true) end
end

-- Finding the text under the cursor -------------------------------------------------
local explain
local ruler=UIParent:CreateFontString(nil,'OVERLAY')
ruler:SetFont(FONT,12,''); ruler:Hide()
local function width(s) ruler:SetText(s); return ruler:GetStringWidth() end
local function regionRect(region,scale)
 local left,top,bottom,w=region:GetLeft(),region:GetTop(),region:GetBottom(),region:GetWidth()
 local sw=region.GetStringWidth and math.min(w,region:GetStringWidth()) or w
 local align=region.GetJustifyH and region:GetJustifyH()
 local dx=align=='CENTER' and (w-sw)/2 or align=='RIGHT' and (w-sw) or 0
 return {(left+dx)*scale,top*scale,sw*scale,(top-bottom)*scale}
end
-- The sentence around position pos of text (for the context of a saved word).
local function sentence(text,pos)
 local s=1
 for i=pos,1,-1 do local c=text:sub(i,i); if c=='.' or c=='!' or c=='?' or c=='\n' then s=i+1 break end end
 local e=text:find('[%.!?\n]',pos) or #text
 local out=text:sub(s,e):gsub('^%s+',''):gsub('%s+$','')
 if #out>160 then out=out:sub(1,157)..'...' end
 return out
end
local FR_ARTICLES={le=1,la=1,les=1,un=1,une=1,des=1,du=1,au=1,aux=1}
-- Replace UTF-8 punctuation with equal-byte-length spaces so token byte offsets stay exact.
local function maskPunct(s)
 return (s
  :gsub('«','  '):gsub('»','  '):gsub('·','  '):gsub('°','  ')
  :gsub('…','   '):gsub('–','   '):gsub('—','   ')
  :gsub('“','   '):gsub('”','   '):gsub('•','   '))
end
local function trimTok(s,a,b)
 while a<b do
  local sub=s:sub(a,b-1)
  if sub:sub(1,1)=="'" or sub:sub(1,1)=='-' then a=a+1
  elseif sub:sub(1,3)=='’' then a=a+3
  elseif sub:sub(-1)=="'" or sub:sub(-1)=='-' then b=b-1
  elseif sub:sub(-3)=='’' then b=b-3
  else break end
 end
 return a,b
end
-- How the game laid out a font string: its lines (wrapped like the game does, spaces kept
-- exactly: spell texts put two spaces after a full stop), the line pitch and each line's words.
function L.textModel(region,text)
 local file,fontSize,flags=region:GetFont()
 if not file then return end
 if region.GetTextScale then fontSize=(fontSize or 12)*region:GetTextScale() end
 ruler:SetFont(file,fontSize or 12,flags or '')
 local left,right,top,bottom=region:GetLeft(),region:GetRight(),region:GetTop(),region:GetBottom()
 if not (left and right and top and bottom) then return end
 local w=region:GetWidth()
 if not w or w<=0 then w=right-left end
 -- the text block can be shorter than the region (quest panels): find where it really is
 local sh=region.GetStringHeight and region:GetStringHeight()
 if type(sh)=='number' and sh>0 and sh<(top-bottom)-1 then
  local jv=region.GetJustifyV and region:GetJustifyV()
  if jv=='MIDDLE' then top=top-((top-bottom)-sh)/2 elseif jv=='BOTTOM' then top=bottom+sh end
  bottom=top-sh
 end
 local canWrap=not (region.CanWordWrap and not region:CanWordWrap())
  and not (region.GetMaxLines and region:GetMaxLines()==1)
  and not (region.GetNumLines and region:GetNumLines()==1)
 local lines,starts={},{}
 local offset=1
 for paragraph in (text..'\n'):gmatch('(.-)\n') do
  local line,lineStart='',offset
  local pos=offset
  for spaceBefore,token in paragraph:gmatch('( *)([^ ]+)') do
   pos=pos+#spaceBefore
   local nextLine=line=='' and token or line..spaceBefore..token
   if canWrap and line~='' and width(nextLine)>w+2 then lines[#lines+1]=line; starts[#starts+1]=lineStart; line=token; lineStart=pos
   else if line=='' then lineStart=pos end; line=nextLine end
   pos=pos+#token
  end
  lines[#lines+1]=line; starts[#starts+1]=lineStart
  offset=offset+#paragraph+1
 end
 local spacing=region.GetSpacing and region:GetSpacing() or 0
 local m={lines=lines,starts=starts,top=top,left=left,w=w,spacing=spacing,font={file,fontSize or 12,flags or ''}}
 m.lineH=((top-bottom)+spacing)/#lines
 local align=region:GetJustifyH()
 function m.shift(i)
  local spare=w-width(lines[i])
  return align=='CENTER' and spare/2 or align=='RIGHT' and spare or 0
 end
 function m.toks(i)
  local line,toks=lines[i],{}
  for a,b in maskPunct(line):gmatch("()[%a\128-\255'-]+()") do
   a,b=trimTok(line,a,b)
   if a<b then toks[#toks+1]={a,b} end
  end
  return toks
 end
 return m
end
-- Saved words in the text under the mouse: green marks (1-3 word names too).
local greenCache={}
-- What each word of a text is to you (like LingQ's colours): 'learning' (in the dictionary),
-- 'known' (learned: level 5), 'frequent' (not saved, but you looked it up 3+ times).
L.statusVer=0
function L.savedSet(src)
 local n=#db.words
 if greenCache.n==n and greenCache.src==src and greenCache.v==L.statusVer and greenCache.last==(db.words[n] and db.words[n].row) then return greenCache.set end
 -- a word saved from English text is still yours when you read the French client, and back:
 -- the row has every language, so the text's language (game or chosen) is looked up
 local set={}
 for i,p in ipairs(db.words) do
  local v=split(p.row)
  local st=(p.box or 1)>=5 and 'known' or 'learning'
  for _,lang in ipairs({src,locale}) do
   if v[lang] and v[lang]~='' and lang~=db.target then set[fold(v[lang])]={st,i} end
  end
 end
 for k,c in pairs(db.seen or {}) do
  if c>=3 then local w=k:match('^%d+:%d+:(.+)$'); if w and not set[w] then set[w]={'frequent'} end end
 end
 greenCache={n=n,src=src,v=L.statusVer,last=db.words[n] and db.words[n].row,set=set}
 return set
end
-- an encounter: a saved word seen in a game text (once per text a session); shown on the card
local metSeen={}
function L.met(i,region)
 local w=db.words[i]; if not w then return end
 local t=region and region.GetText and region:GetText()
 local key=i..':'..tostring(t and #t or 0)..':'..tostring(t and t:sub(1,40) or '')
 if metSeen[key] then return end
 metSeen[key]=true
 w.met=(w.met or 0)+1
end
-- counts of a text for the card: words you learn, learned, often looked up
function L.textCounts(region)
 local rects=region and L.greenRects(region,region:GetEffectiveScale()) or {}
 local c={learning=0,known=0,frequent=0}
 for _,r in ipairs(rects) do c[r[5]]=(c[r[5]] or 0)+1 end
 return c
end
function L.greenRects(region,scale)
 if not region or not region.GetText or not region:IsVisible() then return end
 local raw=region:GetText()
 if not raw or (issecretvalue and issecretvalue(raw)) or #raw>3000 then return end
 local set=L.savedSet(sourceLang())
 if not next(set) then return end
 local text=plain(raw)
 if text:find('|',1,true) then return end
 local m=L.textModel(region,text)
 if not m then return end
 local out={}
 for i,line in ipairs(m.lines) do
  local toks=m.toks(i)
  local shift=m.shift(i)
  local lineTop=m.top-(i-1)*m.lineH
  local k=1
  while k<=#toks do
   local found
   for size=3,1,-1 do
    local last=k+size-1
    if toks[last] then
     local piece=line:sub(toks[k][1],toks[last][2]-1)
     local f=fold(piece)
     local hitWord=set[f]
     if not hitWord and size==1 then local st=stems(fold(piece),locale); if type(st)=='table' then for _,v in ipairs(st) do if set[fold(v)] then hitWord=set[fold(v)] break end end end end
     if hitWord then
      local a,b=toks[k][1],toks[last][2]
      local before,after=width(line:sub(1,a-1)),width(line:sub(1,b-1))
      out[#out+1]={(m.left+shift+before)*scale,lineTop*scale,(after-before)*scale,(m.lineH-m.spacing)*scale,hitWord[1],hitWord[2]}
      found=size break
     end
    end
   end
   k=k+(found or 1)
  end
 end
 return out
end
local under
local function tryUnder(region)
 local ok,r,l,rect,ctx=pcall(under,region)
 if ok then if r then L.hitRegion=region end; return r,l,rect,ctx end
end
under=function(region)
 if not region or not region.GetText or not region:IsVisible() then return end
 local x,y=GetCursorPosition()
 local scale=region:GetEffectiveScale()
 local left,right,top,bottom=region:GetLeft(),region:GetRight(),region:GetTop(),region:GetBottom()
 if not (left and right and top and bottom) then return end
 if y<bottom*scale or y>top*scale or x<left*scale or x>right*scale then return end
 local raw=region:GetText()
 if not raw or issecretvalue and issecretvalue(raw) then return end
 local row,lang=translate(raw)
 local whole=row and regionRect(region,scale)
 if not db.word or #raw>3000 then return row,lang,whole end
 local text=plain(raw)
 if text:find('|',1,true) or not text:find('[ \n/%-]') then return row,lang,whole end
 local m=L.textModel(region,text)
 if not m then return row,lang,whole end
 local lines,starts,lineH,spacing=m.lines,m.starts,m.lineH,m.spacing
 top=m.top
 local index=math.max(1,math.min(#lines,1+math.floor((top-y/scale)/lineH)))
 local line=lines[index]
 if not line then return row,lang,whole end
 local shift=m.shift(index)
 local dx=x/scale-left-shift
 local toks=m.toks(index)
 if region.GetFont then ruler:SetFont(m.font[1],m.font[2],m.font[3]) end
 local hit
 for i,t in ipairs(toks) do
  if dx>=width(line:sub(1,t[1]-1)) and dx<=width(line:sub(1,t[2]-1)) then hit=i break end
 end
 if not hit then return row,lang,whole end
 -- Longest phrase first: up to 5 words around the hovered one ("Points de vie",
 -- "Seal of the Crusader"), then the word itself.
 local src=sourceLang()
 for size=5,1,-1 do
  for first=hit-size+1,hit do
   local last=first+size-1
   if first>=1 and toks[last] then
    local a,b=toks[first][1],toks[last][2]
    local piece=line:sub(a,b-1)
    local r,l
    if size==1 then
     r,l=translate(piece)
     -- If a hyphenated compound (e.g. Shift-Click) isn't in the dictionary, try the hovered sub-word.
     if not r and piece:find('-',1,true) then
      for sa,sb in piece:gmatch("()[^-]+()") do
       local pa,pb=a+sa-1,a+sb-1
       if dx>=width(line:sub(1,pa-1)) and dx<=width(line:sub(1,pb-1)) then
        local pr,pl=translate(line:sub(pa,pb-1))
        if pr then r,l,a,b=pr,pl,pa,pb end
        break
       end
      end
     end
    else
     r=lookup(piece,src); l=r and src
     if not r and src==1 then r=englishPhrase(piece); l=r and 1 end
     if not r and src==3 then
      local rest=stripFrenchElision(piece)
      if rest then r=lookup(rest,3); l=r and 3 end
     end
     -- the game's own language as a fallback (an English client while learning French)
     if not r and locale~=src then
      r=lookup(piece,locale); l=r and locale
      if not r and locale==1 then r=englishPhrase(piece); l=r and 1 end
     end
    end
    if r and size==1 and l==3 and first>1 then
     -- "la forêt": the article is part of what is learned, so it is highlighted too
     local prev=fold(line:sub(toks[first-1][1],toks[first-1][2]-1))
     if FR_ARTICLES[prev] and not FR_ARTICLES[fold(piece)] and line:sub(toks[first-1][2],a-1):find('^ +$') then
      a=toks[first-1][1]
     end
    end
    if r then
     local before,after=width(line:sub(1,a-1)),width(line:sub(1,b-1))
     local lineTop=top-(index-1)*lineH
     return r,l,{(left+shift+before)*scale,lineTop*scale,(after-before)*scale,(lineH-spacing)*scale},sentence(text,starts[index]+a-1)
    end
   end
  end
 end
 return row,lang,whole
end
-- Tooltips the game uses for items, talents, spells, comparisons and chat links.
local TOOLTIPS={'GameTooltip','ItemRefTooltip','ShoppingTooltip1','ShoppingTooltip2','ItemRefShoppingTooltip1','ItemRefShoppingTooltip2'}
local function scanTooltip(name)
 local tip=_G[name]
 if not tip or not tip:IsShown() then return end
 for i=1,tip:NumLines() do
  for _,side in ipairs({'Left','Right'}) do
   local r,l,rect,ctx=tryUnder(_G[name..'Text'..side..i])
   if r then return r,l,rect,ctx end
  end
 end
end
-- Every visible text on screen (quest log, talents, Polestar, any addon), refreshed at most
-- once a second while the key is held. Frames that ignore the mouse are found this way too.
local STRATA={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
local texts,rank,textsAt={}, {}, -10
local function add(f)
 if not f.GetRegions or (f.GetNumRegions and f:GetNumRegions()==0) or (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
 -- faded out (a panel hidden until hover): nothing readable there
 if f.GetEffectiveAlpha and f:GetEffectiveAlpha()<.05 then return end
 local r
 for _,region in ipairs({f:GetRegions()}) do
  if region.GetObjectType and region:GetObjectType()=='FontString' and region:IsVisible() then
   r=r or (STRATA[f:GetFrameStrata()] or 3)*100000+f:GetFrameLevel()
   texts[#texts+1]=region; rank[region]=r
  end
 end
end
local function collect()
 wipe(texts); wipe(rank)
 local f=EnumerateFrames()
 while f do
  if not own[f] then pcall(add,f) end -- a frame that errors is skipped, never the whole search
  f=EnumerateFrames(f)
 end
 textsAt=GetTime()
end
local function scanScreen(again)
 if GetTime()-textsAt>1 then collect() end
 local x,y=GetCursorPosition()
 local hits={}
 for _,region in ipairs(texts) do
  local ok,s,l,r,b,t=pcall(function() return region:GetEffectiveScale(),region:GetLeft(),region:GetRight(),region:GetBottom(),region:GetTop() end)
  if ok and l and r and b and t and x>=l*s and x<=r*s and y>=b*s and y<=t*s then hits[#hits+1]=region end
 end
 -- topmost first; among equals the smallest text (the most specific)
 table.sort(hits,function(a,b)
  if rank[a]~=rank[b] then return rank[a]>rank[b] end
  return a:GetWidth()*a:GetHeight()<b:GetWidth()*b:GetHeight()
 end)
 for _,region in ipairs(hits) do
  local r,l,rect,ctx=tryUnder(region)
  if r then return r,l,rect,ctx end
 end
 -- a window that just opened is not in the list yet: look again (at most twice a second)
 if not again and GetTime()-textsAt>.5 then collect(); return scanScreen(true) end
end
-- Frozen tooltip ("pin") ------------------------------------------------------------
-- The game hides a spell or item tooltip as soon as the mouse leaves the icon. When the key
-- goes down over a tooltip, its text is copied into a WordLens panel at the same place, so
-- the mouse can move over its words. A click on a word saves it; right-click closes.
local pin=panel(220,80)
pin:SetFrameStrata('TOOLTIP'); pin:SetFrameLevel(5100); pin:EnableMouse(true)
own[pin]=true
local pinLines={}
do -- green marks on saved words in the text being read (pinned tooltip, or the hovered text)
 local gf=CreateFrame('Frame',nil,UIParent); gf:SetFrameStrata('TOOLTIP'); gf:SetFrameLevel(5150); gf:SetSize(1,1); gf:SetPoint('BOTTOMLEFT'); gf:EnableMouse(false)
 local pool={}
 function L.hideGreens() for i=1,#pool do pool[i]:Hide() end end
 function L.showGreens()
  if not db.highlight then return L.hideGreens() end
  local regions={}
  if pin:IsShown() then for _,fs in ipairs(pinLines) do if fs:IsShown() then regions[#regions+1]=fs end end
  elseif L.hitRegion then regions[1]=L.hitRegion end
  local s=UIParent:GetEffectiveScale()
  local n=0
  for _,region in ipairs(regions) do
   local ok,rects=pcall(L.greenRects,region,region:GetEffectiveScale())
   for _,r in ipairs(ok and rects or {}) do
    n=n+1
    local f=pool[n]
    if not f then
     f=CreateFrame('Frame',nil,gf); f:EnableMouse(false)
     f.fill=nineSlice(f,'FillSmall.tga',32,6,0,'BACKGROUND',0)
     f.line=f:CreateTexture(nil,'ARTWORK'); f.line:SetHeight(2); f.line:SetPoint('BOTTOMLEFT',2,0); f.line:SetPoint('BOTTOMRIGHT',-2,0)
     pool[n]=f
    end
    -- learning: a blue wash; learned: a thin green line; often looked up, not saved: a thin amber line
    local st=r[5]
    local c=(st=='known' and C.good) or (st=='frequent' and C.verb) or C.accent
    f.fill:color(c[1],c[2],c[3],st=='learning' and .20 or 0); f.line:SetColorTexture(c[1],c[2],c[3],st=='learning' and .9 or .75)
    f.line:SetHeight(st=='learning' and 2 or 1)
    if r[6] then L.met(r[6],region) end
    f:ClearAllPoints(); f:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',r[1]/s-2,r[2]/s+1); f:SetSize(r[3]/s+4,r[4]/s+3)
    local top=0
    for _,name in ipairs({'GameTooltip','ItemRefTooltip'}) do local t=_G[name]; if t and t:IsShown() then top=math.max(top,t:GetFrameLevel()) end end
    if pin:IsShown() then top=math.max(top,pin:GetFrameLevel()) end
    if gf:GetFrameLevel()<=top then gf:SetFrameLevel(top+10) end
    f:Show()
   end
  end
  for i=n+1,#pool do pool[i]:Hide() end
 end
end
local pinHint=fontString(pin,11,C.faint)
local function pinLine(i)
 local t=pinLines[i]
 if not t then t=fontString(pin,12); t:SetWordWrap(true); pinLines[i]=t end
 return t
end
local function plainLine(region)
 local t=region and region:IsShown() and region:GetText()
 if not t or t=='' or issecretvalue and issecretvalue(t) then return end
 return t
end
local function freeze(tip)
 local name=tip:GetName()
 local left,top,w=tip:GetLeft(),tip:GetTop(),tip:GetWidth()
 if not (name and left and top and w) then return end
 local pad=14
 w=math.max(w,240)
 local n,y=0,pad
 for i=1,tip:NumLines() do
  local lt,rt=plainLine(_G[name..'TextLeft'..i]),plainLine(_G[name..'TextRight'..i])
  if lt or rt then
   local h=0
   for side,text in pairs({Left=lt,Right=rt}) do
    if text then
     local src=_G[name..'Text'..side..i]
     local _,size=src:GetFont()
     n=n+1
     local fs=pinLine(n)
     fs:SetFont(i==1 and FONT_MEDIUM or FONT,math.max(12,math.floor((size or 12)+.5)),'')
     local r,g,b=src:GetTextColor(); fs:SetTextColor(r or 1,g or 1,b or 1)
     fs:ClearAllPoints()
     local both=lt and rt
     if side=='Left' then fs:SetPoint('TOPLEFT',pad,-y); fs:SetJustifyH('LEFT'); fs:SetWidth(both and (w-2*pad)*.62 or w-2*pad)
     else fs:SetPoint('TOPRIGHT',-pad,-y); fs:SetJustifyH('RIGHT'); fs:SetWidth((w-2*pad)*(lt and .38 or 1)) end
     fs:SetText(text); fs:Show()
     h=math.max(h,fs:GetStringHeight())
    end
   end
   y=y+h+(i==1 and 6 or 3)
  end
 end
 if n==0 then return end
 for i=n+1,#pinLines do pinLines[i]:Hide() end
 pinHint:ClearAllPoints(); pinHint:SetPoint('TOPLEFT',pad,-(y+6)); pinHint:SetWidth(w-2*pad)
 pinHint:SetText('Наведи на слово · клик или S — в словарь · ПКМ — закрыть')
 y=y+6+pinHint:GetStringHeight()+pad
 -- same place and scale as the tooltip it replaces
 local scale=tip:GetEffectiveScale()/UIParent:GetEffectiveScale()
 pin:SetScale(scale); pin:SetSize(w,y)
 pin:ClearAllPoints(); pin:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',left,top)
 pin:Show()
 tip:Hide()
 return true
end
pin:SetScript('OnMouseUp',function(_,mouse)
 if mouse=='RightButton' then pin:Hide(); L.locked=false elseif card:IsShown() then saveActive() end
end)
L.pin,L.freeze=pin,freeze
local function freezeTooltip()
 for _,name in ipairs({'ItemRefTooltip','GameTooltip','ShoppingTooltip1','ShoppingTooltip2'}) do
  local tip=_G[name]
  if tip and tip:IsShown() and tip:NumLines()>0 and freeze(tip) then return true end
 end
end

-- /wl debug: when nothing is found, say what text is under the mouse and why (once a second).
local explainedAt=0
explain=function()
 if GetTime()-explainedAt<1.2 then return end
 explainedAt=GetTime()
 local out=DEFAULT_CHAT_FRAME
 local foci=GetMouseFoci and GetMouseFoci()
 local f=type(foci)=='table' and foci[1] or GetMouseFocus and GetMouseFocus()
 local fname=f and (f.IsForbidden and f:IsForbidden() and 'защищённое окно игры' or (f.GetName and f:GetName()) or 'окно без имени') or 'мир'
 out:AddMessage('|cff94bcffWordLens debug:|r под курсором: '..tostring(fname))
 if GetTime()-textsAt>1 then collect() end
 local x,y=GetCursorPosition()
 local n=0
 for _,region in ipairs(texts) do
  local ok,sc,l,r,b,t=pcall(function() return region:GetEffectiveScale(),region:GetLeft(),region:GetRight(),region:GetBottom(),region:GetTop() end)
  if ok and l and x>=l*sc and x<=r*sc and y>=b*sc and y<=t*sc and n<4 then
   n=n+1
   local okText,text=pcall(region.GetText,region)
   local parent=region:GetParent()
   local pname=parent and parent.GetName and parent:GetName() or 'окно без имени'
   local why
   if not okText then why='текст не читается'
   elseif not text or text=='' then why='пусто'
   elseif issecretvalue and issecretvalue(text) then why='текст скрыт игрой'
   else why=plain(text):find('|',1,true) and 'необычная разметка' or 'нет в словаре' end
   out:AddMessage(string.format('  %s: "%s" — %s',pname,okText and tostring(text or ''):sub(1,50) or '?',why))
  end
 end
 if n==0 then out:AddMessage('  текста под курсором нет (или окно защищено игрой)') end
end
local function scan()
 if pin:IsShown() then
  for _,fs in ipairs(pinLines) do
   if fs:IsShown() then
    local r,l,rect,ctx=tryUnder(fs)
    if r then return r,l,rect,ctx end
   end
  end
  if pin:IsMouseOver() then return end -- over the pin, between words: nothing behind it
 end
 if book:IsShown() and pageID==3 and pages[3].rows then
  for _,fs in ipairs(pages[3].rows) do
   if fs:IsShown() then
    local r,l,rect,ctx=tryUnder(fs)
    if r then return r,l,rect,ctx end
   end
  end
 end
 for _,name in ipairs(TOOLTIPS) do
  local r,l,rect,ctx=scanTooltip(name)
  if r then return r,l,rect,ctx end
 end
 local foci=GetMouseFoci and GetMouseFoci()
 local f=type(foci)=='table' and foci[1] or GetMouseFocus and GetMouseFocus()
 if f and own[f] then return end
 local start=f
 for depth=1,3 do
  if not f or f==UIParent or f==WorldFrame then break end
  if f.GetRegions then
   for _,v in ipairs({f:GetRegions()}) do
    if v.IsObjectType and v:IsObjectType('FontString') then
     local r,l,rect,ctx=tryUnder(v)
     if r then return r,l,rect,ctx end
    end
   end
  end
  if depth==1 and f.GetText and not (f.IsObjectType and f:IsObjectType('EditBox')) then
   local r,l=translate(f:GetText())
   if r then
    local s=f:GetEffectiveScale()
    return r,l,{f:GetLeft()*s,f:GetTop()*s,f:GetWidth()*s,f:GetHeight()*s}
   end
  end
  f=f:GetParent()
 end
 if db.everywhere then
  local r,l,rect,ctx=scanScreen()
  if r then return r,l,rect,ctx end
 end
 -- Pointing at a mob or an object in the world: its name is the tooltip's first line.
 if (not start or start==WorldFrame) and GameTooltip:IsShown() and GameTooltipTextLeft1 then
  local r,l=translate(GameTooltipTextLeft1:GetText())
  if r then return r,l,regionRect(GameTooltipTextLeft1,GameTooltipTextLeft1:GetEffectiveScale()) end
 end
end
L.scan=scan
L.under=function(region) return tryUnder(region) end

do -- learning extras: cloze from game sentences, quest words, the daily goal, the voice
-- Cloze: a sentence from the game where you met the word, with the word left out
function L.autoMode(w)
 if not w then return 'cards' end
 local b=w.box or 1
 if (w.lapses or 0)>=4 then return 'test' end      -- a hard word: recognise it first
 if not w.S or b<=1 then return 'test' end           -- new: pick it out of four
 if b<=3 then return 'cards' end                     -- known a little: recall it
 if w.context and b>=4 and (w.right or 0)%2==1 then return 'cloze' end -- in its sentence
 return 'type'                                       -- nearly learned: write it yourself
end
function L.autoNext()
 local i=pickNext(practice.cursor) or (#db.words>0 and 1) or nil
 practice.question=nil; practice.shown=false
 if not i then practice.mode='cards' return end
 practice.cursor=i; practice.forceId=i
 practice.mode=L.autoMode(db.words[i])
end
function L.newClozeQuestion()
 local now,cands,due=time(),{},{}
 local last=practice.question and practice.question.id
 for i,w in ipairs(db.words) do
  local a=words(w)
  local c=w.context
  if a and c and #fold(c)>#fold(a)+3 then
   local s,e=fold(c):find(fold(a),1,true)
   if s then
    cands[#cands+1]={i,s,e}
    if (w.due or 0)<=now and i~=last then due[#due+1]=cands[#cands] end
   end
  end
 end
 if #cands==0 then practice.question={empty=true,cloze=true} return end
 local pool=#due>0 and due or cands
 if type(practice.forceId)=='number' then for _,c in ipairs(cands) do if c[1]==practice.forceId then pool={c} end end; practice.forceId=nil end
 local pick=pool[math.random(#pool)]
 for _=1,5 do if #pool==1 or pick[1]~=last then break end; pick=pool[math.random(#pool)] end
 local i,s,e=pick[1],pick[2],pick[3]
 local p=db.words[i]
 local c=p.context
 local right=c:sub(s,e)
 local upper=right:sub(1,1):match('%u')
 local function like(o) if upper then return (o:gsub('^%l',string.upper)) end return o end
 local opts,avoid={right},{[fold(right)]=true}
 local others={}
 for j,w in ipairs(db.words) do if j~=i and w.from==p.from then local a=words(w); if a and not a:find(' ') then others[#others+1]=a end end end
 for k=#others,2,-1 do local j=math.random(k); others[k],others[j]=others[j],others[k] end
 for _,o in ipairs(others) do if #opts>=4 then break end; if not avoid[fold(o)] then opts[#opts+1]=like(o); avoid[fold(o)]=true end end
 for _=1,10 do if #opts>=4 then break end; local o=randomWord(p.from,avoid); if o then opts[#opts+1]=like(o); avoid[fold(o)]=true end end
 for k=#opts,2,-1 do local j=math.random(k); opts[k],opts[j]=opts[j],opts[k] end
 local _,t=words(p)
 practice.question={id=i,options=opts,right=right,cloze=true,before=c:sub(1,s-1),after=c:sub(e+1),hint=t}
 practice.cursor=i
end
function L.drawCloze()
 local q=practice.question
 if not q or (not q.empty and not q.cloze) then newQuestion(); q=practice.question end
 qContext:SetFont(FONT,16,''); qContext:SetTextColor(C.text[1],C.text[2],C.text[3])
 if q.empty then
  qWord:SetText('Пока нет предложений')
  qInfo:SetText('Сохраняй слова из квестов и подсказок: здесь появятся предложения, где ты их встретил.')
  return
 end
 local gap=q.answered and ((q.ok and '|cff3ddc80' or '|cff3ddc80')..q.right..'|r') or '|cff336bff_______|r'
 qWord:SetText('')
 qContext:SetText(q.before..gap..q.after)
 qInfo:SetText(q.answered and (q.ok and 'Верно' or 'Это слово: '..q.right) or ('Вставь слово: «'..(q.hint or '')..'»'))
 for k=1,4 do
  local b=testButtons[k]; local text=q.options[k]
  b:SetShown(text~=nil); b.text=text; b.label:SetText(text or '')
  b.mark=nil
  if q.answered and text==q.right then b.mark=C.good elseif q.answered and text==q.answered then b.mark=C.bad end
  L.paint(b)
 end
end

-- Quest words: when a quest opens, three words worth learning from its text
local qw=panel(300,180); qw:SetFrameStrata('DIALOG'); own[qw]=true; qw:EnableMouse(true)
qw:SetMovable(true); qw:SetClampedToScreen(true); qw:RegisterForDrag('LeftButton')
qw:SetScript('OnDragStart',qw.StartMoving); qw:SetScript('OnDragStop',qw.StopMovingOrSizing)
qw.icon=qw:CreateTexture(nil,'OVERLAY'); qw.icon:SetSize(18,18); qw.icon:SetPoint('TOPLEFT',16,-16); qw.icon:SetTexture(MEDIA..'Icons\\quest.tga')
qw.icon:SetVertexColor(C.accentText[1],C.accentText[2],C.accentText[3])
qw.title=fontString(qw,14,C.text,nil,true); qw.title:SetPoint('TOPLEFT',42,-17); qw.title:SetText('Слова этого задания')
local qwClose=button(qw,300-38,12,26,26,'',function() qw:Hide() end); L.iconize(qwClose,'close',true)
qw.rows={}
for i=1,3 do
 local r=CreateFrame('Frame',nil,qw); r:SetPoint('TOPLEFT',14,-(46+(i-1)*38)); r:SetSize(272,34)
 r.word=fontString(r,14,C.text,nil,true); r.word:SetPoint('TOPLEFT',4,-2); r.word:SetWidth(220); r.word:SetWordWrap(false)
 r.tr=fontString(r,12,C.sub); r.tr:SetPoint('TOPLEFT',4,-19); r.tr:SetWidth(220); r.tr:SetWordWrap(false)
 r.add=button(r,0,0,30,30,'',function(self) if self.p then save(self.p); self.done=true; L.questWordsPaint() ; if book:IsShown() then refresh() end end end)
 r.add:ClearAllPoints(); r.add:SetPoint('RIGHT',0,0)
 qw.rows[i]=r
end
local qwAll=button(qw,14,46+3*38+4,272,32,'Добавить все',function()
 for _,r in ipairs(qw.rows) do if r.add.p and not r.add.done then save(r.add.p); r.add.done=true end end
 L.questWordsPaint(); if book:IsShown() then refresh() end
 C_Timer.After(.5,function() qw:Hide() end)
end)
qwAll.kind='good'; L.iconize(qwAll,'plus')
function L.rowSaved(row) for _,w in ipairs(db.words) do if w.row==row then return true end end end
function L.questWordsPaint()
 local left=0
 for _,r in ipairs(qw.rows) do
  if r:IsShown() then
   local done=r.add.done or (r.add.p and L.rowSaved(r.add.p.row))
   r.add.done=done; L.iconize(r.add,done and 'yes' or 'plus',true); r.add.kind=done and 'good' or nil; L.paint(r.add)
   r.word:SetTextColor((done and C.good or C.text)[1],(done and C.good or C.text)[2],(done and C.good or C.text)[3])
   if not done then left=left+1 end
  end
 end
 qwAll:SetShown(left>0)
end
-- the best words of a text: not saved yet, not the most basic ones, with a translation
function L.questWords(text)
 local src=sourceLang()
 local seen,list={},{}
 local plainText=plain(text or '')
 for a,b in maskPunct(plainText):gmatch("()[%a\128-\255'-]+()") do
  a,b=trimTok(plainText,a,b)
  local w=plainText:sub(a,b-1)
  local f=fold(w)
  if #f>=4 and not f:find("'") then
   local e=seen[f]
   if e then e.count=e.count+1
   elseif not (locale==1 and core[1][f]) then
    local row,l=translate(w)
    if row and (l==src or l==locale) and l~=db.target then
     local v=split(row)
     local p={row=row,from=l,to=db.target,context=sentence(plainText,a)}
     if v[db.target] and v[db.target]~='' and fold(v[db.target])~=f and not L.rowSaved(row) then
      e={word=w,p=p,count=1,len=#f}; seen[f]=e; list[#list+1]=e
     else seen[f]={count=1} end
    else seen[f]={count=1} end
   end
  end
 end
 table.sort(list,function(x,y) if x.count~=y.count then return x.count>y.count end return x.len>y.len end)
 local out={}
 for i=1,math.min(3,#list) do out[i]=list[i] end
 return out
end
function L.showQuestWords(text)
 if db.questWords==false then return end
 local pick=L.questWords(text)
 if #pick==0 then qw:Hide() return end
 for i,r in ipairs(qw.rows) do
  local e=pick[i]
  r:SetShown(e~=nil)
  if e then
   local a,t=words(e.p)
   r.word:SetText(withArticle(a,e.p.from,true) or a); r.tr:SetText(withArticle(t,e.p.to,true) or t)
   r.add.p=e.p; r.add.done=false; r.add.tip='Добавить в словарь'
  else r.add.p=nil end
 end
 qw:SetHeight(46+#pick*38+44)
 qwAll:ClearAllPoints(); qwAll:SetPoint('TOPLEFT',14,-(46+#pick*38+2))
 qw:ClearAllPoints()
 local qf=_G.QuestFrame
 if qf and qf:IsShown() then qw:SetPoint('TOPLEFT',qf,'TOPRIGHT',4,-40) else qw:SetPoint('RIGHT',UIParent,'RIGHT',-40,120) end
 skinPanel(qw); qw:Show(); L.questWordsPaint()
end
L.questPanel=qw
local qev=CreateFrame('Frame')
qev:RegisterEvent('QUEST_DETAIL'); qev:RegisterEvent('QUEST_FINISHED')
qev:SetScript('OnEvent',function(_,event)
 if not db then return end
 if event=='QUEST_DETAIL' then
  local text=(GetQuestText and GetQuestText() or '')..'\n'..(GetObjectiveText and GetObjectiveText() or '')
  local ok=pcall(L.showQuestWords,text)
  if not ok then qw:Hide() end
 elseif event=='QUEST_FINISHED' and qw:IsShown() then
  -- the quest window closed (taken or not): stay where we are, on our own, until closed
  local l,t=qw:GetLeft(),qw:GetTop()
  if l and t then qw:ClearAllPoints(); qw:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',l,t) end
 end
end)

-- The daily goal: a ring around the minimap button, a toast when it is reached
function L.goalProgress()
 local goal=db.goal or 10
 local s=db.stats
 local done=(s.day==today() and s.today) or 0
 return done,goal
end
function L.updateGoalRing()
 local btn=_G.WordLensMiniButton
 if not btn then return end
 if not btn.ring then
  btn.ring=btn:CreateTexture(nil,'OVERLAY'); btn.ring:SetSize(40,40); btn.ring:SetPoint('CENTER'); btn.ring:SetTexture(MEDIA..'GoalRing.tga')
 end
 local done,goal=L.goalProgress()
 if goal<=0 then btn.ring:Hide() return end
 local k=math.floor(math.min(1,done/goal)*15+.0001)
 local col,row=k%4,math.floor(k/4)
 btn.ring:SetTexCoord(col/4,(col+1)/4,row/4,(row+1)/4)
 local c=done>=goal and C.good or C.accentText
 btn.ring:SetVertexColor(c[1],c[2],c[3],1); btn.ring:Show()
end
-- dialogue cards fill the page from the top; a page ends where the next card would not fit
function L.layoutDialogs(log)
 local dlg=L.dlg
 if dlg.logN~=#log then dlg.logN=#log; dlg.starts={1}; dlg.page=1 end
 dlg.page=math.max(1,math.min(dlg.page or 1,#dlg.starts))
 dlg.info:SetText(#log==0 and 'Здесь появятся реплики NPC и тексты квестов.' or ('Наведи с '..keyNames[db.key]..' на слово, чтобы перевести'))
 dlg.clearB:SetShown(#log>0)
 local first=dlg.starts[dlg.page] or 1
 local y,bottom,k=134,H-64,0
 for i=1,8 do
  local item=log[first+i-1]
  local cf,fs,sp=dlg.cards[i],dlg.rows[i],dlg.speakers[i]
  local fits=false
  if item then
   sp:SetText(item.speaker or 'NPC'); fs:SetText(item.text or '')
   local h=fs:GetStringHeight(); if type(h)~='number' or h<1 then h=18 end
   local ch=27+h+12
   if y+ch<=bottom or i==1 then
    fits=true; cf:ClearAllPoints(); cf:SetPoint('TOPLEFT',20,-y); cf:SetHeight(math.min(ch,bottom-y)); y=y+ch+8; k=k+1
   end
  end
  cf:SetShown(fits); fs:SetShown(fits); sp:SetShown(fits)
  if not fits then for j=i+1,8 do dlg.cards[j]:Hide(); dlg.rows[j]:Hide(); dlg.speakers[j]:Hide() end break end
 end
 local nextFirst=first+k
 if nextFirst<=#log then dlg.starts[dlg.page+1]=nextFirst end
 dlg.pageText:SetText(#log>0 and (first..'–'..(first+k-1)..' из '..#log) or '')
 dlg.prevB:SetShown(dlg.page>1); dlg.nextB:SetShown(nextFirst<=#log)
end
function L.headerLine(from,to)
 local done,goal=L.goalProgress()
 local hi=done>=goal and goal>0 and '3ddc80' or 'cfe0ff'
 local g=goal>0 and ('|cff'..hi..done..' / '..goal..'|r сегодня') or ('|cffcfe0ff'..done..'|r сегодня')
 local parts={from..' → '..to,g}
 if (db.stats.streak or 0)>1 then parts[#parts+1]='серия '..db.stats.streak..' дн.' end
 parts[#parts+1]='ур. '..L.level()..', '..(db.xp or 0)..' XP'
 if #db.words>0 then parts[#parts+1]='выучено '..L.learnedCount()..' / '..#db.words end
 return table.concat(parts,'  ·  ')
end
function L.goalCheck()
 local done,goal=L.goalProgress()
 if goal>0 and done>=goal and db.goalDone~=today() then
  db.goalDone=today()
  L.toast.show('Цель на сегодня выполнена','Продолжай: до конца дня опыт +20%, после '..(2*goal)..' — +50%.','goal')
 elseif goal>0 and done>=2*goal and db.goal2Done~=today() then
  db.goal2Done=today()
  L.toast.show('Двойная цель!','Опыт за ответы сегодня +50%. Ты в ударе.','flame')
 end
 L.updateGoalRing()
end

-- The voice: the game's text-to-speech, if this client has it
local VOICE_HINTS={{'english','en-','en_','samantha','alex','daniel','karen','moira','david','zira','mark','fred','ava','zoe','evan','tom','allison','susan','serena','jamie','oliver','kate','nathan','joelle','noelle'},
 {'russian','ru-','ru_','milena','yuri','irina','pavel','katya'},{'french','fr-','fr_','thomas','amélie','amelie','audrey','aurélie','aurelie','hortense','paul','marie'}}
function L.canSpeak()
 if not (C_VoiceChat and C_VoiceChat.SpeakText and C_VoiceChat.GetTtsVoices) then return false end
 local ok,v=pcall(C_VoiceChat.GetTtsVoices)
 return ok and type(v)=='table' and #v>0
end
function L.speak(text,lang)
 if not text or text=='' or not L.canSpeak() then return end
 text=text:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
 local voices=C_VoiceChat.GetTtsVoices()
 -- the player's own voice choice (Options) unless a voice for the language is found
 local own=C_TTSSettings and C_TTSSettings.GetVoiceOptionID and select(2,pcall(C_TTSSettings.GetVoiceOptionID,0))
 -- the best voice for the language: a Premium or Enhanced (neural) one if installed,
 -- else any voice for the language, else the player's own choice in the game's options
 local best,bestScore
 for _,v in ipairs(voices) do
  local name=fold(v.name or '')
  local score=(v.voiceID==own) and 1 or 0
  for _,h in ipairs(VOICE_HINTS[lang] or {}) do if name:find(h,1,true) then score=score+10 break end end
  if name:find('premium',1,true) then score=score+5 elseif name:find('enhanced',1,true) or name:find('natural',1,true) or name:find('neural',1,true) then score=score+3 end
  if not best or score>bestScore then best,bestScore=v,score end
 end
 local voice=best or voices[1]
 -- current clients: SpeakText(voiceID, text, rate, volume [, overlap])
 if type(TextToSpeech_Speak)=='function' then pcall(TextToSpeech_Speak,text,voice) return end
 pcall(C_VoiceChat.SpeakText,voice.voiceID,text,0,100)
end
-- the speaker on the practice page: says the asked word (or the whole sentence in the cloze)
local speakB=button(practice,20,146,32,24,'',function()
 local q=practice.question
 if practice.mode=='cloze' and q and q.cloze and not q.empty then
  L.speak(q.before..q.right..q.after,db.words[q.id] and db.words[q.id].from)
 elseif practice.mode=='verbs' and q and q.right then L.speak((q.pron or '')..q.right,3)
 else
  local i=(practice.mode=='cards') and practice.cursor or (q and q.id)
  local p=i and db.words[i]
  if p then local _,_,from,_,a=sides(p); L.speak(a,from) end
 end
end)
L.iconize(speakB,'speak',true); speakB.tip='Произнести'
practice.speakB=speakB
end

-- Card layout -----------------------------------------------------------------------
local function layout()
 local p=active
 local v=split(p.row)
 local pad=14
 original:SetShown(db.original); star:SetShown(db.save)
 local baseText=withArticle(v[p.from],p.from,true)
 local srcWord=p.rawWord
 local origLine
 if srcWord and srcWord~='' and fold(srcWord)~=fold(v[p.from]) then
  origLine=langs[p.from]..'  '..srcWord..'  |cff98a2b8← '..baseText..'|r'
 else
  local lem=not v[p.from]:find(' ',1,true) and lemmaOf(v[p.from],p.from)
  if lem and lem~=fold(v[p.from]) then
   origLine=langs[p.from]..'  '..baseText..'  |cff98a2b8← '..lem..'|r'
  else
   origLine=langs[p.from]..'  '..baseText
  end
 end
 original:SetText(origLine)
 result:SetText(withArticle(v[p.to],p.to,true))
 local ph=db.ipa~='off' and (p.from==2 and transcription(v[p.to],p.to) or transcription(v[p.from],p.from)) or nil
 phonetic:SetText(ph or ''); phonetic:SetShown(ph~=nil)
 local g=grammar(v[p.to],p.to) or grammar(v[p.from],p.from)
 if v[4]=='~' then g=(g and (g..'\n') or '')..'|cff6f7891≈ перевод по текстам игры|r' end
 gram:SetText(g or ''); gram:SetShown(g~=nil)
 local more,here={},nil
 if db.variants and L.otherMeanings then more,here=L.otherMeanings(p,v[p.to]) end
 local mline=L.meaningLine and L.meaningLine(more,here,p) or ''
 alt:SetText(mline)
 alt:SetShown(mline~='')
 -- the text under the mouse uses another meaning: say it right under the main one
 if here and here~=v[p.to] then result:SetText(withArticle(v[p.to],p.to,true)..'  |cff98a2b8·|r  |cff94bcff'..here..'|r |cff6f7891(здесь)|r') end
 local ex=db.examples and examples(p) or {}
 exTitle:SetShown(#ex>0)
 for i,t in ipairs(exLines) do
  local e=ex[i]
  t:SetShown(e~=nil)
  if e then t:SetText('|cffeef1f8'..e[1]..'|r  |cffa8b0c4'..e[2]..'|r') end
 end
 hint:SetShown(db.save)
 local i=saved(p)
 local seenN=db.seen and db.seen[p.from..':'..p.to..':'..fold(v[p.from])] or 0
 local seenTag=seenN>=2 and (' · смотрел '..seenN..'×') or ''
 local w=i and db.words[i]
 local metTag=w and (w.met or 0)>=2 and (' · встречал в игре '..w.met..'×') or ''
 if w then hint:SetText('В словаре · уровень '..(w.box or 1)..metTag)
 elseif seenN>=3 then hint:SetText('|cffffbd40Часто встречаешь ('..seenN..'×) — S, чтобы учить|r')
 else hint:SetText('S или "+" — в словарь'..seenTag) end
 local cw=math.min(340,math.max(210,result:GetStringWidth()+2*pad+(db.save and 34 or 0),db.original and original:GetStringWidth()+2*pad+34 or 0,ph and phonetic:GetStringWidth()+2*pad+34 or 0))
 for _,t in ipairs(exLines) do if t:IsShown() then cw=math.max(cw,math.min(340,t:GetStringWidth()+2*pad)) end end
 card:SetWidth(cw)
 local y=10
 local function place(t,gap)
  if not t:IsShown() then return end
  t:ClearAllPoints(); t:SetPoint('TOPLEFT',pad,-y); t:SetWidth(cw-2*pad-((t==original or t==result) and db.save and 30 or 0))
  y=y+t:GetStringHeight()+(gap or 4)
 end
 place(original,ph and p.from~=2 and 2 or 3)
 if p.from~=2 then place(phonetic,3) end
 place(result,ph and p.from==2 and 2 or 4)
 if p.from==2 then place(phonetic,4) end
 place(gram,4); place(alt,6)
 if exTitle:IsShown() then y=y+2; place(exTitle,2); for _,t in ipairs(exLines) do place(t,3) end end
 place(hint,0)
 card:SetHeight(y+10)
 star:ClearAllPoints(); star:SetPoint('TOPRIGHT',-8,-8)
 star.label:SetText(i and 'ok' or '+')
end

local elapsed,untilTime,shownAt=0,0,0
local held=false
local function update(_,dt)
 local down=keys[db.key]()
 local on=down
 if db.toggleKey then
  if down and not L.keyDown then L.locked=not L.locked end
  L.keyDown=down
  on=L.locked
 else
  L.locked=false; L.keyDown=down
 end
 if not on then
  if held then held=false; catchKeys(false); pin:Hide() end
  if card:IsShown() then card:Hide() end
  if mark:IsShown() then mark:Hide() end
  L.hideGreens(); L.hitRegion=nil
  elapsed=.1
  return
 end
 if not held then
  held=true; textsAt=-10 -- a fresh look at the screen on every press
  if db.pin then freezeTooltip() end
  elapsed=.1 -- answer in the same frame as the key press, not a tick later
 else
  elapsed=elapsed+dt
 end
 if elapsed<.1 then return end
 elapsed=0
 -- On the card (to press "+") the card stays as it is.
 if card:IsShown() and card:IsMouseOver() then untilTime=GetTime()+.6 return end
 local ok,row,from,rect,ctx=pcall(scan)
 if not ok or not row then
  if db.debug then explain() end
  -- With a pinned tooltip the last word stays until another word is under the mouse,
  -- so the mouse can travel to "+" or click without losing it.
  if pin:IsShown() then L.showGreens() end
  if pin:IsShown() and card:IsShown() then return end
  if GetTime()>untilTime then card:Hide(); mark:Hide(); L.hideGreens(); catchKeys(false) end
  return
 end
 untilTime=GetTime()+.38
 local rv=split(row)
 local fv=(from==3 or db.target==3) and french(rv[3])
 mark.gender=(fv and fv.gender) or ((L.isVerb(rv[from],from) or L.isVerb(rv[db.target],db.target)) and 'v') or nil
 -- a word already in the dictionary is lit green
 paintMark(saved({row=row,from=from,to=db.target})~=nil,mark.gender)
 showMark(rect)
 L.showGreens()
 catchKeys(db.save)
 if card:IsShown() and active and active.row==row and active.from==from and active.to==db.target then
  -- seen for a moment: goes to "recent"
  if not active.noted and GetTime()-shownAt>.6 then active.noted=true; remember(active) end
  return
 end
 active={row=row,from=from,to=db.target,context=ctx,rawWord=L.lastWord}
 shownAt=GetTime()
 layout()
 card:ClearAllPoints()
 if pin:IsShown() then
  -- beside the pinned tooltip (right, or left near the screen edge): never over its words
  local ps,cs=pin:GetEffectiveScale(),card:GetEffectiveScale()
  local right=(pin:GetRight() or 0)*ps
  if right+card:GetWidth()*cs+12<UIParent:GetWidth()*UIParent:GetEffectiveScale() then card:SetPoint('TOPLEFT',pin,'TOPRIGHT',8,0)
  else card:SetPoint('TOPRIGHT',pin,'TOPLEFT',-8,0) end
 else
  local x,y=GetCursorPosition()
  local s=UIParent:GetEffectiveScale()*db.scale/100
  card:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',x/s-card:GetWidth()+26,y/s+16)
 end
 card:Show()
 -- text is measured again once drawn (the first measure can come before the font is ready)
 C_Timer.After(0,function() if card:IsShown() and active then layout() end end)
end
L.update=update

-- Start -------------------------------------------------------------------------------
local function logNpc(speaker,text)
 if not db or type(text)~='string' or (issecretvalue and issecretvalue(text)) then return end
 text=plain(text):gsub('[ \t\r\n]+',' '):match('^ *(.-) *$')
 if text=='' then return end
 speaker=(type(speaker)=='string' and not (issecretvalue and issecretvalue(speaker)) and speaker~='') and speaker or 'NPC'
 local top=db.npcLog[1]
 if top and top.text==text and top.speaker==speaker then return end
 table.insert(db.npcLog,1,{speaker=speaker,text=text})
 while #db.npcLog>25 do table.remove(db.npcLog) end
 if book:IsShown() and pageID==3 then refresh() end
end
L.logNpc=logNpc
local events=CreateFrame('Frame')
-- Merge one character's old data into the account: the same word (row, from, to) keeps the
-- better progress; recent words, look counts, XP and achievements add up; settings come from the
-- first character that is merged.
function L.mergeCharacter(acc,ch)
 acc.words=acc.words or {}
 local firstChar=not acc.mergedAny
 local index={}
 for i,w in ipairs(acc.words) do index[(w.from or 0)..':'..(w.to or 0)..':'..(w.row or '')]=i end
 for _,w in ipairs(ch.words or {}) do
  local k=(w.from or 0)..':'..(w.to or 0)..':'..(w.row or '')
  local i=index[k]
  if not i then acc.words[#acc.words+1]=w; index[k]=#acc.words
  else
   local a=acc.words[i]
   if (w.ivl or 0)>(a.ivl or 0) or (w.box or 1)>(a.box or 1) then a.box,a.ivl,a.ease,a.due=w.box,w.ivl,w.ease,w.due end
   a.right=(a.right or 0)+(w.right or 0); a.wrong=(a.wrong or 0)+(w.wrong or 0)
   a.context=a.context or w.context; a.learned=a.learned or w.learned
   if (w.seen or '')>(a.seen or '') then a.seen=w.seen end
  end
 end
 acc.recent=acc.recent or {}
 local have={}
 for _,r in ipairs(acc.recent) do have[(r.from or 0)..':'..(r.to or 0)..':'..(r.row or '')]=true end
 for _,r in ipairs(ch.recent or {}) do local k=(r.from or 0)..':'..(r.to or 0)..':'..(r.row or ''); if not have[k] then acc.recent[#acc.recent+1]=r; have[k]=true end end
 acc.seen=acc.seen or {}
 for k,v in pairs(ch.seen or {}) do acc.seen[k]=(acc.seen[k] or 0)+v end
 acc.xp=(acc.xp or 0)+(ch.xp or 0)
 acc.achievements=acc.achievements or {}
 for k,v in pairs(ch.achievements or {}) do acc.achievements[k]=acc.achievements[k] or v end
 local st,cs=acc.stats or {},ch.stats or {}
 st.streak=math.max(st.streak or 0,cs.streak or 0)
 if cs.day and (not st.day or cs.day>st.day) then st.day=cs.day; st.today=math.max(st.today or 0,cs.today or 0) end
 acc.stats=st
 if firstChar then
  for k,v in pairs(ch) do
   if acc[k]==nil and k~='words' and k~='recent' and k~='seen' and k~='stats' and k~='xp' and k~='achievements' then acc[k]=v end
  end
  for _,k in ipairs({'source','target','key','toggleKey','goal','scale','ipa','autoSave','miniOn','miniPos','miniMode','miniW','miniH','onboarded'}) do
   if ch[k]~=nil then acc[k]=ch[k] end
  end
 end
 acc.mergedAny=true
end
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('CHAT_MSG_MONSTER_SAY')
events:RegisterEvent('CHAT_MSG_MONSTER_YELL')
events:RegisterEvent('CHAT_MSG_MONSTER_WHISPER')
events:RegisterEvent('CHAT_MSG_MONSTER_EMOTE')
events:RegisterEvent('QUEST_DETAIL')
events:RegisterEvent('QUEST_PROGRESS')
events:RegisterEvent('QUEST_COMPLETE')
events:SetScript('OnEvent',function(_,ev,a1,a2)
 if ev~='PLAYER_LOGIN' then
  if ev=='QUEST_DETAIL' then pcall(function() logNpc(GetTitleText(),GetQuestText()) end)
  elseif ev=='QUEST_PROGRESS' then pcall(function() logNpc(GetTitleText(),GetProgressText()) end)
  elseif ev=='QUEST_COMPLETE' then pcall(function() logNpc(GetTitleText(),GetRewardText()) end)
  else logNpc(a2,a1) end
  return
 end
 -- One dictionary for the whole account: every character sees the same words, progress, XP and
 -- settings (WordLensAccountDB). Each character's old per-character data is merged in once.
 WordLensAccountDB=WordLensAccountDB or {source=0,target=locale==2 and 1 or 2,key=1,words={}}
 db=WordLensAccountDB
 if WordLensDB and not WordLensDB.mergedIntoAccount then
  pcall(L.mergeCharacter,db,WordLensDB)
  WordLensDB={mergedIntoAccount=true,backup=WordLensDB} -- the old copy stays, just in case
 end
 db.words=db.words or {}
 db.recent=db.recent or {}
 db.stats=db.stats or {}
 db.genderSRS=db.genderSRS or {}
 db.verbSRS=db.verbSRS or {}
 db.seen=db.seen or {}
 db.npcLog=db.npcLog or {}
 db.scale=({[85]=85,[100]=100,[115]=115,[130]=130})[db.scale] or 100
 if db.ipa==nil or db.ipa==true then db.ipa='ru' elseif db.ipa==false then db.ipa='off' end
 if db.autoSave==nil then db.autoSave='off' end
 if db.toggleKey==nil then db.toggleKey=false end
 for _,k in ipairs({'original','genderHint','verbInfo','variants','save','word','highlight','examples','everywhere','pin','questWords'}) do if db[k]==nil then db[k]=true end end
 for _,w in ipairs(db.words) do w.box=w.box or 1; w.right=w.right or 0; w.wrong=w.wrong or 0; w.due=w.due or 0 end
 L.db=db
 local mini=CreateFrame('Button','WordLensMiniButton',Minimap)
 mini:SetSize(30,30)
 mini:SetFrameLevel(Minimap:GetFrameLevel()+12)
 mini:SetNormalTexture(MEDIA..'LogoRound.tga')
 mini:SetHighlightTexture(MEDIA..'Ring.tga')
 mini:GetHighlightTexture():SetVertexColor(1,1,1,.5)
 mini:RegisterForClicks('LeftButtonUp','RightButtonUp')
 own[mini]=true
 local function place()
  local a=db.angle or -.78
  local radius=Minimap:GetWidth()/2+5
  mini:ClearAllPoints()
  mini:SetPoint('CENTER',Minimap,'CENTER',math.cos(a)*radius,math.sin(a)*radius)
 end
 place()
 mini:RegisterForDrag('LeftButton')
 mini:SetScript('OnDragStart',function()
  mini:SetScript('OnUpdate',function()
   local x,y=GetCursorPosition()
   local cx,cy=Minimap:GetCenter()
   local scale=Minimap:GetEffectiveScale()
   db.angle=math.atan2(y/scale-cy,x/scale-cx)
   place()
  end)
 end)
 mini:SetScript('OnDragStop',function() mini:SetScript('OnUpdate',nil) end)
 mini:SetScript('OnClick',function(_,mouse)
  GameTooltip:Hide()
  local page=mouse=='RightButton' and 4 or (dueCount()>0 and 2 or 1)
  if book:IsShown() then book:Hide() else open(page) end
 end)
 mini:SetScript('OnEnter',function(b)
  GameTooltip:SetOwner(b,'ANCHOR_LEFT')
  GameTooltip:AddLine('WordLens')
  local due=dueCount()
  if due>0 then GameTooltip:AddLine('К повторению: '..due,.75,.71,1) end
  GameTooltip:AddLine('Зажми '..keyNames[db.key]..' и наведи на текст, S — сохранить',.8,.85,.95)
  GameTooltip:AddLine('ЛКМ — словарь, ПКМ — настройки, /wl mini — мини-окно',.8,.85,.95)
  GameTooltip:Show()
 end)
 mini:SetScript('OnLeave',function() GameTooltip:Hide() end)
 change()
 SLASH_WORDLENS1='/wl'
 SLASH_WORDLENS2='/wordlens'
 SlashCmdList.WORDLENS=function(msg)
  msg=(msg or ''):lower()
  if msg=='test' then practice.mode='test'; practice.question=nil; open(2)
  elseif msg=='type' then practice.mode='type'; practice.question=nil; open(2)
  elseif msg=='fr' or msg=='gender' then practice.mode='gender'; practice.question=nil; open(2)
  elseif msg=='mini' then L.toggleMini()
  elseif msg=='snow' then L.toggleSnow()
  elseif msg=='setup' then L.onboarding()
  elseif msg=='debug' then
   db.debug=not db.debug
   DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r отладка '..(db.debug and 'включена: держи '..keyNames[db.key]..' над текстом, который не переводится' or 'выключена'))
  elseif book:IsShown() then book:Hide() else open(1) end
 end
 events:SetScript('OnUpdate',update)
 if db.miniOn then L.toggleMini(true) end
 L.applySnow()
 if not db.onboarded then C_Timer.After(2,function() if not db.onboarded then L.onboarding() end end) end
 -- a gentle reminder once per session
 local due=dueCount()
 if due>0 then DEFAULT_CHAT_FRAME:AddMessage('|cff94bcffWordLens:|r к повторению '..due..' сл. — /wl или книга у миникарты.') end
end)
L.open=function(i) open(i) end
L.book,L.card,L.practice,L.newQuestion,L.answer,L.save,L.grade=book,card,practice,newQuestion,answer,save,grade
