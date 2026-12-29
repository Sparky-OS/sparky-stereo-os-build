# Comment capturer une scène pour Spirula Studio

**En bref :** photographiez un sujet immobile sous une lumière uniforme depuis des angles qui se chevauchent, créez un jeu de données dans Spirula Studio, adaptez le nombre de splats et le détail des couleurs à votre sujet et à votre carte graphique, et gardez **Affichage > Activer la 3D** coché sur un écran 3D.

Spirula Studio transforme des photos ou une vidéo en un splat gaussien 3D, composé de milliers de minuscules ellipses douces et colorées (« splats ») qui se fondent sous n'importe quel angle.
Une lumière stable, une mise au point nette et des mouvements posés comptent davantage qu'un matériel coûteux.
Pour essayer le flux de travail avant de photographier votre propre scène, ouvrez **Fichier > Ouvrir un exemple... > Préparer l’entraînement avec 16 images**.

![Six cartes numérotées reliées par des flèches : caméras autour du sujet, photos et vidéo vers un dossier, points épars et caméras, ellipses de splats avec barre de progression, trois volets de comparaison avec loupe et écran 3D côte à côte.](graphics/01-workflow-six-steps.svg)
*1 : tournez autour du sujet ; 2 : importez photos ou vidéo dans un jeu de données ; 3 : reconstruisez et vérifiez la trajectoire des caméras ; 4 : entraînez les splats ; 5 : comparez photo, rendu et erreur ; 6 : regardez en 3D avec Affichage > Activer la 3D. Spirula Studio assure les étapes 2 à 6 dans un seul programme.*

## Ce dont vous avez besoin

Utilisez un téléphone ou un appareil photo capable de verrouiller l'exposition et la mise au point, un sujet immobile, et Spirula Studio sur un ordinateur équipé d'une carte graphique prise en charge.
Spirula Studio gère lui-même l'extraction des images, l'alignement des caméras, le masquage et l'entraînement, aucun autre outil n'est donc nécessaire.
Commencez par un seul sujet texturé, comme un pot de fleurs ou un banc public, avant de vous attaquer à une pièce entière.

## Lumière, objectif et obturateur

Photographiez sous une lumière douce et uniforme, comme un ciel couvert ou un éclairage intérieur diffus.
Le soleil direct projette des ombres mouvantes et des reflets durs qui se transforment en voiles nuageux.
Verrouillez manuellement la balance des blancs, les ISO et l'exposition dès que possible afin que la couleur et la luminosité restent constantes.

![Trois panneaux d'éclairage : le 1 (cadre plein, coche) montre une lumière diffuse uniforme sur un pot ; le 2 (pointillé, croix) montre un soleil direct créant reflet dur et ombre hachurée ; le 3 (pointillé, croix) montre l'ombre du photographe sur le pot.](graphics/02-lighting-even-vs-hard.svg)
*1 : une lumière douce et uniforme, ciel couvert ou éclairage diffus, garde les couleurs constantes ; 2 : le soleil direct ou une seule lampe dure projette ombres nettes et reflets durs ; 3 : la lumière derrière vous projette votre ombre sur le sujet en marchant. Photographiez sous une lumière douce et uniforme, sans votre ombre dans le cadre.*

Utilisez une vitesse d'obturation élevée pour que les images restent nettes, car le flou de bougé transforme les bords en brume.
Évitez les objectifs grand-angle en dessous d'environ 35 mm équivalent sur les appareils classiques, car une forte distorsion sur les bords gêne l'alignement des caméras.
Sur un téléphone, restez sur l'objectif principal sans zoomer (évitez l'ultra grand-angle) ; reculez légèrement, ou fermez le diaphragme sur un appareil photo, pour que tout le sujet reste net.

