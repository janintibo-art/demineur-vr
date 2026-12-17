# Démineur VR

Un démineur géant en réalité virtuelle : tu es sur le plateau, au crépuscule,
au-dessus d'une mer de nuages. Casse les cases à la pioche ou au
marteau-piqueur, plante des drapeaux sur les mines. Une mine qui saute fait
exploser toutes les autres en chaîne.

## Menu

Le menu s'ouvre au lancement et avec le bouton Menu (manette gauche) ou
Échap. On y choisit la difficulté (Facile 9×9, Moyen 12×12, Difficile 16×16,
Expert 20×20), le décor (Crépuscule, Volcan, Banquise, Nuit), la musique,
et on reprend la partie sauvegardée. La partie en cours est sauvegardée
automatiquement ; les meilleurs temps sont affichés à droite du menu.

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
