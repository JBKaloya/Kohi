# Lot 8 : plan issu de l'appel avec Timour du 29 décembre 2026

Sources : la vidéo de l'appel (48 min, partage d'écran), sa transcription, et le code au commit `015e2f7` (build 20).
Les minutages renvoient à la vidéo. Les chemins partent de `Kohi/`.

**Fiabilité des causes.** « Confirmé » : le code explique exactement ce qu'on voit à l'écran. « Hypothèse » : piste sérieuse, à reproduire avant de corriger. Cette page décrit l'état **avant** le lot ; le statut ci-dessous dit ce qui a été fait depuis.

## Statut au 1er janvier 2027

**8A, 8B, 8C et 8D sont codés**, sur la branche `lot-7-timour-december`, un commit par lot (les quatre se compilent ensemble, pas un par un). « Plus tard » (section 7) n'a pas été commencé. Suite complète : 1316 tests réussis, 0 échec, 1 ignoré (`DevBrief7Tests/realPacksStayInsideTheGates`).

**Recette d'acceptation rejouée au simulateur** : création, page de la recette, How much?, chrono jusqu'à 2:00, It's done. Les étapes se relisent à l'identique (versements à 0:00, 0:30 et 1:00, valve fermée à 0:00 et ouverte à 0:30).

Trouvé et corrigé pendant ce passage :
- le chrono lançait Pour 2 à 0:20 au lieu de 0:30 dès qu'il restait un trou entre deux étapes ; il affiche maintenant « Wait » jusqu'à l'heure prévue ;
- un compteur vide montrait un chiffre d'exemple comme une vraie valeur ; il affiche « — » ;
- BREW depuis une recette rouvrait la liste des recettes au lieu de How much?.
- la barre Previous / Next / Done n'apparaissait pas sur How much?, It's done et l'ajout d'une dégustation ; elle manquait aussi sur la page d'une recette, la fiche filtre et la fiche torréfacteur.

**Reste à faire ou à vérifier** :
- migrations `0040` et `0041` appliquées le 1er janvier 2027. `0039_tasting_series` (6 décembre, hors lot 8) ne l'est toujours pas : à appliquer avec `supabase db push --include-all`, puisque les deux suivantes sont déjà passées ;
- sur iPhone : son écran verrouillé et avec de la musique, Live Activity, barre du clavier touchée très vite après un chiffre, une vraie infusion ;
- les 14 drippers ajoutés n'ont pas de source : à relire ;
- B3 « y revient après synchronisation » : non vérifié ; `0040`, dont il dépendait, est appliquée.

## 1. L'essentiel

Timour utilise les dégustations tous les jours et en est content. Ce qui bloque, c'est **la recette** : la créer, la relire, la corriger, la suivre au chrono. Pour cela il garde Filtru (étapes) et iBrewCoffee (journal), et voudrait que Kohi remplace les deux.

Ordre proposé :

| Lot | Contenu | Pourquoi dans cet ordre |
|---|---|---|
| **8A. Confiance** | Chiffres qui bougent, chrono en retard, clavier des temps, temps des étapes, mouture mal lue | L'app change ou fausse ses données. Rien d'autre ne compte tant que c'est là |
| **8B. Parcours recette** | Partir de zéro, voir et modifier les étapes avant d'infuser, recettes dans la fiche café, formulaire simplifié | La demande principale de l'appel |
| **8C. Étapes et chrono** | Grammes par versement, valve ouverte/fermée, annonce de la suite, son | Ce qui distingue Kohi de Filtru |
| **8D. Autour** | Yen, photo en grand, doublons du kit, eau, options avancées | Utile, indépendant du reste |
| **Plus tard** | UI, regroupement de la collection, IA, comparaison de moulins | Mis de côté pendant l'appel |

## 2. Ce qui marche : ne pas y toucher