![Deux panneaux : à gauche (cadre plein, coche), courte ouverture d'obturateur (1) donnant un pot net aux points d'alignement précis (2) ; à droite (pointillé, croix), longue pose en mouvement (3) donnant des bords flous dédoublés (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1 : pose brève avec une vitesse d'obturation élevée ; 2 : bords nets qui conservent des points d'alignement précis ; 3 : pose longue en mouvement avec une vitesse lente ; 4 : bords filés qui se transforment en brume. Utilisez une vitesse d'obturation élevée pour garder chaque image nette.*

## Déplacement dans la scène et recouvrement

Tournez autour du sujet en anneaux qui se chevauchent, à hauteur des yeux, plus haut et plus bas.

![Deux vues autour d'un sujet : à gauche, vue de dessus avec un pot au centre (1) entouré de huit caméras tournées vers lui (2) ; à droite, vue de côté montrant trois anneaux autour du pot en hauteur (3), à hauteur des yeux (4) et plus bas (5).](graphics/04-orbit-three-rings.svg)
*1 : sujet immobile au centre ; 2 : tour complet vu de dessus avec chaque prise orientée vers le centre ; 3 : anneau haut incliné vers le bas ; 4 : anneau à hauteur des yeux ; 5 : anneau bas incliné vers le haut. Tournez complètement autour du sujet en anneaux qui se chevauchent à trois hauteurs.*

Déplacez-vous latéralement plutôt que de pivoter sur place, afin de créer de la parallaxe (les objets proches se déplacent davantage que les objets lointains) et de permettre à Spirula Studio de mesurer la profondeur.
Assurez un recouvrement de chaque surface entre prises de vue voisines, tout en gardant votre ombre, les passants et les plantes qui bougent hors du cadre.
Tournez autour des objets posés sur une table au lieu de les faire pivoter devant une pièce fixe, car un arrière-plan fixe perturbe l'alignement des caméras ; si vous utilisez un plateau tournant, masquez l'arrière-plan avant l'entraînement.

![Trois panneaux de géométrie : le 1 (cadre plein, coche) montre deux caméras décalées dont les rayons se croisent sur l'objet ; le 2 (pointillé, croix) montre une caméra pivotant sur place ; le 3 montre deux cadres (3 et 4) partageant une zone hachurée (5).](graphics/05-parallax-and-overlap.svg)
*1 : se déplacer latéralement décale le sujet devant l'arrière-plan (parallaxe) afin de mesurer la profondeur ; 2 : pivoter sur place ne crée aucune parallaxe ; 3 : cadrage de la première photo ; 4 : cadrage de la photo voisine ; 5 : zone de recouvrement sur la même surface. Déplacez-vous latéralement et faites chevaucher chaque surface entre prises voisines.*

## Objets mats et objets brillants

Les surfaces mates et texturées (pierre, brique, écorce, tissu, bois) s'alignent facilement car leur couleur reste constante quel que soit l'angle.
Le plastique brillant, le métal poli, le verre, les miroirs et les murs unis changent d'aspect lorsque vous bougez, ce qui donne moins de points pour l'alignement.
Couvrez soigneusement les structures mates voisines autour des parties brillantes pour caler les caméras ; les sujets brillants demandent aussi moins de splats à l'entraînement.

![Trois panneaux de surfaces : le 1 (coche) montre un bloc mat diffusant la lumière vers deux caméras ; le 2 (pointillé, croix) montre un bloc brillant renvoyant un reflet vers une caméra ; le 3 (coche) montre des repères mats (3) autour d'un objet brillant (4).](graphics/06-matte-vs-shiny.svg)
*1 : les surfaces mates et texturées restent constantes sous tout angle et s'alignent facilement ; 2 : les surfaces brillantes ou transparentes changent d'aspect en bougeant et offrent moins de points ; 3 : structure mate voisine bien photographiée pour caler les caméras ; 4 : sujet brillant entouré de ce décor. Couvrez soigneusement les structures mates autour des parties brillantes.*

## Combien d'images, et vidéo ou photos

Les photographies donnent des bords plus nets que la vidéo, surtout en rafales propres avec une vitesse d'obturation rapide.
Il n'existe pas de nombre fixe idéal : ce qui compte, c'est que chaque surface apparaisse dans plusieurs prises de vue voisines.
Vous n'avez pas besoin de centaines de prises pour commencer, et pour un seul objet dépasser environ 1 500 photos n'apporte rien, car les quasi-doublons ralentissent l'alignement et remplissent la mémoire vidéo sans ajouter d'angles ; triez les clichés en trop de vos rafales avant l'importation.

La vidéo convient quand le temps manque, à condition de vous déplacer lentement avec une vitesse d'obturation rapide.
Spirula Studio peut choisir automatiquement l'image la plus nette dans chaque court intervalle de vidéo.

![Deux bandes : en haut, cinq photos nettes espacées (1) à côté d'un cadre pointillé avec croix contenant six rafales quasi identiques empilées (2) ; en bas, vidéo en trois fenêtres de trois images (3), images floues barrées et une image nette gardée par fenêtre (4).](graphics/07-photos-vs-video-frames.svg)
*1 : les photographies donnent des bords nets à des points de vue espacés ; 2 : les rafales quasi identiques n'ajoutent aucun angle et doivent être triées avant l'importation ; 3 : vidéo découpée en courts intervalles où les images floues sont écartées ; 4 : image la plus nette retenue automatiquement par intervalle. Préférez des photos nettes espacées, ou filmez lentement avec une vitesse rapide.*

## Importer les images dans Spirula Studio

![Fenêtre d'accueil de Spirula Studio affichant les sept boutons de démarrage à gauche et les onglets de la liste Récents à droite.](pictures/01-first-window.png)
*La première fenêtre de Spirula Studio, avec ses sept boutons de démarrage, notamment Ouvrir un exemple... (Open an example...) et Créer un jeu de données à partir de photos ou d'une vidéo… (Create Dataset from Photos or Video...) ; le bouton Comment capturer une scène pour Spirula Studio (How to capture a scene for Spirula Studio) ouvre ce guide.*

1. Ouvrez Spirula Studio et cliquez sur **Créer un jeu de données à partir de photos ou d'une vidéo…** (ou **Fichier > Nouveau jeu de données…**).
2. Cliquez sur **Ajouter des photos…** pour un dossier de photos, ou sur **Ajouter une vidéo…** pour des clips.
3. Pour la vidéo, coupez les extrémités tremblantes dans l'aperçu avec **Commencer ici** (`I`), **Finir ici** (`O`) et **Vidéo entière**, puis réglez la cadence à côté de chaque clip (par défaut `2` images par seconde, affiché `2 fps` ; des valeurs plus basses gardent moins d'images).
4. Pour les photos, vérifiez **Photos vers le jeu de données** (par défaut **Copier, réencodées en JPEG**) ; choisissez **Les copier** ou **Les laisser où elles sont** pour éviter le réencodage.
5. Choisissez un dossier de sortie distinct et vide pour le jeu de données avec **Parcourir…**.
6. Sous **Réglages**, laissez **Qualité** sur **Élevée (recommandée)**, **Caméra / objectif** sur **OpenCV**, **Partage de caméra** sur **Une caméra par dossier** et **Appariement d'images** sur **Automatique** pour une capture avec un seul objectif.
7. Cochez **Ignorer les images floues** (par défaut **Seuil de flou** `8` pixels, affiché `8 px`) si les prises semblent molles, et augmentez éventuellement **Ignorer les images semblables** au-dessus de `0` pour écarter les quasi-doublons.
8. Pour la vidéo, cochez éventuellement **Adapter le débit au mouvement** afin que les virages conservent plus d'images que les pauses ; **Fenêtre de netteté** (par défaut `3` ; n'apparaît qu'après avoir ouvert la section **Avancé**) retient l'image la plus nette de chaque groupe.
9. Cliquez sur **Créer le jeu de données** et attendez la fin de la reconstruction.
10. Vérifiez **Images**, **Netteté** (vidéo uniquement), **Points**, **Carte d'appariement** et **Modèle** pour vous assurer d'une trajectoire de caméra régulière, puis cliquez sur **Ouvrir dans l'atelier**.

![Écran Nouveau jeu de données avec un dossier de photos et un clip vidéo à gauche, l'aperçu vidéo avec ses poignées de découpe à droite et Images conservées : environ 16 en dessous.](pictures/02-new-dataset-photos-and-video.png)
*L'écran Nouveau jeu de données avec un dossier de photos et une vidéo ajoutés, l'aperçu avec ses poignées de découpe, le champ de cadence 2 fps et l'indication Images conservées : environ 16 (Frames kept: about 16).*

![Jeu de données terminé dans l'onglet Modèle montrant 24 caméras placées sur 24 disposées en anneau autour de 12 606 points épars, après un zoom arrière pour montrer l'anneau entier, avec Ouvrir dans l'atelier en bas à gauche.](pictures/03-dataset-model-tab.png)
*Un jeu de données terminé dans l'onglet Modèle, après un zoom arrière à la molette de la souris pour montrer l'anneau entier : les 24 caméras placées forment un anneau régulier autour des points épars, prêt pour « Ouvrir dans l'atelier » (Open in Trainer).*

## Entraîner la scène

Vérifiez le nombre de caméras et de points initiaux en haut du panneau latéral de l'atelier (le résumé **Caméras** et **points**).
Sous **Préréglage**, **Usage général (3dgs)** convient à la plupart des scènes ; pour un objet centré, **Objet centré (centered-object)** abaisse **Splats maximum** à `200000` et active le masquage de l'arrière-plan lorsqu'il existe des masques.

Sous **Options de base**, vérifiez le **Dossier de sortie** (par défaut : le dossier `outputs` du jeu de données) et, si vous le souhaitez, saisissez un **Nom de l'exécution** (s'il reste vide, l'exécution prend le nom du jeu de données et l'heure).
Laissez **Étapes d'entraînement** à `30000`, **Primitive** sur `3dgs`, **Correction des couleurs par grille bilatérale** et **Correction des couleurs PPISP** cochées (elles lissent les petits écarts d'exposition et de couleur), et **Correction d'étalonnage** sur `simple (basic)`.

![Écran de l'atelier avant l'entraînement avec le nuage de points épars et l'anneau de caméras à droite et les valeurs par défaut d'Options de base à gauche, dont Splats maximum, Détail des couleurs (SH) et Suppression des artefacts flottants.](pictures/04-trainer-sidebar-before-training.png)
*Le panneau latéral de l'atelier avec ses valeurs par défaut avant l'entraînement : Splats maximum, Détail des couleurs (SH) et Suppression des artefacts flottants (Floater suppression) figurent sous Options de base (Basic Options) à côté de l'aperçu épars.*

Trois réglages équilibrent le niveau de détail et la mémoire vidéo :

- **Splats maximum** (par défaut `1000000`) : limite le nombre total de splats.
  Pour les sujets brillants (verre, chrome, peinture vernie), saisissez une limite plus basse, proche de votre nombre de points de départ (par exemple `100000` à `250000`), afin que des splats moins nombreux mais plus grands gardent les reflets lisses plutôt que mouchetés.
  Pour les scènes mates très détaillées (feuillage, brique, pierre), gardez `1000000` ou plus si la mémoire le permet.
- **Détail des couleurs (SH)** (par défaut `3`, plage de `0` à `4`) : définit le degré d'harmoniques sphériques, qui régit la variation de la couleur et des reflets selon l'angle de vue.
  Gardez `3` pour les reflets, descendez vers `0` sur les scènes mates pour réduire la mémoire vidéo et la taille du fichier, et évitez `4`, car beaucoup de visionneuses ne le prennent pas en charge.
- **Mémoire vidéo et résolution** : surveillez **Risque de saturation : faible**, **Risque de saturation : moyen** ou **Risque de saturation : élevé** sur la barre de mémoire, et survolez-la pour voir **Plus gros gains au pic**.
  Si le risque est moyen ou élevé, passez **Résolution d'image** de **d'origine** à `1/2`, plafonnez **Côté maximal des images** (par défaut `0`, sans plafond), ou réduisez **Splats maximum** et **Détail des couleurs (SH)**.

![Quatre cadres en deux colonnes : à gauche, quelques grandes ellipses lisses avec coche (1) au-dessus de nombreuses petites ellipses mouchetées avec croix (2) ; à droite, trois caméras voyant des formes et couleurs différentes (3) au-dessus d'un même cercle mat (4).](graphics/08-splats-and-sh-balance.svg)
*1 : des splats moins nombreux mais plus grands gardent les reflets brillants lisses ; 2 : trop de petits splats mouchettent les surfaces brillantes ; 3 : un Détail des couleurs (SH) élevé fait varier couleur et reflets selon l'angle ; 4 : un Détail des couleurs (SH) bas garde une couleur mate uniforme et économise la mémoire vidéo. Adaptez Splats maximum et Détail des couleurs (SH) aux sujets brillants ou mats.*

Cliquez sur **Lancer l'entraînement**.
Une fois l'entraînement terminé, Spirula Studio enregistre automatiquement `<run>.ply` (le modèle de splats terminé) et `<run>.tar` dans un dossier portant le nom de l'exécution à l'intérieur de **Dossier de sortie**, sans étape d'exportation.

![Écran de l'atelier après l'entraînement par défaut de 30 000 étapes, montrant le canard en splats 3D dans la vue et, en dessous, la barre de mémoire vidéo à 0.41 / 1.12 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*L'atelier après l'entraînement par défaut de 30 000 étapes, montrant le splat entraîné dans la Vue 3D et, en dessous, la barre de mémoire vidéo (0.41 / 1.12 / 12.00 GiB). Pendant l'entraînement, le risque de saturation s'affiche à côté de la barre : la probabilité que l'entraînement manque de mémoire vidéo.*

## Lire le résultat et corriger une géométrie médiocre

Faites tourner la **Vue 3D** pendant l'entraînement, avec **direct** pour les mises à jour et **caméras** pour les poses de caméra (toutes deux cochées par défaut), et appuyez sur **Réinitialiser la vue** pour recentrer.
Si la vue reste vide après l'entraînement, réglez **centre** sur `médiane du nuage de points` et appuyez à nouveau sur **Réinitialiser la vue**.
Dans **Mesures**, le graphique affiche **PSNR** par défaut (clic droit pour **SSIM**, **Perte** ou **Perte (log)**), et le résumé en dessous indique toujours le nombre de splats, le PSNR, le SSIM et la perte.
Des valeurs plus élevées de PSNR et de SSIM indiquent une meilleure correspondance avec vos photos, même si des scores élevés depuis les points de vue des caméras peuvent encore cacher des traînées parasites (« artefacts flottants ») visibles hors trajectoire.

Passez à **Images** pour comparer **Photo** et **Rendu** avec **Images séparées** ou **Fondu**, en cochant **Carte d'erreur** afin que **Erreur de détail** mette en évidence les écarts.

![Deux zones : à gauche, photo nette (1), rendu avec bord creusé et deux traînées (2) et carte d'erreur sombre illuminant ces écarts en ambre hachuré (3) ; à droite, vue de dessus montrant l'arc des caméras (4) et une vue de côté révélant des artefacts flottants hachurés (5).](graphics/09-compare-and-floaters.svg)
*1 : Photo ; 2 : Rendu présentant un défaut de bord et des traînées ; 3 : Erreur de détail mettant chaque écart en évidence ; 4 : trajectoire des caméras où les scores peuvent rester élevés ; 5 : traînées parasites (artefacts flottants) visibles hors trajectoire. Vérifiez Images avec Carte d'erreur cochée et tournez hors de la trajectoire des caméras pour repérer les artefacts flottants.*

![Vue Images comparant trois volets côte à côte pour une image d'entraînement : Photo à gauche, Rendu au centre et la carte thermique Erreur de détail à droite.](pictures/06-images-comparison.png)
*La vue Images comparant Photo, Rendu et Erreur de détail (Detail error) côte à côte pour une image d'entraînement.*

Si les surfaces paraissent creuses, déformées ou bruitées :

- Montez **Suppression des artefacts flottants** (par défaut `désactivé (off)`) à `léger (mild)` ou `modéré (moderate)` ; réservez `fort (strong)` au bruit tenace, car il peut adoucir les détails fins.
- Sur l'écran du jeu de données, cochez **Estimer profondeur et normales** pour les **Cartes de normales** (orientation des surfaces) et éventuellement les **Cartes de profondeur** (distance des surfaces), avec **MoGe-2 moyen** comme **Modèle de géométrie**. La première fois, cliquez sur **Obtenir le modèle de géométrie** : le centre d'applications s'ouvre sur la fiche de ce modèle, où vous voyez la taille puis la licence avant tout téléchargement. Installez-y le modèle et revenez dans Spirula Studio. Cliquez ensuite sur **Compléter le jeu de données**, puis relancez l'entraînement avec **Utiliser les cartes de normales du jeu de données** (et éventuellement **Utiliser les cartes de profondeur du jeu de données**) coché.
- Ouvrez **Modifier la reconstruction** sur l'écran du jeu de données si des caméras isolées ont dérivé hors de la trajectoire.

## Voir le résultat en 3D

Ouvrez **Affichage** et vérifiez que **Activer la 3D** est coché pour voir la scène, ou tout fichier `.ply` ouvert par **Fichier > Ouvrir un fichier de splats…**, en 3D stéréoscopique.
Spirula Studio envoie les deux yeux en côte à côte complet au bureau, ce qui fonctionne sur les téléviseurs et projecteurs 3D, les casques VR, les écrans 3D sans lunettes, n'importe quel écran avec des lunettes rouge-cyan et un écran 2D ordinaire sans aucun changement.

![Schéma stéréo de gauche à droite : une image divisée en vue gauche (1) et droite (2) avec le pot légèrement décalé horizontalement en sens opposé, passant par le bloc du bureau (3) vers un écran 3D affichant un pot avec profondeur devant un fond en retrait (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1 : vue de l'œil gauche ; 2 : vue de l'œil droit à côté dans une image côte à côte complète ; 3 : le bureau adaptant la paire au format de votre écran 3D ; 4 : une seule image avec profondeur à l'écran. Gardez Affichage > Activer la 3D coché et réglez format, ordre des yeux et limites de profondeur dans Affichage > Configuration de l’affichage.*

Une fois **Activer la 3D** coché, **Largeur de rendu par œil** (par défaut `1024` pixels) apparaît sous **Affichage** ; ouvrez **Affichage > Configuration de l’affichage** pour choisir le format de votre écran 3D, l'ordre des yeux et les limites de profondeur.

![La scène entraînée dans Spirula Studio avec Affichage > Activer la 3D coché, montrée avec la seule vue de l'œil gauche. L'image est un lien vers l'image 3D, qui contient les vues des deux yeux.](pictures/07-result-in-3d.pns)
*La scène entraînée avec Affichage > Activer la 3D coché, montrée ici en une seule vue, celle de l'œil gauche. Cliquez sur l'image pour ouvrir l'image 3D avec les deux vues : une paire côte à côte complète (PNG avec le bloc sTER), où la scène a de la profondeur et où les menus et panneaux restent plats dans le plan de l'écran.*

## Aller plus loin

- **Vidéos à 360 degrés :** choisissez **Caméra 360 (360-camera)** sous **Préréglage** sur les deux écrans. La personne qui tient la caméra apparaît sur toutes les images à 360 degrés ; masquez-la donc toujours : sur l'écran du jeu de données, ce préréglage coche déjà **Retirer les objets mobiles ou indésirables** et inscrit les personnes sous **Ce qu'il faut retirer** ; le point suivant explique comment obtenir les modèles nécessaires. Pour un fichier `.360` de GoPro uniquement, sélectionnez en plus **Vues en perspective** ou **Panorama équirectangulaire** sous **Déplier en (vidéo 360)**.
- **Masquer des objets mobiles ou un plateau tournant :** cochez **Retirer les objets mobiles ou indésirables** (avec **Cacher aussi les zones masquées à la reconstruction** coché). Il faut pour cela deux modèles. La première fois, cliquez sur **Obtenir le modèle** : le centre d'applications s'ouvre sur la fiche du modèle de masquage. Installez-le depuis cette fiche, revenez et cliquez de nouveau sur **Obtenir le modèle** : la seconde fiche est celle du modèle qui trouve les choses par leur nom. Pour chacun, vous voyez la taille puis la licence avant tout téléchargement. Saisissez ensuite en anglais, sous **Ce qu'il faut retirer**, ce qui doit être masqué, et vérifiez le résultat avec **Essayer le masque…**. Corrigez les manques dans **Corriger les masques** (**Plume** et **Propager**) et choisissez **Ignorer les gêneurs** ou **Détourer l'arrière-plan** sous **Mode de masque**.
- **Points de départ plus denses :** cochez **Activer la reconstruction dense**. La première fois, cliquez sur **Obtenir le modèle d'appariement dense** : le centre d'applications s'ouvre sur la fiche de ce modèle, où vous voyez la taille puis la licence avant tout téléchargement. Installez-y le modèle et revenez. Cliquez ensuite sur **Créer le jeu de données** ou **Compléter le jeu de données** et laissez **Points de départ** sur **Nuage dense** dans l'atelier.
- **Mettre en pause et reprendre :** utilisez **Pause** pour inspecter, ou **Arrêter** puis **Arrêter et enregistrer** pour reprendre plus tard via **Fichier > Reprendre l'entraînement…**.

## Crédits

- Méthode de capture et d'entraînement adaptée dans nos propres mots à partir de la vidéo d'Andrey Lebrov : [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Étapes propres à Spirula Studio vérifiées d'après le tutoriel en trois parties d'Olli Huttunen : [Partie 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Partie 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Partie 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio est développé par Harry Chen (`harry7557558`), publié sous la GNU General Public License v3.0 (GPL-3.0).
