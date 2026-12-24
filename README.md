# Démineur VR

Un démineur géant en réalité virtuelle : tu es sur le plateau, au crépuscule,
au-dessus d'une mer de nuages. Casse les cases à la pioche ou au
marteau-piqueur, plante des drapeaux sur les mines. Une mine qui saute fait
exploser toutes les autres en chaîne.

## Grilles 100 % logiques

Toutes les grilles, au sol comme sur les murs du labyrinthe, peuvent être
finies sans jamais deviner : après le premier coup, le jeu tire des grilles
jusqu'à en trouver une qu'un raisonnement pas à pas permet de résoudre
entièrement. Si une mine saute, c'est qu'une déduction était fausse, pas
la faute du hasard.

## Menu

Le menu s'ouvre au lancement et avec le bouton Menu (manette gauche) ou
Échap. On y choisit la difficulté (Facile 9×9, Moyen 12×12, Difficile 16×16,
Expert 20×20), le décor (Crépuscule, Volcan, Banquise, Nuit), la musique,
et on reprend la partie sauvegardée. La partie en cours est sauvegardée
automatiquement ; les meilleurs temps sont affichés à droite du menu.

## Mode Cube

Choisis « Cube » dans le menu : tu es enfermé dans une pièce dont le sol,
les quatre murs et le plafond forment un seul démineur. Les chiffres comptent
aussi les mines de l'autre côté des arêtes et des coins (une case de coin a
7 voisines, une case d'arête 8). Le sol et le bas des murs se cassent à la
pioche ; pour le haut des murs et le plafond, prends le Rayon (3e outil,
bouton B pour changer d'outil) et appuie sur la gâchette droite en visant la
case. En mode bureau, vise et clique, même au plafond (touche 3 : Rayon).
Quatre tailles : de 150 cases (16 mines) à 384 cases (70 mines). La partie
est sauvegardée et les meilleurs temps sont rangés à part.

## Ambiance

La météo change toute seule : des périodes calmes, puis la tempête monte et
retombe. Crépuscule : pluie. Volcan : pluie de cendres et braises. Banquise :
blizzard qui bouche l'horizon. Nuit : orage avec éclairs et tonnerre.
Autour de l'île vivent des créatures : vols d'oiseaux au crépuscule,
chauves-souris de feu sur le volcan, baleines du ciel sur la banquise et
méduses lumineuses la nuit. Une victoire se fête avec un titre géant, des
confettis, des feux d'artifice et un bouquet final.

## Mode Labyrinthe

Choisis « Mode Labyrinthe » dans le menu. Tu pars d'un coin d'un labyrinthe
de pierre et tu dois atteindre la SORTIE (l'anneau lumineux). Certains
passages sont bouchés par un mur-démineur de 8×3 cases : résous-le (pioche,
marteau-piqueur, drapeaux, comme au sol) et il s'enfonce dans le sol pour te
laisser passer. Si une mine saute : +30 secondes et le mur se reconstruit.
Plus la difficulté est haute, plus le labyrinthe est grand (5×5 à 11×11 salles)
et plus il y a de murs. Le niveau Géant (17×17 salles) a 22 murs de 4 rangées,
dont 8 faux murs qui bouchent des culs-de-sac, et chaque mine coûte
45 secondes. Les meilleurs temps sont rangés à part.

Bonus : derrière les faux murs (Difficile, Expert et Géant), au fond du
cul-de-sac, un bonus t'attend. Marche dessus pour le ramasser.
- Détecteur : sur le prochain mur que tu commences, 3 mines sont marquées d'un drapeau.
- Bouclier : la prochaine mine qui saute ne coûte pas de temps.
- Dynamite : le prochain mur que tu frappes s'ouvre tout seul.
La dynamite passe avant le détecteur s'il te reste les deux.

Le labyrinthe en cours est sauvegardé (murs ouverts, bonus, temps, position) :
« Reprendre le labyrinthe » dans le menu. Un mur à moitié cassé est gardé aussi.

## Commandes VR (Quest ou casque PC)

- Main droite : la pioche. Frappe le sol d'un coup sec pour casser une case
  (un coup fort la casse d'un coup, un coup léger la fissure). Frappe un
  chiffre déjà révélé : si ses drapeaux sont tous posés, ses voisines cassent.
- B : passer de la pioche au marteau-piqueur.
- Gâchette droite : faire tourner le marteau-piqueur, pointe posée sur la case.
- Main gauche : le laser vise une case, gâchette gauche pour poser ou
  enlever un drapeau.
- Joystick gauche : avancer, ou en mode téléportation, pousser vers l'avant
  pour viser puis relâcher. Joystick droit : tourner.
- Options du menu : téléportation, mode assis, anti-nausée.
- Menu : ouvrir le menu (gâchette gauche pour choisir). A ou X après une partie finie : rejouer.

## Mode bureau (sans casque)

Clic gauche casser, clic droit drapeau, ZQSD ou WASD pour marcher, Tab pour
changer d'outil, R pour une nouvelle partie, Échap pour le menu.

## Compilation

GitHub Actions compile à chaque push : `demineur_vr_quest_apk` (Quest),
`demineur_vr_windows` (garder le .exe et le .dll ensemble) et `captures`.