- Collection de cafés et zoom, scan du paquet.
- Note, demi-points, radar, saveurs avec intensité (« incroyable »).
- Comparaison avec la dernière fois, lieu rempli tout seul, passeport.
- Bascule g / % de la répartition (« trop bien ») : à étendre, pas à changer.
- Kit prérempli au moment d'infuser.

## 3. Lot 8A : confiance

### A1. Les chiffres changent quand on fait défiler la page
- **Vu** : 11:33–12:29 et 22:03–22:23. Un versement passe de 80 à 48, puis 24 et 13 g ; le temps saute de 150 à 148.
- **Cause (confirmé)** : le compteur accepte un glissement vertical, 1 cran tous les 12 pt, puis continue sur sa lancée (`Design/RollingCounter.swift:286-314`, `fling` l. 357). Il vit dans une page qui défile elle aussi verticalement. De plus, − et + agissent dès que le doigt se pose (`RepeatKey`, l. 514).
- **Correction** :
  1. Retirer le glissement vertical et la lancée. Restent : toucher le chiffre pour taper, − et +, appui long pour répéter.
  2. − et + agissent au relâchement ; si le doigt bouge de plus de 10 pt, rien ne se passe.
- **Fini quand** : on peut faire défiler toute la recette en partant de n'importe quel chiffre ou bouton sans qu'aucune valeur change.
- **Portée** : le composant sert partout (dose, eau, prix, température). Tout se corrige d'un coup, tout est à revérifier.

### A2. Le chrono a trois secondes de retard à chaque étape
- **Vu** : 23:15–25:15. L'étape suivante s'affiche 2 à 4 s trop tard ; dans It's done, chaque étape est enregistrée à +3 s.
- **Cause (confirmé)** : une attente volontaire de 3 s avant d'avancer (`Recipes/GuidedBrewView.swift:363-374`).
- **Correction** : avancer à l'heure pile. Toucher l'écran avance toujours plus tôt. Un « Previous » discret permet de revenir après un toucher accidentel.
- **À corriger avec** : la masse « now » est déjà en avance quand l'étape apparaît en retard ; elle se recale d'elle-même. L'enregistrement doit garder l'heure de passage réelle, sans décalage.
- **Fini quand** : sur une recette de 6 étapes laissée seule, chaque passage tombe à moins de 0,5 s de l'heure prévue et As brewed affiche les heures du plan.

### A3. Saisir un temps est pénible
- **Vu** : 19:36–21:35, et la remarque de JB sur les claviers à 34:29. On obtient « 22:00 » ou « 00 » en tapant, avec un clavier de ponctuation.
- **Cause (confirmé)** : le texte est relu et réécrit à chaque touche (`Recipes/StepBuilderSheet.swift:859-883`) avec `.numbersAndPunctuation` (l. 606, 620). Même défaut dans `Recipes/AfterBrewSheet.swift:545`.
- **Correction** : un seul composant `TimeField` pour toute l'app.
  - Pavé numérique ; les chiffres se rangent depuis la droite : `4` `5` → 0:45, `1` `3` `0` → 1:30.
  - Toucher le champ sélectionne tout : on retape sans effacer.
  - `90` validé donne 1:30.
  - La valeur n'est enregistrée qu'en quittant le champ.
- **Fini quand** : « 1:30 » se saisit en trois touches, partout où un temps se tape.

### A4. Les claviers en général (JB)
- **Règle unique** :
  - nombre entier → pavé numérique ; décimal → pavé décimal ; temps → `TimeField` ; texte → clavier normal ;
  - barre au-dessus du clavier avec **Previous / Next / Done** sur tous les écrans ;
  - faire défiler ferme le clavier, toucher à côté aussi ;
  - le champ actif reste visible au-dessus du clavier.
