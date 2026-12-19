# Comment capturer une scène pour Spirula Studio

**En bref :** photographiez un sujet immobile sous une lumière uniforme depuis des angles qui se chevauchent, créez un jeu de données dans Spirula Studio, adaptez le nombre de splats et le détail des couleurs à votre sujet et à votre carte graphique, et gardez **Affichage > Activer la 3D** coché sur un écran 3D.

Spirula Studio transforme des photos ou une vidéo en un splat gaussien 3D, composé de milliers de minuscules ellipses douces et colorées (« splats ») qui se fondent sous n'importe quel angle.
Une lumière stable, une mise au point nette et des mouvements posés comptent davantage qu'un matériel coûteux.
Pour vous exercer d'abord, ouvrez **Fichier > Ouvrir un exemple... > Préparer l’entraînement avec 16 images**.

## Ce dont vous avez besoin

Utilisez un téléphone ou un appareil photo capable de verrouiller l'exposition et la mise au point, un sujet immobile, et Spirula Studio sur un ordinateur équipé d'une carte graphique prise en charge.
Spirula Studio gère lui-même l'extraction, l'alignement des caméras, le masquage et l'entraînement, aucun autre outil n'est donc nécessaire.
Commencez par un seul sujet texturé, comme un pot de fleurs ou un banc public, avant de vous attaquer à une pièce entière.

## Lumière, objectif et obturateur

Photographiez sous une lumière douce et uniforme, comme un ciel couvert ou un éclairage intérieur diffus.
Le soleil direct projette des ombres mouvantes et des reflets durs qui se transforment en voiles nuageux.
Verrouillez manuellement la balance des blancs, les ISO et l'exposition dès que possible afin que la couleur et la luminosité restent constantes.

Utilisez une vitesse d'obturation élevée pour que les images restent nettes, car le flou de bougé transforme les bords en brume.
Évitez les objectifs grand-angle en dessous d'environ 35 mm équivalent sur les appareils classiques, car une forte distorsion sur les bords gêne l'alignement.
Sur un téléphone, restez sur l'objectif principal sans zoomer et reculez légèrement (ou fermez le diaphragme) pour que tout le sujet reste net.

## Déplacement dans la scène et recouvrement

Tournez autour du sujet en anneaux qui se chevauchent, à hauteur des yeux, plus haut et plus bas.
Déplacez-vous latéralement plutôt que de pivoter sur place, afin de créer de la parallaxe (les objets proches se déplacent davantage que les objets lointains) et de permettre à Spirula Studio de mesurer la profondeur.
Assurez un recouvrement de chaque surface entre prises de vue voisines, tout en gardant votre ombre, les passants et les plantes qui bougent hors du cadre.
Tournez autour des objets posés sur une table au lieu de les faire pivoter devant une pièce fixe ; sur un plateau tournant, masquez l'arrière-plan avant l'entraînement.

## Objets mats et objets brillants

Les surfaces mates et texturées (pierre, brique, écorce, tissu, bois) s'alignent facilement car leur couleur reste constante quel que soit l'angle.
Le plastique brillant, le métal poli, le verre, les miroirs et les murs unis changent d'aspect lorsque vous bougez, ce qui donne moins de points pour l'alignement.
Couvrez soigneusement les structures mates voisines autour des parties brillantes pour caler les caméras ; les sujets brillants demandent aussi moins de splats à l'entraînement.

## Combien d'images, et vidéo ou photos

Les photographies donnent des bords plus nets que la vidéo, surtout en rafales propres avec une vitesse d'obturation rapide.
Il n'existe pas de nombre fixe idéal : ce qui compte, c'est que chaque surface apparaisse dans plusieurs prises de vue voisines.
Pour un seul objet, dépasser environ 1 500 photos n'apporte rien, car les quasi-doublons ralentissent l'alignement et remplissent la mémoire vidéo sans ajouter d'angles ; triez les clichés en trop de vos rafales avant l'importation.

La vidéo convient quand le temps manque, à condition de vous déplacer lentement avec une vitesse d'obturation rapide.
Spirula Studio peut choisir automatiquement l'image la plus nette dans chaque court intervalle de vidéo.

## Importer les images dans Spirula Studio

