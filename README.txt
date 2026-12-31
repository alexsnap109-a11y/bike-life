BIKE LIFE by ekiy  -  version 0.7.4
Roues arrière et figures à moto et en quad pour GTA 6 (LarpMoreBetter, VODKA)
======================================================================

CE QU'IL FAUT
-------------
- LarpMoreBetter ou VODKA (la 0.7.4 a été testée sur LarpMoreBetter ;
  sur VODKA, c'est la version 0.5 qui a été testée)
- VISE, le chargeur de mods (testé avec la version 1.2.0,
  il faut au moins la 0.9.7), avec les scripts Luau activés
Bike Life ne contient pas VISE : il doit déjà être installé.


INSTALLATION
------------
1. Ouvre le dossier du jeu, celui où se trouve larp.exe (ou vodka.exe).
2. Ouvre le dossier "scripts" (avec VISE, il est juste à côté).
3. Mets le fichier bike_life.luau dedans (remplace l'ancien).
4. Lance le jeu, charge ta partie et monte sur une moto ou un quad.

Pour l'enlever : supprime bike_life.luau du dossier "scripts".


LES TOUCHES
-----------
Clavier
  X         lever / reposer la roue avant
  Y         figure suivante
  C         swerve (maintenir pour enchaîner)
  Frein + F salto par-dessus le guidon
  Frein + C tour complet sur la roue avant

Manette
  Flèche droite             lever la roue, puis figure suivante
  Flèche droite maintenue   reposer la roue
  Flèche gauche             swerve
  Frein + triangle (ou Y)   salto par-dessus le guidon
  Frein + flèche droite     tour complet sur la roue avant

Il faut rouler un peu pour lever la roue.
Tu peux tourner pendant la roue arrière.


LES FIGURES
-----------
1. Main au sol       un bras tendu vers la route
2. Sans les mains    les deux bras écartés
3. Bras en l'air     les deux bras levés
4. Bras ouverts      les deux bras grands ouverts
5. Une main          un bras qui pend
6. Un bras levé      une main au guidon, l'autre en l'air

Le personnage reste assis et seuls ses bras bougent : c'est ce qui
évite les bugs de vêtements et de cheveux.


LE SALTO
--------
Roule à plus de 15 km/h environ, puis appuie sur le frein et F en même
temps (frein + triangle ou Y à la manette). La moto s'arrête, le
personnage passe par-dessus le guidon et retombe debout devant.
En roue arrière, la roue redescend d'abord.
S'il y a un mur, un véhicule ou un autre obstacle juste devant, la moto
freine et le personnage reste dessus.
À l'arrêt ou presque, F et triangle font descendre normalement.


LE TOUR SUR LA ROUE AVANT (STOPPIE 360)
---------------------------------------
À moto, roule à plus de 15 km/h environ, puis appuie sur le frein et C en
même temps (frein + flèche droite à la manette). L'arrière se lève, la
moto fait un tour complet sur la roue avant et repart droit.
Elle tourne à droite ; tiens la direction à gauche pour tourner à gauche.
S'il n'y a pas assez de place autour, la moto freine seulement.
Pas disponible en quad.


NOUVEAU DANS LA 0.7.4
---------------------
- Le tour complet sur la roue avant : frein + C, ou frein + flèche droite
- En option : une combinaison noire pour Lucia à moto. Elle est
  désactivée au départ (voir CHANGER LES RÉGLAGES)


NOUVEAU DANS LA 0.7.1
---------------------
- Le salto ne part plus quand un obstacle est juste devant : la moto
  freine et le personnage reste dessus


NOUVEAU DANS LA 0.7
-------------------
- Le salto par-dessus le guidon


NOUVEAU DANS LA 0.6.1
---------------------
- Recharger le mod en pleine roue arrière ne bloque plus la vitesse
- La figure s'arrête si le personnage meurt


NOUVEAU DANS LA 0.6
-------------------
- Swerve avec C ou flèche gauche
- Virages pendant la roue arrière améliorés
- Les bras restent dans les manches
- Les vêtements et les cheveux ne se déforment plus
- La main reste sur la poignée pendant les figures à une main


CHANGER LES RÉGLAGES
--------------------
Ouvre bike_life.luau avec le Bloc-notes. Les réglages sont tout en haut :
    local KEY_UP = "X"       touche pour lever la roue
    local KEY_TRICK = "Y"    touche pour changer de figure
    local KEY_SWERVE = "C"   touche pour le swerve
    local KEY_FLIP = "F"     touche du salto (avec le frein)
    local ANGLE = 58         hauteur de la roue arrière, en degrés
    local BODY = false       true = Lucia met une combinaison noire à moto
                             et reprend ses vêtements à pied


CE QUI N'EST PAS PARFAIT
------------------------
- Testé sur une moto cross et sur le quad Verus. Sur un autre modèle,
  les mains peuvent être un peu décalées.
- Testé avec Jason et Lucia. Les autres personnages n'ont pas été
  retestés dans la 0.6.
- Les touches de la manette ont été peu testées.
- Le frein doit reposer la roue : ce point n'a pas été vérifié.
- Salto : la détection des obstacles a été testée avec Lucia, devant une
  glissière et une moto en travers, à petite vitesse. Pas encore testée
  avec Jason, en quad, à grande vitesse ou devant un vide.
- Tour sur la roue avant : testé avec Lucia sur une moto cross, jusqu'à
  68 km/h environ. Pas encore testé avec Jason, sur les autres motos ou
  sur VODKA. La touche de la manette vient de changer et n'a pas été
  retestée.
- Flèche gauche (swerve) peut aussi ouvrir la radio du jeu.
- Pas testé en coop ni sur les serveurs RP.


SI ÇA NE MARCHE PAS
-------------------
- Rien ne se passe avec X : vérifie que VISE est installé, que le
  fichier est bien dans "scripts" et que tu roules, puis relance le jeu.
- Un autre mod utilise X, Y ou C : change les touches (voir plus haut).


CODE SOURCE / SOURCE CODE
-------------------------
Tout le code est lisible dans scripts/bike_life.luau.
https://github.com/alexsnap109-a11y/bike-life/blob/main/scripts/bike_life.luau


CRÉDITS / CREDITS
-----------------
- ekiy : idée, choix, tests en jeu et publication
  (idea, direction, in-game testing and release)
- Claude, l'IA d'Anthropic : code écrit avec son aide
  (Anthropic's AI: the code was written with its help)
- VISE : le chargeur de scripts, fait par ses propres auteurs, non inclus
  (the script loader, made by its own authors, not included)
- LarpMoreBetter et VODKA : les versions PC utilisées pour les tests,
  non incluses (the PC builds used for testing, not included)
- Rockstar Games : motos, quads et personnages viennent du jeu, aucun
  fichier du jeu n'est inclus (bikes, quads and characters come from the
  game, no game files are included)
Aucun code ni fichier d'un autre mod n'est inclus.
(No code or files from other mods are included.)


CONTACT
-------
Discord: eki2312