- **État actuel** : « Done » manque sur Ask et sur les écrans nom et marque du setup ; la fermeture au défilement diffère d'un écran à l'autre (`.immediately` dans `Design/StepFlow.swift:88`, `.interactively` dans StepBuilder et TastingCompose, absente ailleurs).
- **Point de départ** : `docs/audit-champs-texte.md`.
- **Fini quand** : chaque champ de l'app est passé en revue dans un tableau, avec clavier, Next, Done et fermeture.

### A5. Les étapes ajoutées ont de mauvais temps
- **Vu** : 19:36, 20:43, 21:35. Une étape ajoutée après 1:30 commence à 1:45. Une attente insérée entre 0:10 et 0:45 se termine à 0:25. Il faut tout retaper.
- **Causes (confirmé)** :
  - ajout à la fin : `précédente + 15 s` (`StepBuilderSheet.swift:752-764`), et la masse proposée est toute l'eau ;
  - insertion : durée fixe de 15 s sans regarder la suite (`Process/StepEditing.swift:8-21`) ;
  - changement d'une fin : seule l'étape voisine bouge (l. 25-34).
- **Correction** :
  1. Une nouvelle étape commence où la précédente finit.
  2. Une étape insérée dans un trou remplit exactement ce trou. Sans trou, elle dure 15 s et décale la suite.
  3. Allonger une étape décale toutes les suivantes en gardant leurs durées.
  4. Un nouveau versement propose l'eau qui reste à verser.
- **Attention** : le « No cascade » du code était un choix. On le remplace, donc ses tests changent aussi.
- **Fini quand** : versement 0:00–0:10, « ajouter Wait », et l'attente affiche 0:10–0:45 sans rien taper.

### A6. Le temps total ne suit pas les étapes
- **Vu** : le pied affiche « Last pour 150 g · 2:30 » alors que les étapes finissent à 2:00. Une étape finale « Drawdown » apparaît à 3:00 avec une fin vide.
- **Cause (confirmé)** : le temps est un champ manuel (`StepBuilderSheet.swift:390-396`, pied l. 768-774) ; la séquence par défaut place la fin à part (`Process/PourSplit.swift:179-207`).
- **Correction** : le temps devient un **résultat**, égal à la fin de la dernière étape, affiché en bas. Le champ du haut disparaît. Une recette sans étapes garde un temps saisi.
- **Fini quand** : aucun écran ne peut afficher deux durées différentes pour une même recette.

### A7. « zp6 5 » devient 6 clics
- **Vu** : saisi à 13:12, relu « 6 clicks » dans It's done à 25:14.
- **Cause (confirmé)** : la lecture prend le premier nombre rencontré, ici celui du nom du moulin (`Model/GrindSetting.swift:94-99`, appelé par `Model/Recipe.swift:401`).
- **Correction immédiate** : reconnaître d'abord les moulins connus (kit puis `docs/grinders-seed.csv`), les retirer, lire ensuite le nombre. En cas de doute, garder le texte sans inventer de réglage.
- **Correction de fond** : B5, qui supprime le texte libre.
- **Fini quand** : « zp6 5 », « ZP6 : 5 clicks », « C40 22 » et « 5 » donnent le bon nombre.

### A8. « next pour at 1:45 » avant une attente
- **Vu** : 24:46.
- **Cause (confirmé)** : phrase figée (`GuidedBrewView.swift:276`).
- **Correction** : nommer la vraie étape suivante. Traité avec C4.

### A9. Changer de méthode change les quantités
- **Vu** : 10:28. La méthode était passée sur Espresso, d'où « Out » et un ratio de 2. Au retour sur Pour Over, 10 g / 150 g est devenu un ratio de 22,5, soit 225 g.
- **Cause (confirmé)** : `Recipes/RecipeCreation.swift:110-120` peut reprendre l'eau par défaut.
- **Correction** : la dose est gardée ; entre deux méthodes filtre, l'eau aussi. Aller sur Espresso puis revenir rend les valeurs d'avant.
- **Fini quand** : V60 → Espresso → V60 redonne exactement la recette de départ, étapes comprises.

