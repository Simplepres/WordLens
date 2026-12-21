-- English core vocabulary for learners: the most frequent words of the game's English texts,
-- contractions and phrasal verbs, with Russian and French. Checked before Lexicon.lua when
-- the text is English, because there many of these words are UI labels ("More" =
-- «Подробностей», "Away" = «Отсутствует», "Your" = «Ваш питомец»).
-- Format: English<TAB>Russian<TAB>French, one sense group per line.
local _,L=...
L.englishCore=[[
the	(определённый артикль)	le, la, les
a	(неопределённый артикль)	un, une
an	(неопределённый артикль)	un, une
you	ты, вы	tu, vous
your	твой, ваш	ton, votre
yours	твой, ваш	le tien, le vôtre
yourself	себя, сам	toi-même, vous-même
i	я	je
me	меня, мне	me, moi
my	мой	mon, ma
mine	мой; шахта	le mien; mine
we	мы	nous
us	нас, нам	nous
our	наш	notre
he	он	il
him	его, ему	le, lui
his	его	son, sa
she	она	elle
her	её, ей	la, lui, son
it	оно, это	il, elle, ce
its	его, её (о предмете)	son, sa
they	они	ils, elles
them	их, им	les, leur
their	их	leur
this	этот, это	ce, cette
that	тот, что, который	ce, que, qui
these	эти	ces
those	те	ces
there	там; есть	là; il y a
here	здесь, сюда	ici
what	что, какой	quoi, que
who	кто, который	qui
whom	кого, кому	qui
whose	чей	dont, à qui
which	который, какой	lequel, qui, que
where	где, куда	où
when	когда	quand
why	почему	pourquoi
how	как	comment
of	(род. падеж), из, о	de
to	к, в, на; чтобы	à, vers; pour
in	в, внутри	dans, en
on	на	sur
at	у, в, на	à, chez
for	для, за	pour
with	с	avec
without	без	sans
from	из, от	de, depuis
by	у, рядом; (кем-то)	par, près de
into	в (внутрь)	dans
onto	на (поверх)	sur
out	наружу, вне	dehors, hors
off	прочь; выкл.	loin; éteint
up	вверх	en haut
down	вниз	en bas
over	над; через; окончен	au-dessus; fini
under	под	sous
through	через, сквозь	à travers
across	через, поперёк	à travers
around	вокруг, около	autour
about	о, около, примерно	sur, environ
near	рядом, около	près de
nearby	поблизости	à proximité
inside	внутри	dedans
outside	снаружи	dehors
between	между	entre
among	среди	parmi
against	против	contre
along	вдоль	le long de
behind	позади	derrière
beyond	за, по ту сторону	au-delà
toward	к, по направлению к	vers
towards	к, по направлению к	vers
away	прочь, далеко	loin
back	назад, обратно; спина	en arrière; dos
again	снова	encore
once	однажды; один раз	une fois
twice	дважды	deux fois
and	и	et
or	или	ou
but	но	mais
so	так; поэтому	si; donc
if	если	si
because	потому что	parce que
than	чем	que
then	затем, тогда	puis, alors
while	пока; в то время как	pendant que
until	до, пока не	jusqu'à
after	после	après
before	до, перед	avant
since	с (тех пор); так как	depuis; puisque
though	хотя	bien que
although	хотя	bien que
however	однако	cependant
yet	ещё; однако	encore; pourtant
still	всё ещё; тем не менее	encore; pourtant
already	уже	déjà
also	также, тоже	aussi
too	тоже; слишком	aussi; trop
very	очень	très
just	только что; просто	juste
only	только	seulement
even	даже	même
more	больше, ещё	plus
most	наиболее, большинство	le plus
less	меньше	moins
least	наименее	le moins
much	много	beaucoup
many	много	beaucoup
few	мало, несколько	peu
some	некоторые, немного	quelques, du
any	любой, какой-нибудь	n'importe quel
all	все, всё	tout, tous
each	каждый	chaque
every	каждый, всякий	chaque
other	другой	autre
another	другой, ещё один	un autre
both	оба	les deux
either	любой из двух; тоже (не)	l'un ou l'autre
neither	ни один из двух	ni l'un ni l'autre
no	нет; никакой	non; aucun
not	не	ne... pas
never	никогда	jamais
always	всегда	toujours
often	часто	souvent
soon	скоро	bientôt
now	сейчас	maintenant
later	позже	plus tard
ever	когда-либо	jamais
well	хорошо; ну	bien; eh bien
enough	достаточно	assez
almost	почти	presque
perhaps	возможно	peut-être
maybe	может быть	peut-être
is	есть, является	est
are	есть, являются	sont
am	есть (я)	suis
was	был, была	était
were	были	étaient
be	быть	être
been	был (бывал)	été
being	будучи; существо	étant; être
have	иметь	avoir
has	имеет	a
had	имел	avait
do	делать	faire
does	делает	fait
did	сделал	a fait
done	сделано	fait
will	будет (буд. время)	(futur)
would	бы; стал бы	(conditionnel)
shall	должен; (буд. время)	devoir
should	следует, должен бы	devrait
can	мочь, уметь	pouvoir
could	мог бы	pourrait
may	может, можно	pouvoir
might	может быть, мог бы	pourrait
must	должен	devoir
need	нуждаться, нужно	avoir besoin
needs	нужно (ему, ей)	a besoin
let	позволять; давай	laisser
make	делать, заставлять	faire
take	брать, взять	prendre
give	давать	donner
get	получать, доставать	obtenir
got	получил	a obtenu
go	идти	aller
come	приходить	venir
see	видеть	voir
look	смотреть, выглядеть	regarder
know	знать	savoir
think	думать	penser
want	хотеть	vouloir
tell	сказать, рассказать	dire
say	говорить, сказать	dire
said	сказал	a dit
ask	просить, спрашивать	demander
keep	держать, сохранять	garder
find	найти	trouver
use	использовать	utiliser
leave	оставить, уйти	laisser, partir
seek	искать	chercher
fear	страх; бояться	peur; craindre
sure	уверенный; конечно	sûr
indeed	действительно	en effet
friend	друг	ami
help	помочь; помощь	aider; aide
time	время; раз	temps; fois
chance	шанс	chance
seconds	секунды	secondes
spell	заклинание	sort
spells	заклинания	sorts
yes	да	oui
please	пожалуйста	s'il vous plaît
thank	благодарить	remercier
thanks	спасибо	merci
can't	не могу, нельзя	ne peut pas
cannot	не могу, нельзя	ne peut pas
won't	не буду, не станет	ne va pas
don't	не (делай)	ne... pas
doesn't	не (делает)	ne... pas
didn't	не (сделал)	n'a pas
isn't	не является	n'est pas
aren't	не являются	ne sont pas
wasn't	не был	n'était pas
weren't	не были	n'étaient pas
haven't	не имею; ещё не	n'ai pas
hasn't	не имеет; ещё не	n'a pas
couldn't	не мог	ne pouvait pas
wouldn't	не стал бы	ne voudrait pas
shouldn't	не следует	ne devrait pas
i'm	я (есть)	je suis
i'll	я (буду)	je vais
i've	я (уже)	j'ai
i'd	я бы	je voudrais
you're	ты, вы (есть)	tu es, vous êtes
you'll	ты, вы (будете)	tu vas, vous allez
you've	ты, вы (уже)	tu as, vous avez
you'd	ты бы, вы бы	tu voudrais
he's	он (есть)	il est
she's	она (есть)	elle est
it's	это (есть)	c'est
that's	это (есть)	c'est
there's	там есть	il y a
we're	мы (есть)	nous sommes
we'll	мы (будем)	nous allons
they're	они (есть)	ils sont
they'll	они (будут)	ils vont
let's	давай(те)	allons
what's	что (есть)	qu'est-ce que
teeth	зубы	dents
feet	ступни, ноги; футы	pieds
men	мужчины, люди	hommes
women	женщины	femmes
children	дети	enfants
people	люди	gens
mice	мыши	souris
geese	гуси	oies
pick up	подобрать, взять	ramasser
hand in	сдать (задание)	rendre
turn in	сдать (задание)	rendre
look for	искать	chercher
look at	смотреть на	regarder
look out	берегись	attention
find out	выяснить	découvrir
give up	сдаться, бросить	abandonner
give back	вернуть	rendre
bring back	принести обратно	rapporter
come back	вернуться	revenir
go back	вернуться	retourner
get back	вернуться; вернуть	revenir; récupérer
head back	возвращаться	retourner
set off	отправиться	partir
set up	установить, устроить	installer
take off	снять; взлететь	enlever; décoller
put on	надеть	mettre
take down	сразить; снять	abattre; démonter
cut down	срубить; сразить	abattre
wipe out	уничтожить	anéantir
run away	убежать	s'enfuir
get away	уйти, сбежать	s'échapper
fight off	отбиться	repousser
fend off	отбиваться	repousser
hold on	подожди; держись	attends; tiens bon
watch out	осторожно	attention
carry out	выполнить	accomplir
check out	проверить	vérifier
figure out	понять, разобраться	comprendre
make sure	убедиться	s'assurer
take care	позаботиться; береги себя	prendre soin
get rid of	избавиться от	se débarrasser de
deal with	разобраться с	s'occuper de
speak with	поговорить с	parler avec
speak to	поговорить с	parler à
talk to	поговорить с	parler à
report to	доложить (кому-то)	faire son rapport à
report back	вернуться с докладом	faire son rapport
show up	появиться	apparaître
wake up	проснуться	se réveiller
clean up	убрать, зачистить	nettoyer
gather up	собрать	rassembler
fill up	наполнить	remplir
use up	израсходовать	épuiser
run out	закончиться	s'épuiser
lead to	вести к	mener à
belong to	принадлежать	appartenir à
look after	присматривать	s'occuper de
look into	разобраться в	examiner
lay waste	опустошить	dévaster
in order to	чтобы	afin de
as well	также	aussi
at least	по крайней мере	au moins
at once	сразу	tout de suite
right away	немедленно	immédiatement
of course	конечно	bien sûr
a lot	много	beaucoup
a few	несколько	quelques
each other	друг друга	l'un l'autre
no longer	больше не	ne... plus
]]
