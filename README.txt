BIKE LIFE by ekiy  -  version 0.5
Roues arrière et figures à moto et en quad pour GTA 6 (LarpMoreBetter, VODKA)
======================================================================

CE QU'IL FAUT
-------------
- LarpMoreBetter (testé en 0.9.1) ou VODKA (testé en 0.9.0)
- VISE, le chargeur de mods (testé avec la version 1.2.0,
  il faut au moins la 0.9.7)
  avec les scripts Luau activés
Bike Life ne contient pas VISE : il doit déjà être installé.


INSTALLATION
------------
1. Ouvre le dossier du jeu, celui où se trouve larp.exe (ou vodka.exe).
2. Ouvre le dossier "scripts" (avec VISE, il est juste à côté).
3. Mets le fichier bike_life.luau dedans.
4. Lance le jeu, charge ta partie et monte sur une moto ou un quad.

Pour l'enlever : supprime bike_life.luau du dossier "scripts".


LES TOUCHES
-----------
Clavier
  X         lever / reposer la roue avant
  Y         figure suivante

Manette
  Flèche droite             lever la roue, puis figure suivante
  Flèche droite maintenue   reposer la roue

Il faut rouler un peu pour lever la roue.


LES FIGURES
-----------
1. Main au sol            une main sur le guidon, l'autre frôle la route
2. Sans les mains         les deux bras écartés
3. Debout sur l'arrière   debout à l'arrière, les mains au guidon
4. Couché en arrière      le corps penché loin derrière
5. Une main               un bras qui pend
6. Jambe en arrière       debout, une jambe tendue derrière

Avec un autre personnage que Jason, les figures 3 et 6 se font accroupi :
debout, les pantalons larges se déforment.

Tu peux tourner pendant la roue arrière.


CHANGER LES RÉGLAGES
--------------------
Ouvre bike_life.luau avec le Bloc-notes. Les réglages sont tout en haut :
    local KEY_UP = "X"       touche pour lever la roue
    local KEY_TRICK = "Y"    touche pour changer de figure
    local ANGLE = 58         hauteur de la roue arrière, en degrés
    local CROUCH = "auto"    figures 3 et 6 : true = accroupi, false = debout


CE QUI N'EST PAS PARFAIT
------------------------
- Les positions ont été réglées sur une moto cross et sur le quad
  Verus. Sur un autre modèle, les mains ou les pieds peuvent être
  un peu décalés.
- Sur une route en pente ou abîmée, la main peut ne pas toucher le sol.
- Les virages très serrés n'ont pas été testés.
- Les touches de la manette ont été peu testées.
- Le mod n'a pas été testé en coop.
- Avec un haut large, un trou peut se voir dans le dos quand le
  personnage se penche en arrière.
- Si Jason porte un pantalon large, mets CROUCH = true.


SI ÇA NE MARCHE PAS
-------------------
- Rien ne se passe avec X : vérifie que VISE est installé, que le
  fichier est bien dans "scripts" et que tu roules, puis relance le jeu.
- Un autre mod utilise X ou Y : change les touches (voir plus haut).
