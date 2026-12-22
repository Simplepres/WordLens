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
-- For showing: a capital first letter (after colour codes), and SHOUTED labels made ordinary.
-- One look for every answer, so the letter case never gives the right one away.
local raise={}
for up,low in pairs(accents) do raise[low]=up end
function L.cap(s)
 if type(s)~='string' or s=='' then return s end
 local codes,rest=s:match('^(|c%x%x%x%x%x%x%x%x)(.*)$')
 if not codes then codes,rest='',s end
 if not rest:find('|',1,true) and #rest>8 and fold(rest)~=rest and not (rest:find('%l') or rest:gsub('[\194-\223][\128-\191]',function(ch) return raise[ch] and 'a' or '' end):find('%l')) then rest=fold(rest) end
 local first=rest:match('^[\194-\223][\128-\191]')
 if first then rest=(raise[first] or first)..rest:sub(3) else rest=rest:gsub('^%l',string.upper) end
 return codes..rest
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
note	записка, заметка	note
far	далеко, дальний	loin
left	слева; покинул, оставил	gauche
thunder	гром	tonnerre
full	полный	plein
stay	оставаться	rester
fish	рыба	poisson
clear	ясный; очистить	clair
plague	чума	peste
top	верх, вершина	sommet
destroyed	уничтоженный	détruit
filled	наполненный	rempli
crystal	кристалл	cristal
finest	лучший, отборный	le meilleur
low	низкий	bas
train	обучать, тренироваться	entraîner
none	никто, ничего, нет	aucun
poor	бедный; плохой	pauvre
practice	практика	pratique
trained	обученный	entraîné
everyone	все	tout le monde
precious	драгоценный	précieux
blacksmith	кузнец	forgeron
grow	расти	grandir
growing	растущий	grandissant
deadly	смертельный	mortel
hidden	скрытый	caché
me	мне, меня; я	moi
new	новый	nouveau
long	длинный, долгий	long
send	отправить	envoyer
man	человек, мужчина	homme
bad	плохой	mauvais
defeated	побеждённый	vaincu
high	высокий	haut
lady	госпожа, леди	dame
enter	войти	entrer
finished	законченный	terminé
short	короткий	court
ogre	огр	ogre
bottom	дно	fond
entrance	вход	entrée
details	подробности	détails
]])

-- English core (English.lua): the most frequent words of the game's English texts, contractions
-- and phrasal verbs. Checked first for English text, because in Lexicon.lua many of these
-- words are UI labels ("More" = «Подробностей», "Your" = «Ваш питомец»).
local core=loadDict(L.englishCore or '')
L.englishCore=nil

-- Extended vocabulary (checked after Lexicon.lua, before statistical L.auto):
-- multi-word French/UI expressions, menu terms, everyday verbs, adjectives, and short function words.
local extra=loadDict([[
must	нужно	faut
more	больше	davantage
from now on	отныне	désormais
serve	служить	servir
such	подобный	pareil
surroundings	окрестности	alentours
haunt	преследовать	hanter
blinded	ослеплённый	aveuglé
make, do	сделать	faire
be able	смочь	pouvoir
get	добыть	obtenir
set out	отправиться	partir
become	стать	devenir
learn	научиться	apprendre
rescue	спасти	sauver
carry	отнести	porter
meet	встретиться	se rencontrer
protect	защитить	protéger
give back	отдать	rendre
free	освободить	libérer
solve	разгадать	résoudre
awaken	пробудить	réveiller
leader	предводитель	chef
extremely	крайне	extrêmement
interest	заинтересовать	intéresser
ask	попросить	demander
turn into	превратить	transformer
subdue	подчинить	soumettre
potent	сильный, могучий	puissant
encampment	лагерь	campement
undeath	нежизнь	non-mort
sepulcher	гробница	sépulcre
leatherworker	кожевник	travailleur du cuir
scryer	провидец	devin
highlord	верховный лорд	généralissime
slaughterhouse	бойня	abattoir
ran	бежал	courut
foe	враг	ennemi
so that	чтобы	afin
decide	решить	décider
packmaster	караванщик	fourrier
owlbeast	совух	chouettard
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
 local key=fold(field(pair.row,pair.from))
 local ids=list and (list[key] or list[pair.source and fold(pair.source) or key] or list[lemmaOf(key,pair.from) or key])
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

-- What the other files use ------------------------------------------------------------
L.lang={langs=langs,langNames=langNames,locale=locale,keys=keys,keyNames=keyNames,FONT=FONT,FONT_MEDIUM=FONT_MEDIUM,FONT_IPA=FONT_IPA,
 upper=upper,fold=fold,split=split,field=field,plain=plain,basic=basic,core=core,extra=extra,
 lookup=lookup,stems=stems,englishPhrase=englishPhrase,lemmaOf=lemmaOf,sourceLang=sourceLang,stripFrenchElision=stripFrenchElision,translate=translate,variants=variants,
 examples=examples,french=french,withArticle=withArticle,grammar=grammar,transcription=transcription}
function L.lang.bind(saved) db=saved end -- the saved variables, known after login