1. Ouvrez Spirula Studio et cliquez sur **Créer un jeu de données à partir de photos ou d'une vidéo…** (ou **Fichier > Nouveau jeu de données…**).
2. Cliquez sur **Ajouter des photos…** pour un dossier de photos, ou sur **Ajouter une vidéo…** pour des clips.
3. Pour la vidéo, coupez les extrémités tremblantes dans l'aperçu avec **Lire**, **Pause**, **Commencer ici** (`I`), **Finir ici** (`O`) et **Vidéo entière**, puis réglez la cadence à côté de chaque clip (par défaut `2` images par seconde, affiché `2 fps` ; des valeurs plus basses gardent moins d'images).
4. Pour les photos, vérifiez **Photos vers le jeu de données** (par défaut **Copier, réencodées en JPEG**) ; choisissez **Les copier** ou **Les laisser où elles sont** pour éviter le réencodage.
5. Choisissez un dossier de sortie distinct pour le jeu de données avec **Parcourir…**.
6. Sous **Réglages**, laissez **Qualité** sur **Élevée (recommandée)**, **Caméra / objectif** sur **OpenCV**, **Partage de caméra** sur **Une caméra par dossier** et **Appariement d'images** sur **Automatique** pour une capture avec un seul objectif.
7. Cochez **Ignorer les images floues** (par défaut **Seuil de flou** `8` pixels, affiché `8 px`) si les prises semblent molles, et augmentez éventuellement **Ignorer les images semblables** au-dessus de `0` pour écarter les quasi-doublons.
8. Pour la vidéo, cochez éventuellement **Adapter le débit au mouvement** afin que les virages conservent plus d'images que les pauses ; **Fenêtre de netteté** (par défaut `3` ; n'apparaît qu'après avoir ouvert la section **Avancé**) retient l'image la plus nette de chaque groupe.
9. Cliquez sur **Créer le jeu de données** et attendez la fin de la reconstruction.
10. Vérifiez **Images**, **Netteté** (vidéo uniquement), **Points**, **Carte d'appariement** et **Modèle** pour vous assurer d'une trajectoire de caméra régulière, puis cliquez sur **Ouvrir dans l'atelier**.

## Entraîner la scène

Vérifiez le nombre de caméras et de points initiaux en haut du panneau latéral de l'atelier (le résumé **Caméras** et **points**).
Sous **Préréglage**, **Usage général (3dgs)** convient à la plupart des scènes ; pour un objet centré, **Objet centré (centered-object)** abaisse **Splats maximum** à `200000` et active le masquage de l'arrière-plan lorsqu'il existe des masques.

Sous **Options de base**, vérifiez le **Dossier de sortie** (par défaut : le dossier `outputs` du jeu de données) et, si vous le souhaitez, saisissez un **Nom de l'exécution** (s'il reste vide, l'exécution prend le nom du jeu de données et l'heure).
Laissez **Étapes d'entraînement** à `30000`, **Primitive** sur `3dgs`, **Correction des couleurs par grille bilatérale** et **Correction des couleurs PPISP** cochées (elles lissent les petits écarts d'exposition et de couleur), et **Correction d'étalonnage** sur `simple (basic)`.

Trois réglages équilibrent le niveau de détail et la mémoire vidéo :

- **Splats maximum** (par défaut `1000000`) : limite le nombre total de splats.
  Pour les sujets brillants (verre, chrome, peinture vernie), saisissez une limite plus basse, proche de votre nombre de points de départ (par exemple `100000` à `250000`), afin que des splats moins nombreux mais plus grands gardent les reflets lisses plutôt que mouchetés.
  Pour les scènes mates très détaillées (feuillage, brique, pierre), gardez `1000000` ou plus si la mémoire le permet.
- **Détail des couleurs (SH)** (par défaut `3`, plage de `0` à `4`) : définit le degré d'harmoniques sphériques, qui régit la variation de la couleur et des reflets selon l'angle de vue.
  Gardez `3` pour les reflets, descendez vers `0` sur les scènes mates pour réduire la mémoire vidéo et la taille du fichier, et évitez `4`, car beaucoup de visionneuses ne le prennent pas en charge.
- **Mémoire vidéo et résolution** : surveillez **Risque de saturation : faible**, **Risque de saturation : moyen** ou **Risque de saturation : élevé** sur la barre de mémoire, et survolez-la pour voir **Plus gros gains au pic**.
  Si le risque est moyen ou élevé, passez **Résolution d'image** de **d'origine** à `1/2`, plafonnez **Côté maximal des images** (par défaut `0`, sans plafond), ou réduisez **Splats maximum** et **Détail des couleurs (SH)**.

Cliquez sur **Lancer l'entraînement**.
Une fois l'entraînement terminé, Spirula Studio enregistre automatiquement `<run>.ply` et `<run>.tar` dans un dossier portant le nom de l'exécution à l'intérieur de **Dossier de sortie**, sans étape d'exportation.