## 4. Lot 8B : parcours recette

### B1. Partir de zéro
- **Demandé** : 1:23, 2:32, 7:01. Cas type de Timour : nouveau café → recette de base → corrections au fil des tasses.
- **Constat** : Start a brew propose de répéter, choisir ou noter, jamais de créer. L'ouverture existe déjà mais rien ne l'appelle (`BrewSession.openCreation()`, `Recipes/BrewSession.swift:443`, reçue par `Recipes/BrewScopeView.swift:101`).
- **Solution** :
  - Ligne **« New recipe »** dans `Recipes/BrewStartView.swift`.
  - Elle s'ouvre préremplie : dernier dripper, dernière dose et ratio, moulin du kit, étapes par défaut. On peut infuser tout de suite.
  - Deux sorties : **« Brew »**, ou **« Save »** sans infuser.
- **Fini quand** : du bouton Brew au chrono d'une recette neuve en 3 touchers, sans rien taper.

### B2. Voir et modifier les étapes avant d'infuser
- **Demandé** : 2:49, 3:10–4:00, 22:59, sur le modèle « Adjust steps » de Filtru.
- **Constat** : How much? ne montre que dose, ratio et eau (`Recipes/BrewDialView.swift`).
- **Solution** :
  - Sous les quantités, un résumé : « 5 steps · 2:00 » avec la liste courte.
  - Toucher ouvre **Steps** sur son propre écran, avec le même éditeur que la recette.
  - Une modification vaut pour cette infusion. À la fin, la question existante « Update the recipe / Only this brew » s'applique : pas de nouveau mécanisme.
- **Fini quand** : on change le 2e versement avant de lancer, le chrono suit, et la recette d'origine reste intacte sans accord.

### B3. Les recettes dans la fiche café
- **Demandé** : 5:50–7:00.
- **Constat** : deux onglets seulement, Coffee et Brews (`Detail/CardDetailTab.swift`).
- **Solution** : troisième onglet **Recipes** : les recettes liées à ce café (`cardID`) et celles déjà infusées avec. Chaque ligne donne dripper, dose, ratio, temps et dernière note. Bouton « + » en tête. Toucher ouvre, avec un accès direct à Brew.
- **Fini quand** : une recette créée depuis un café apparaît dans son onglet, et y revient après synchronisation.

### B4. Un formulaire de création plus court
Demandé entre 7:30 et 22:00.

| Aujourd'hui | Proposé |
|---|---|
| Carrousel de 7 méthodes, V60 et Pour Over en double | Familles **Pour over / Espresso / Batch / Other**, puis le dripper avec son icône, celui du kit d'abord |
| « Out » | « Water » en filtre ; « Out » reste réservé à l'espresso |
| Champ Time en haut | Supprimé, calculé en bas (A6) |
| « Pre-infusion » | « Bloom » en filtre (« Floraison » en français) ; inchangé en espresso |
| Dernier versement affiché autrement | Même ligne que les autres, son % au même endroit |
| « Count the bloom » visible | Rangé dans Advanced, avec une phrase d'explication |
| Mouture en texte libre | Moulin + réglage (B5) |

- **Technique** : garder `BrewMethod` tel quel pour les données et ajouter le type de dripper (`BrewerType`, `Model/BrewerFamily.swift`) à la recette, en champ facultatif. Aucune recette existante à convertir.
- **À vérifier** : seconde part affichée 80 g alors que le reste affichait 20,5 g et 14 %. Probablement un arrondi (79,5 affiché 80). Non reproduit ; l'affichage doit garder le demi-gramme quand il existe.

