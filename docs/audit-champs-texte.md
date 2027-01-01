# Audit des champs texte libres

État au moment de « Taste again ». Rien de cette liste n'est implémenté dans ce lot, à part le placeholder de la note de tasting, qui est le point 3 du retour.

Kohi a deux sortes de texte libre. Le texte qui décrit un café ou un geste, et que l'app pourrait relire pour comparer ou chercher. Le texte qui sert de mémoire ou de mesure, et qui n'a pas à alimenter le produit.

## Ce qui est saisi, et ce qui est relu

| Champ | Où | Stocké | Relu |
| --- | --- | --- | --- |
| Note de tasting | `TastingFlow` (Anything to remember) et `TastingComposeSheet`, sous « Note to self » | `Tasting.note` | Fiche et ligne de liste. Pas la recherche, pas les filtres, pas Compare, pas Ask |
| Méthode « Other » | `TastingMadeFields` | `Tasting.methodNote`, seulement si la méthode reste Other | La ligne de méthode, telle quelle. Jamais rapprochée de `TastingMethod(word:)` |
| Nom, torréfacteur, origine, process, variété, ferme | Fiche de tasting et fiche de carte | `TastedCoffee` (copie figée) et `CoffeeCard` | Recherche de la grille (la carte seulement). Suggestions de lexique à la frappe, sans réécrire ce qui est enregistré |
| Notes du paquet | Même fiches, en chips | `tastingNotes` | Roue des arômes via `FlavorMatcher`, recherche de la grille |
| Note de brew | `AfterBrewSheet`, « Comment » | `Brew.notes` | `TastingIntent` (« Understood »), diagnostic, préremplissage du brew suivant, Compare |
| Transcription vocale | Même écran, « What you said » | Repliée dans `Brew.notes` ; l'audio part dans `DictationArchive` | Écarts (`NarrationDeviation`), puis la note de brew |
| Commentaire Narration compare | `NarrationCompareSheet` | Colonne `comment` de `narration_trials` | La boucle de mesure, pas l'app |
| Commentaire du feedback IA | `AIFeedbackScale` | `AIFeedback.comment`, synchronisé | La boucle de mesure, pas l'app |
| Question Ask | `AskSheet` | Envoyée au modèle avec un topic et, depuis Compare, un résumé | Pas relue comme une note |
| Note perso de la carte | `CardEditSheet` | `CoffeeCard.personalNotes` | L'onglet de la fiche. Absente de la recherche |
| Notes de recette | Affichées dans `RecipeDetailSheet`. Pas de champ : Kohi les écrit en ajustant une recette (« Adjusted from … ») | `Recipe.notes` | Le filtre de torréfaction cherche le libellé dans le nom et dans ces notes. Une étape ne compte pas |
| Note d'étape | Constructeur de recette | `RecipeStep.note` | L'écran de brew et la fiche de recette |
| Notes d'équipement, d'eau, de calibration | Fiches Setup | `Equipment.notes`, `WaterProfile.notes`, `GrindCalibration.note` | Seulement en rouvrant la fiche. Équipement et eau sont synchronisés |
| Lieu tapé à la main | `WhereSheet` | `Place` puis `PlaceNotes.customPlaces` | Le sélecteur de lieu, la fois d'après |

La note de brew est le seul champ dont le texte change la suite. `TastingIntent` y repère acidité, corps, amertume, puis le diagnostic et le brew suivant s'en servent. Le reste est affiché, ou sert à mesurer le modèle.

## Propositions

Par ordre. Les trois premières servent le cas de Timour : comparer deux tasses du même café.

1. **Arômes dans la note de tasting.** Pendant la frappe, proposer des chips avec `FlavorMatcher`, comme pour les notes du paquet. La note reste le texte. Les chips s'ajoutent à `flavors`, que Compare et le radar lisent déjà. Ne pas faire passer cette note par `TastingIntent` : son lexique décrit des défauts d'extraction (« sour », « thin », « manque de douceur »), pas un geste de barista. Sur une note de café il resterait vide, ou il proposerait une correction de mouture hors sujet.

2. **Les notes d'une série, côte à côte.** « Other cups of this coffee » reprend la ligne de liste, donc la note y est déjà, tronquée à deux lignes. Un écran de série qui aligne date, lieu, méthode, note et arômes rend la comparaison lisible sans ouvrir chaque fiche. Le lien `firstTastingID` donne la série ; le texte n'a pas à être parsé pour ça.

3. **Chercher dans la note.** La recherche de la grille (`GridScreen`) couvre le nom, l'origine, le process et les notes du paquet. Elle ignore `personalNotes`, et elle ne voit pas les tastings. Ajouter la note perso au prédicat des cartes. Pour les tastings, un filtre ou une recherche sur `Tasting.note` et le nom du café, avec la même clé que `SeedPlace.fold` : « sidra » et « Sidra » sont déjà le même café pour le placeholder et le radar, mais les filtres de tastings comparent le torréfacteur et le lieu en minuscules simples, et ignorent le pays et le process.