## Lire le résultat et corriger une géométrie médiocre

Faites tourner la **Vue 3D** pendant l'entraînement, avec **direct** pour les mises à jour et **caméras** pour les poses de caméra (toutes deux cochées par défaut) et **Réinitialiser la vue** pour recentrer ; si la vue reste vide après l'entraînement, réglez **centre** sur `médiane du nuage de points` et appuyez à nouveau sur **Réinitialiser la vue**.
Dans **Mesures**, le graphique affiche **PSNR** par défaut (clic droit pour **SSIM**, **Perte** ou **Perte (log)**), et le résumé en dessous indique toujours le nombre de splats, le PSNR, le SSIM et la perte.
Des valeurs plus élevées de PSNR et de SSIM indiquent une meilleure correspondance avec vos photos, même si des scores élevés depuis les points de vue des caméras peuvent encore cacher des traînées parasites (« artefacts flottants ») visibles hors trajectoire.

Passez à **Images** pour comparer **Photo** et **Rendu** avec **Images séparées** ou **Fondu**, en cochant **Carte d'erreur** afin que **Erreur de détail** mette en évidence les écarts.
Si les surfaces paraissent creuses, déformées ou bruitées :

- Montez **Suppression des artefacts flottants** (par défaut `désactivé (off)`) à `léger (mild)` ou `modéré (moderate)` ; réservez `fort (strong)` au bruit tenace, car il peut adoucir les détails fins.
- Sur l'écran du jeu de données, cochez **Estimer profondeur et normales** pour les **Cartes de normales** (orientation des surfaces) et éventuellement les **Cartes de profondeur** (distance des surfaces) avec le **Modèle de géométrie** **MoGe-2 moyen** (**Obtenir le modèle de géométrie** une seule fois), cliquez sur **Compléter le jeu de données**, puis relancez l'entraînement avec **Utiliser les cartes de normales du jeu de données** (et éventuellement **Utiliser les cartes de profondeur du jeu de données**) coché.
- Ouvrez **Modifier la reconstruction** sur l'écran du jeu de données si des caméras isolées ont dérivé hors de la trajectoire.

## Voir le résultat en 3D

Ouvrez **Affichage** et vérifiez que **Activer la 3D** est coché pour voir la scène, ou tout fichier `.ply` ouvert par **Fichier > Ouvrir un fichier de splats…**, en 3D stéréoscopique.
Spirula Studio envoie les deux yeux en côte à côte complet au bureau, ce qui fonctionne sur les téléviseurs et projecteurs 3D, les casques VR, les écrans 3D sans lunettes, n'importe quel écran avec des lunettes rouge-cyan et un écran 2D ordinaire sans aucun changement.
Une fois l'option cochée, **Largeur de rendu par œil** (par défaut `1024` pixels) apparaît sous **Affichage** ; ouvrez **Affichage > Configuration de l’affichage** pour choisir le format de votre écran 3D, l'ordre des yeux et les limites de profondeur.

## Aller plus loin

- **Vidéos à 360 degrés :** choisissez **Caméra 360 (360-camera)** sous **Préréglage** sur les deux écrans, sélectionnez **Vues en perspective** ou **Panorama équirectangulaire** sous **Déplier en (vidéo 360)** et masquez la personne qui filme.
- **Masquer des objets mobiles ou un plateau tournant :** cochez **Retirer les objets mobiles ou indésirables** (avec **Cacher aussi les zones masquées à la reconstruction** coché), cliquez sur **Obtenir le modèle**, faites un essai avec **Essayer le masque…**, corrigez les manques dans **Corriger les masques** (**Plume** et **Propager**) et choisissez **Ignorer les gêneurs** ou **Détourer l'arrière-plan** sous **Mode de masque**.
- **Points de départ plus denses :** cochez **Activer la reconstruction dense** (**Obtenir le modèle d'appariement dense** d'abord), puis choisissez **Nuage dense** sous **Points de départ**.
- **Mettre en pause et reprendre :** utilisez **Pause** pour inspecter, ou **Arrêter** puis **Arrêter et enregistrer** pour reprendre plus tard via **Fichier > Reprendre l'entraînement…**.

## Crédits

- Méthode de capture et d'entraînement adaptée dans nos propres mots à partir de la vidéo d'Andrey Lebrov : [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Étapes propres à Spirula Studio vérifiées d'après le tutoriel en trois parties d'Olli Huttunen : [Partie 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Partie 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Partie 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio est développé par Harry Chen (`harry7557558`), publié sous la GNU General Public License v3.0 (GPL-3.0).