### B5. Mouture : mon moulin et un nombre
- **Demandé** : 13:12–14:22. Changeable à tout moment, pour chaque recette, pas figé à l'ajout du café.
- **Solution** : moulin par défaut du kit prérempli ; toucher ouvre la liste du kit, puis tout le catalogue ; réglage dans l'unité du moulin, avec la plage conseillée affichée en repère. À réutiliser : `Design/GrindRail.swift`, `setup.preferredGrinder(for:)`.
- **Données** : la recette ne stocke que `grindLabel` (texte). Ajouter un réglage structuré facultatif (moulin + valeur) et continuer à écrire le texte pour les anciens builds.
- **Fini quand** : ZP6 et 5 clics se retrouvent identiques dans la recette, le chrono, It's done et l'historique.

### B6. Retrouver la recette qu'on vient d'enregistrer
- **Vu** : la recette de test enregistrée n'apparaît pas en haut de Mine ; les suggestions passent devant (`Recipes/RecipesScreen.swift:316-335`).
- **Solution** : mes recettes d'abord, la plus récente en tête ; suggestions en dessous.
- **À vérifier** : le glissement pour supprimer (l. 356) est posé hors d'une `List`, où iOS ne le prend normalement pas en charge.

## 5. Lot 8C : étapes et chrono

### C1. Les grammes du versement d'abord
- **Demandé** : « 80 g en 15 s = 130 g à 1:00 ». Aujourd'hui seul le cumul est affiché (`StepBuilderSheet.swift:588-595`).
- **Solution** : on saisit ce qu'on verse ; le cumul s'affiche dessous en petit (« 130 g on the scale »). Bascule g / % comme dans la répartition. Le stockage reste cumulé.
- **Conséquence** : modifier un versement décale les cumuls suivants, et le total est comparé à l'eau de la recette.

### C2. Numéroter les versements, pas les attentes
- **Vu** : le 3e versement porte le numéro 5 (`StepBuilderSheet.swift:484`).
- **Solution** : « Bloom », « Pour 2 », « Pour 3 ». Attentes et gestes ont une icône sans numéro. Mêmes noms dans l'éditeur, le chrono et It's done.
- **À trancher** : le bloom compte-t-il comme premier versement ? Voir D2.

### C3. Valve ouverte ou fermée
- **Demandé** : le point le plus différenciant selon Timour. Aujourd'hui il l'écrit en note (« 0:30 open switch »), et **le chrono n'affiche jamais les notes** des bloom, versements et attentes (`GuidedBrewView.swift:171-229`). Confirmé.
- **Solution** :
  - Une **sous-étape** légère dans une étape : action (Open valve / Close valve) + moment.
  - Termes génériques : Switch, Clever et autres. Proposée d'office si le kit contient un dripper à valve, sinon dans « More ».
  - État au départ dans la recette (ouverte ou fermée), rappelé avant de lancer.
  - Au chrono : l'état courant reste visible, et le changement s'annonce comme une étape, avec son et vibration.
  - It's done écrit « Valve open · 0:30 » au lieu d'une suite de Wait.
  - Même mécanisme ensuite pour Stir et Swirl à un moment précis.
- **Technique, important** : ajouter un **champ facultatif** à `RecipeStep`, `BrewStep` et leur synchronisation. **Ne pas** ajouter de cas à `StepAction` : un ancien build ne saurait pas le lire et la recette entière échouerait. Limite : un ancien build qui réenregistre la recette perdrait la valve.
- **Tout de suite, sans attendre le modèle** : afficher la note de l'étape au chrono.

### C4. Un chrono qui prévient
- **Demandé** : 23:15–26:30.
- **Solution** :
  - Ligne « suivant » complète : **quoi, quand, combien** : « Next: Pour 80 g at 0:45 ».
  - Compte à rebours sur les 5 dernières secondes de chaque étape.
  - Son court à −3 s et au changement, réglable, coupé par le mode silencieux. Aujourd'hui il n'y a que la vibration.
  - Barre au sens unique : elle **se remplit** pendant un versement au débit prévu, reste stable pendant une attente. Aujourd'hui elle descend en attente (l. 160-168), ce qui a dérouté.