4. **« Other » qui est en fait une méthode connue.** À l'enregistrement, si `TastingMethod(word:)` reconnaît `methodNote`, proposer le chip (V60, batch, espresso) au lieu de garder le texte. Le texte reste si rien ne correspond : un dripper hors liste est une info, pas une erreur.

5. **Ask lit la note de la fiche d'où on l'ouvre.** Aujourd'hui Ask reçoit la question, le nom du café depuis la fiche, et un résumé depuis Compare. Depuis une tasting ou un brew, passer `Tasting.note` ou `Brew.notes` dans le `context` qui existe déjà. Ne pas y joindre les notes d'équipement, d'eau ou de calibration : ce sont des mémos de setup, pas le sujet de la question.

6. **Le filtre de torréfaction des recettes dépend de la prose.** `RecipeFilterState.matches` cherche le libellé de torréfaction dans le nom et dans `Recipe.notes`. Une torréfaction écrite seulement dans une note d'étape est invisible. Tant qu'il n'y a pas de champ dédié, le garder, et ne pas compter sur les notes d'étape pour filtrer.

À laisser tels quels : la transcription vocale, le commentaire de Narration compare, le commentaire du feedback IA. Ils sont relus par la boucle qui mesure le modèle. Les notes d'équipement, d'eau et de calibration restent la mémoire de la fiche.

## Claviers, champ par champ (lot 8, 1er janvier 2027)

Règle unique, portée par `Design/KeyboardBar.swift` : barre **Previous / Next / Done** au-dessus de chaque clavier, et faire défiler ou toucher la page à côté d'un champ ferme le clavier (`closesKeyboardOnTap()`). Essayé au simulateur sur la création de recette, les étapes et How much? ; les autres écrans sont vérifiés par le code. Exception : sur le chrono, toucher fait avancer l'étape. Les écrans en `StepFlow` l'ont d'office, à condition d'être dans un `NavigationStack` : sans lui SwiftUI n'affiche pas la barre, d'où `hostsKeyboardBar()` sur Brew, l'ajout d'une dégustation et la comparaison de narration ; les autres appellent `keyboardDoneButton()`. Next saute aussi vers les compteurs et les temps fermés. `Lot8KeyboardTests/everyScreenWithAFieldHasTheBar` échoue si un écran à champs oublie la barre.

| Champ | Composant | Écrans | Clavier | Prev / Next / Done | Défiler ferme |
| --- | --- | --- | --- | --- | --- |
| Dose, eau, ratio, température, parts, TDS, minéraux, prix, poids | `RollingCounter` | How much?, création et édition de recette, It's done, matériel, eau, fiche café | entier : numérique ; sinon décimal | oui | oui |
| Temps d'étape, de valve, temps total | `TimeField` | Étapes, It's done | numérique, « 130 » donne 1:30 | oui | oui |
| Mouture sur la glissière | `GrindRail` | It's done | décimal | oui | oui |
| Plage de mouture (low, high) | `EquipmentSheet` | Matériel | décimal | oui | oui |
| Nom, marque, modèle, origine… | `TextRow` (`FormField`) | Setup, matériel, filtre, eau, torréfacteur, fiche café, recette | texte | oui | oui |
| Recherche du catalogue | `CatalogPicker` | Setup, matériel, kit, moulin d'une recette | texte | oui | oui |
| Notes du paquet | `TagField` | Fiche café | texte, Return = Done | oui | oui |
| Recherche d'arômes | `FlavorPicker` | It's done, dégustation | texte | oui | oui |
| Note perso | `CardEditSheet` | Fiche café | texte, plusieurs lignes | oui | oui |
| Recherche d'un lieu | `PlaceSearchView` | Lieu | texte | oui | oui |
| Nom et adresse d'un lieu | `WhereSheet` | Lieu | texte, Return = Next puis Done | oui | oui |
| Café, torréfacteur, pays, arômes, méthode « Other » | `TastingFields` | Dégustation | texte | oui | oui |
| Note de dégustation | `TastingNoteField` | Dégustation | texte, plusieurs lignes | oui | oui |
| Commentaire, transcription | `AfterBrewSheet` | It's done | texte, plusieurs lignes | oui | oui |
| Commentaire de comparaison | `NarrationCompareSheet` | Après une narration | texte, plusieurs lignes | oui | oui |
| Notes de matériel et d'eau | `EquipmentSheet`, `WaterSheet` | Setup | texte, plusieurs lignes | oui | oui |
| Question | `AskSheet` | Ask | texte, Return = Send | oui | oui |
| « What would have helped? » | `AIFeedbackScale` | Ask, Compare, recette, lecture d'un brew | texte, plusieurs lignes | oui | oui |