- **À vérifier sur iPhone** : son avec écran verrouillé, musique en cours, Live Activity.

### C5. Actions disponibles
- Ajouter **Steep** (infusion) et **Drawdown** en filtre : les deux existent dans le modèle mais ne sont pas proposés.
- Rangée principale : Pour, Wait, Steep, Valve. Le reste dans « More ».

## 6. Lot 8D : autour

### D-1. La devise au Japon
- **Vu** : 32:39. Dégustation à Tokyo enregistrée £ 3,50, les autres en yens.
- **État du code** : la devise suit le pays du dernier lieu connu, et se corrige quand la position arrive (`Tastings/TastingFlow.swift`, `TastingComposeSheet.swift:142-145`). Le cas normal est donc couvert.
- **Hypothèses, dans l'ordre** :
  1. enregistrée avant que la position soit connue, avec le pays précédent ;
  2. « Taste again » recopie prix **et** devise de la tasse d'origine ;
  3. un « £ » lu sur la photo a remplacé la devise (`TastingComposeSheet.swift:791-797`).
- **Correction proposée** : le **pays du lieu choisi** passe avant la position du téléphone. Un symbole lu qui contredit le lieu devient une proposition à confirmer.
- **D'abord** : demander à Timour comment cette dégustation a été créée.

### D-2. Agrandir une photo de dégustation
- **Vu** : 36:46. La vignette ne réagit pas (`Tastings/TastingDetailView.swift:188-196`, confirmé).
- **Solution** : plein écran, pincer pour zoomer, balayer entre les photos, glisser vers le bas pour fermer.

### D-3. « Set up again » ajoute des doublons
- **Vu** : 38:43. Le kit passe de 9 à 10 pièces.
- **Cause (confirmé)** : `Setup/SetupFlowSheet.swift` ajoute toujours (`setup.add`) sans regarder l'existant. Une fonction qui réutilise la pièce existe déjà : `adopt` (`Store/SetupStore.swift:174`).
- **Solution** : utiliser `adopt`, l'équivalent pour l'eau et les filtres, et préremplir le parcours avec le kit actuel. Pour les doublons déjà créés : proposer une fusion, ne rien supprimer seul.

### D-4. Options avancées
- **Demandé** : 28:29–29:40.
- **Solution** : TDS et mesures pointues repliés sous **Advanced**, fermé par défaut. Chacun choisit ce qui remonte dans l'écran principal ; le choix est retenu. Une valeur déjà remplie reste toujours visible.

### D-5. Eau et accessoires structurés
- **Demandé** : 39:40–41:30, pour pouvoir analyser après coup.
- **Solution** :
  - Eau : PPM en premier, puis minéraux en gouttes par élément (ex. 3 magnésium, 1 calcium, 2 potassium), et un nom de recette d'eau.
  - Accessoires en accès rapide au moment d'infuser : WDT, Kruve, Melodrip, After Grind Shake.
- **Constat** : `WaterProfile` a déjà TDS, calcium, magnésium, sodium et bicarbonate. Il manque le potassium et un dosage par gouttes ; `additiveDose` est du texte libre.

### D-6. Catalogue de drippers
- **Demandé** : 38:33–38:55. Plus de modèles, regroupés en **Cone / Flat / Special** (UFO…). Base : `docs/drippers-seed.csv`.

### D-7. Petits défauts vus, non évoqués
- « &amp;amp; » affiché dans un nom de dégustation : l'entité HTML n'est pas décodée. Aucun décodage trouvé dans l'app. À corriger à l'import et sur les noms existants.
- « Process/ *EL5iz: Traditional Washed » : reste de lecture de photo.
- « UFO UFO V03 » : marque répétée devant le modèle.
- Filtre « Hario V60 » proposé sur un dripper UFO après choix d'une recette. Hypothèse : filtre par défaut de la recette et non du dripper.

« Rinse 150 g » n'est pas un défaut : c'est la règle de rinçage pour un cône (`Process/RinseRule.swift`), égale par hasard à l'eau de cette recette.

## 7. Plus tard

- **UI** : densité des écrans, champs presque invisibles, mots coupés (« Mediu/m », « Coars/e »), harmonisation.
- **Radar comparé** (36:14) : seconde couleur pour la forme précédente. Peu coûteux, peut être avancé.
- **Collection** (42:16–43:30) : cafés regroupés par torréfacteur, lieu ou origine en piles qui s'ouvrent, seulement quand il y en a beaucoup.
- **Dégustations** (43:32–44:07) : dossiers Places / Coffees avec photo du lieu.
- **IA** (30:49–32:18) : s'appuyer sur 2 ou 3 courbes d'extraction pour dire « deuxième versement un peu tôt ». Dépend des documents de Timour et de C1–C3 : sans versements et valve structurés, l'IA n'a rien à lire.
- **V2** : comparer un réglage entre moulins.

## 8. Ordre de réalisation

1. **A1, A2, A8** et l'affichage des notes au chrono. Petits, indépendants, effet immédiat.
2. **A3, A4** : `TimeField` et règles de clavier.
3. **A5, A6, A9** : temps et quantités des étapes. Avant tout nouvel écran d'étapes.
4. **A7 et B5** : mouture.
   → **Build pour Timour.** Il refait la même recette qu'en appel.
5. **B1, B2, B6**, puis **B3, B4**.
6. **C1, C2, C5**, puis **C3, C4**.
   → **Build pour Timour**, avec un Switch.
7. **D-1 à D-7**, dans n'importe quel ordre, en parallèle si besoin.

Dépendances : B2 réutilise l'éditeur corrigé en A5 ; C4 annonce la valve de C3 ; B4 a besoin de A6 et B5.

### Tests
- **Unitaires** : temps saisis, insertion et décalage d'étapes, lecture de mouture, changement de méthode aller-retour, passage d'étapes au chrono, lecture d'une ancienne recette sans les nouveaux champs.
- **Simulateur** : défilement en partant de chaque compteur (A1), qu'un test unitaire ne prouve pas.
- **iPhone** : son, écran verrouillé, une vraie infusion complète.
- **Captures de référence** : StepBuilder, How much?, chrono et It's done seront à réenregistrer.

### Recette d'acceptation : celle de l'appel
15 g, 150 g d'eau, ZP6 à 5 clics, valve fermée au départ, ouverte à 0:30, trois versements, fin à 2:00.
Elle doit pouvoir se créer sans retaper un temps, se suivre à l'heure, et se relire à l'identique dans It's done.

## 9. Décisions prises

Validées par JB. D2 reste à faire confirmer par Timour à l'usage.

| # | Question | Décision |
|---|---|---|
| D1 | Supprimer tout à fait le glissement sur les chiffres ? | Oui. Taper et − / + suffisent |
| D2 | Le bloom compte-t-il comme versement 1 ? | Non : « Bloom », puis « Pour 1 », « Pour 2 » |
| D3 | Valve : sous-étape ou étape à part ? | Sous-étape avec un moment précis |
| D4 | Allonger une étape décale-t-il la suite ? | Oui, toujours |
| D5 | Son activé par défaut ? | Oui, sauf mode silencieux |
| D6 | Choisir par dripper ou par méthode ? | Famille puis dripper ; la méthode est déduite |

## 10. À demander à Timour

1. Les graphiques d'extraction dont il a parlé.
2. Comment la dégustation à £ 3,50 a été créée.
3. Son vocabulaire : bloom et numéros de versements (D2).
4. Deux ou trois de ses recettes Switch réelles, pour tester C3.
5. Un essai de Live, jamais utilisé par appréhension : qu'est-ce qui le retient ?
6. Les cafés japonais prêts à tester (environ 5) : attendre le build de l'étape 6, pas avant.
