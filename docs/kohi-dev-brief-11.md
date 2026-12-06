# Kohi — Dev brief #11 : la surface comme token, le passeport, les réglages repliés

**Statut** : prompt pour Cursor, version 11.0 · **Date** : 6 décembre 2026 · **Owner** : JBK (jbk studio)
**Source** : voiceover JBK du 6 décembre sur l'écran de réglages, quatre références Bencho (`route-covered`, `pill-accordion`, `stories`, `path-panel`), une capture du passeport Flighty et sa planche de tampons, la capture de `ProfileSheet` sur *YOUR KIT*. Canevas d'alignement : `canvases/reglages-passeport.canvas.tsx`.
**À lire avant** : `design-system.md` (**§3 Couleur**, **§7 Surfaces** — *Archive (papier)*, *Profil*, *Scan (obscur)* —, §4 *Modificateur `catalogueLabel()`*, §5 *Springs*), `kohi-dev-brief-10.md` (§0, la règle d'affordance), `Design/Palette.swift`, `Design/Typography.swift`, `Motion/Motion.swift`, `App/CardLook.swift`, `App/AppEnvironment.swift`, `App/RootView.swift`, `App/KohiApp.swift`, `Setup/ProfileSheet.swift`, `Setup/SetupRow.swift`, `Setup/KitRow.swift`, `Setup/SetupFlowSheet.swift`, `Design/StepFlow.swift`, `Design/OriginStickerImage.swift`, `Process/OriginCode.swift`, `Edit/TasteRadar.swift`.

**11.0 — choix faits dans ce brief, confirmés par JBK** :

1. **Les deux sols partent en prod.** Papier et encre vivent côte à côte derrière un token transverse, pas derrière un drapeau local au passeport. L'intention est de réutiliser le sol ailleurs dans l'app.
2. **L'encre est le défaut.** Une installation neuve voit le passeport sur fond sombre. Le papier reste atteignable depuis le banc d'essai.
3. **Le nom est demandé à l'onboarding**, en quatrième question, et il est sautable comme les trois autres. Le passeport doit donc savoir se présenter sans nom.
4. **Les douze sections deviennent cinq zones.** Affichage et développeur partent en bas sous un label *Test bench*, atténués, parce qu'ils ne survivront pas à la v1.
5. **Le kit passe en rail**, sans lecture automatique. Les six rangées *Add a …* se replient en une page finale unique.

---

## 0. Cadre

Lot structurant. Il commence par un chantier **invisible** — un token qui ne change aucun pixel — et c'est précisément ce qui rend les six autres bon marché. Rien ici n'ajoute d'appel réseau ni de modèle.

| # | Type | Quoi | Fichiers principaux |
|---|---|---|---|
| 1 | Fondation | `Surface` : le sol comme token, lu dans l'environnement | `Design/Surface.swift` (nouveau), `Typography.swift`, `AppEnvironment`, `RootView` |
| 2 | Nouveau | Le passeport : carte, globe, tampons, chiffres, fait du jour | `Profile/` (nouveau dossier), `ProfileSheet` |
| 3 | Amélioration | Le nom, quatrième question de l'onboarding | `SetupFlowSheet`, `SetupStore`, `Strings` |
| 4 | Restructuration | Les cinq replis et le banc d'essai | `Setup/SettingsFold.swift` (nouveau), `ProfileSheet` |
| 5 | Amélioration | Le kit en rail | `Setup/KitRail.swift` (nouveau), `ProfileSheet` |
| 6 | Correction | Le rang est son contrôle : On / Off devient un interrupteur | `ProfileSheet`, `LiquidToggle` |
| 7 | Suite, **hors lot** | Le scan adopte `Surface.ink` | `Scan/` (7 fichiers) |

**Ce que ce lot ne fait pas** : l'écran *All coffee stats* (la rangée existe, elle ne mène nulle part et le dit), l'import / export (toujours *soon*), la sync, le rendu des fiches, le parcours de brew. Aucun nouveau modèle, aucun nouveau champ sur `CoffeeCard`.

---

## 1. `Surface` : le sol comme token

### 1.1 Constat

`Palette.swift` s'ouvre sur une promesse : « The whole app lives on warm paper. Every colour in Kohi comes from here. » Et `design-system.md` **§7** nomme déjà deux surfaces en prose — *Archive (papier)* et *Scan (obscur)*.

Dans le code, la seconde n'existe pas. Le flux de scan tourne bien sur `Palette.scanBackdrop`, mais il se peint avec **40 appels `.white` codés en dur répartis sur 7 fichiers**, à **neuf opacités ad hoc** : `0.12`, `0.16`, `0.4`, `0.55`, `0.7`, `0.75`, `0.8`, `0.85`, `0.9`. Le blanc y est du blanc pur, alors que l'archive n'utilise jamais de blanc pur — son papier est chaud.

Autrement dit : Kohi a deux sols, les décrit dans son design system, et n'en a jamais écrit qu'un. Le passeport n'introduit pas une exception ; il rend nécessaire ce qui manquait déjà.

### 1.2 Le type

Nouveau `Kohi/Design/Surface.swift`. Six rôles, pas un de plus.

```swift
import SwiftUI

/// A ground to draw on, with every role the catalogue needs already resolved
/// for it. Kohi has two and has never named either: the paper the archive
/// lives on, and the ink the camera runs over. Naming them lets one row, one
/// label or one rule be laid on either without knowing which.
///
/// This is not a theme engine and it is not dark mode. Two grounds, six roles.
/// `Palette.primary` and `Palette.secondary` stay out: they identify brew A
/// and brew B and say nothing about a ground.
struct Surface: Equatable, Sendable {
    /// The ground itself.
    let field: Color
    /// A sheet laid on the ground: a card, the passport.
    let raised: Color
    /// A recess cut into it: a fold, a RollingCounter, a RollingPicker.
    let well: Color
    /// Text that carries.
    let ink: Color
    /// Catalogue labels and captions.
    let inkMuted: Color
    /// Every rule in the app, at 1 pt.
    let hairline: Color
    /// True when the ground is dark. Read only by chrome that must branch:
    /// the status bar, a ProgressView tint, a shadow that would not show.
    let isDark: Bool

    /// Today's archive, unchanged. Every value is the one `Palette` already has.
    static let paper = Surface(
        field: Palette.paper,
        raised: Palette.paperShade,
        well: Palette.well,
        ink: Palette.ink,
        inkMuted: Palette.inkMuted,
        hairline: Palette.hairline,
        isDark: false
    )

    /// The ground the camera already runs on, written down at last. The text
    /// is warm paper, never pure white: the archive has no pure white in it.
    static let ink = Surface(
        field: Palette.scanBackdrop,
        raised: Color(red: 0.110, green: 0.102, blue: 0.090),
        well: Palette.paper.opacity(0.06),
        ink: Palette.paper,
        inkMuted: Palette.paper.opacity(0.52),
        hairline: Palette.paper.opacity(0.14),
        isDark: true
    )
}
```

### 1.3 Comment il se lit

```swift
extension EnvironmentValues {
    @Entry var surface: Surface = .paper
}
```

Le défaut `.paper` est ce qui rend l'étape gratuite : **tout écran existant garde ses couleurs sans une seule modification**.

`catalogueLabel(missing:)` doit cesser d'appeler `Palette.inkMuted` en dur. Une extension `View` ne peut pas lire l'environnement, donc elle devient un `ViewModifier` — `ScalingCatalogueLabel` en est déjà un dans `Typography.swift`, il y a un patron à suivre. Même traitement pour `Palette.hairline` dans `SetupRow`, `CatalogueRow` et `FieldGroup`.

### 1.4 Comment il se pose

Deux usages, deux modificateurs. La distinction compte : le passeport est une **région** sombre dans une page claire, le scan est un **écran** entier.

```swift
extension View {
    /// Lays this view on a ground: every child reads it, and the ground is
    /// painted behind. For a region inside a screen — a card, a block.
    func surface(_ s: Surface) -> some View {
        environment(\.surface, s).background(s.field)
    }

    /// The same for a whole screen: the ground runs under the safe area and
    /// the system chrome follows it.
    func surfaceScreen(_ s: Surface) -> some View {
        environment(\.surface, s)
            .background(s.field.ignoresSafeArea())
            .colorScheme(s.isDark ? .dark : .light)
    }
}
```

**Attention, `KohiApp.swift:12` pose `.preferredColorScheme(.light)` sur la scène entière.** Tant qu'il est là, `surfaceScreen` ne pourra pas faire suivre la barre d'état. Ce lot n'y touche pas : le passeport est une région, il n'a pas de chrome système à l'intérieur, donc `surface(_:)` suffit. C'est l'étape 7 — le scan — qui devra lever ce `preferredColorScheme` et le remplacer par le sol. Noté ici pour que la dette soit écrite plutôt que découverte.

### 1.5 La préférence

Patron exact de `CardLookStore` (`App/CardLook.swift`) : `@Observable`, `@MainActor`, `UserDefaults` en write-through sur `didSet`, `init(defaults:)` pour que les tests puissent injecter une suite isolée.

```swift
@MainActor
@Observable
final class SurfaceStore {
    static let passportKey = "display.passportSurface"

    private let defaults: UserDefaults

    /// Ink is what a fresh install sees. Paper stays reachable from the bench.
    var passport: Surface.Name {
        didSet { defaults.set(passport.rawValue, forKey: Self.passportKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        passport = Surface.Name(rawValue: defaults.string(forKey: Self.passportKey) ?? "") ?? .ink
    }
}
```

`Surface.Name` est un `enum String { case paper, ink }` avec `var surface: Surface`, parce qu'une `Color` n'est pas `Codable` et qu'on ne persiste jamais un sol, seulement son nom.

**Câblage** (trois endroits, le patron de `AppEnvironment.swift` l'explique) : `@State private var surfaces = SurfaceStore()` dans `RootView`, un champ `surfaces` sur `AppEnvironment`, et `.environment(env.surfaces)` dans `appEnvironment(_:)`. Les quatre présentateurs de `ProfileSheet` (`GridScreen`, `RecipesScreen`, `CardDetailView`, `RecipeDetailSheet`) passent déjà `.appEnvironment(appEnvironment)` : rien à changer chez eux.

### 1.6 Garde-fou

Un test épingle `.paper` sur les valeurs `Palette` actuelles, rôle par rôle. Il n'a l'air de rien et c'est le seul filet contre une dérive silencieuse le jour où quelqu'un retouchera `Palette`.

---

## 2. Le passeport

### 2.1 Constat

L'écran s'appelle le profil et ne dit nulle part qui tu es ni ce que tu as bu. Pendant ce temps, `OriginStickers.xcassets` contient **42 vignettes de pays et 5 sceaux de process**, indexées par code ISO via `OriginStickerImage.assetName(country:process:)`, et elles ne servent qu'au dos des fiches.

### 2.2 La carte

Nouveau dossier `Kohi/Profile/`. La carte est posée en haut de `ProfileSheet`, avant le premier repli, et elle établit son propre sol : `.surface(surfaces.passport.surface)`, corner 18, padding 20 / 16.

```
┌─────────────────────────────────────────┐
│ KOHI PASSPORT                    SINCE  │
│ Jean-Baptiste               MARCH 2025  │
│                                         │
│   ╭───────╮     CUPS        ORIGINS     │
│   │ globe │     148         11          │
│   │       │     ROASTERS    PLACES      │
│   ╰───────╯     23          17          │
│ ─────────────────────────────────────── │
│ Ethiopia is a quarter of your shelf.    │
│                                         │
│ MOST DRUNK                              │
│ ⬡ ⬡ ⬡ ⬡ ⬡ ⬡ ⬡                           │
│ ─────────────────────────────────────── │
│ All coffee stats                      › │
└─────────────────────────────────────────┘
```

Le titre est en SF 25 semibold, **pas en Angusta** : §7 *Profil* dit « pas de titre Angusta » et la règle tient. Sans nom, la carte titre sur l'archive — « 42 coffees » — plutôt que de laisser un trou.

### 2.3 Les chiffres

`PassportStats`, un `struct` avec un `static func make(from:…)`, sur le modèle de `CardProfileData.make(from:tasted:)` qui existe déjà. Quatre chiffres seulement : au-delà, la carte cesse de se lire d'un coup.

| Chiffre | Source | Sous-ligne |
|---|---|---|
| Cups | `cards[].brews.count` + `looseBrews.brews.count` | « N out of home » depuis `TastingStore` |
| Origins | `Set(cards.map(\.country))` non vides | « of 42 on file » (`OriginCode.allCodes.count`) |
| Roasters | `Set(cards.map(\.roaster))` non vides | « across N countries » via `RoasterStore` |
| Places | `PlaceKey.group(tastings)` | « in N cities » |

L'archive fait quelques dizaines de fiches : le calcul est direct, pas de cache. Il est refait à l'ouverture de la feuille, pas à chaque rendu — `@State` posé dans un `.task`.

### 2.4 Le globe

`Kohi/Profile/CoffeeGlobe.swift`. C'est la traduction de `route-covered` : chez Bencho une montagne est une carte de hauteurs tranchée en courbes de niveau, dressée dans une couronne de boussole. Kohi n'a pas de sommet, mais il a un relief — **la ceinture du café**, la bande entre les deux tropiques d'où vient chaque sachet.

Un `Canvas` SwiftUI, exactement comme `TasteRadar` : les tracés dans le `Canvas`, rien d'autre. Projection orthographique, le regard posé à 16° de latitude pour que la ceinture tombe au centre.

```
x = R·cos(lat)·sin(Δlon)
y = R·(cos(φ₀)·sin(lat) − sin(φ₀)·cos(lat)·cos(Δlon))
z = sin(φ₀)·sin(lat) + cos(φ₀)·cos(lat)·cos(Δlon)     visible si z ≥ 0
```

Quatre couches, toutes en `surface.ink` à des opacités décroissantes : la couronne de crans (tous les 5°, plus hauts aux quatre points), le limbe, les parallèles tous les 10° (0.46 dans la ceinture, 0.15 au-delà — ce sont les courbes de niveau), les méridiens tous les 20° à 0.13, puis **les tropiques à ±23,5° en pointillés 1,4 pt** : la tranche où pousse tout ce qu'il boit.

Les balises sont les pays de l'archive, rayon `2.1 + min(3.2, bags × 0.26)`, et elles s'effacent en passant derrière (`opacity = 0.22 + z × 0.52`). Appuyer sur un tampon amène le pays de face : c'est le geste de la balise de Bencho, inversé.

**Mouvement.** Dérive lente, 7°/s, via `TimelineView(.animation)`. Le doigt gagne : après un `DragGesture`, le globe reste où on l'a laissé 1,5 s avant de repartir. Un tampon tapé déclenche un ressort `Motion.gentle` vers la longitude du pays, par le chemin court, puis deux secondes de pose.

**Reduce Motion** : pas de dérive, le globe est posé sur la longitude du pays le plus bu et le drag reste disponible. Et la `TimelineView` doit être `paused` quand la feuille n'est pas à l'écran — une boucle 60 i/s derrière un écran de réglages n'a aucune excuse.

### 2.5 Les tampons

`Kohi/Profile/OriginStamp.swift`. Les 42 vignettes existantes sont en quadri et texturées : superbes au dos d'une fiche, trop lourdes à onze sur une page de réglages. Le passeport demande **leur autre état** — un trait, une encre, le pays écrit dedans. Même catalogue, même clé ISO, autre rendu. C'est le seul dessin à produire de tout le lot.

Cinq silhouettes (bouclier, octogone, cercle, banderole, losange), un double filet 3 pt / 1,2 pt, le nombre de sachets sous le code, et une rotation de quelques degrés pour que la planche ait l'air tamponnée plutôt que posée.

**Écart constaté à l'implémentation.** Le nom du pays était prévu *dans* le tampon. Posé dans une silhouette de 58 pt il tombe autour de six points sur verre — illisible — et « Guatemala » traverse les contours étroits. C'est le code ISO qui va à l'intérieur, en 27 pt dans la boîte de 100, et le nom qui passe dessous en `Typography.tag`. Un vrai tampon porte un code, pas une phrase.

**La silhouette doit être stable d'un lancement à l'autre.** `hashValue` ne l'est pas en Swift. On dérive l'index d'une somme des scalaires Unicode du code ISO :

```swift
let index = iso.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Shape.allCases.count
```

Opacité par fréquence : `0.34 + (bags / maxBags) × 0.42`, pleine encre pour le pays sélectionné. Sept tampons au maximum, les plus bus d'abord.

### 2.6 Le fait du jour

`PassportFacts`. Un fait tiré à chaque ouverture, jamais deux fois le même d'affilée — le dernier index montré va dans `UserDefaults`.

| Fait | Calculable aujourd'hui |
|---|---|
| « Ethiopia is a quarter of your shelf — 11 bags out of 42. » | oui |
| « The V60 carries 62 % of your cups. The Moka makes nine. » | oui |
| « 23 roasters on file. The newest is Belleville, nine days ago. » | oui |
| « Sunday morning is your slot: 38 % of your brews. » | oui |
| « 17 places visited. Most revisited: Café Lomi, six times. » | oui |
| « Your cup grows at 1,740 m on average. » | **non** — demande `CoffeeCard.altitude` |
| « You grind two clicks finer than you did in January. » | **non** — demande un historique |

**Les cinq premiers partent, les deux derniers attendent.** Un fait ne doit jamais retenir la carte.

Un fait dont la donnée manque ne s'affiche pas : il est retiré du tirage, pas rendu avec un trou. Sous une archive vide, la carte entière se tait et `ProfileSheet` ouvre directement sur les replis — la règle d'affordance du lot 10 vaut ici aussi : rien ne disparaît sur une condition calculée sans dire pourquoi, donc la carte vide est remplacée par une ligne qui invite à scanner un premier sachet.

### 2.7 La rangée du bas

« All coffee stats › » est posée mais **ne mène nulle part dans ce lot**. Elle doit donc le dire plutôt que d'ouvrir une feuille vide : désactivée, avec le tag `soon`, comme les rangées d'import / export le font déjà dans `ProfileSheet`.

C'est aussi là, et pas sur la carte d'en-tête, que vivra plus tard l'équivalent du bouton *play* de `route-covered` : parcourir l'archive dans l'ordre où elle s'est faite, chaque pays s'allumant à sa première fiche.

---

## 3. Le nom, quatrième question de l'onboarding

### 3.1 Constat

Rien dans l'app ne demande comment tu t'appelles. `SetupFlowSheet` pose trois questions — *How do you brew?*, *What do you grind with?*, *What water?* — après une porte d'entrée *Bring what you have*.

### 3.2 Le changement

Une quatrième étape, posée **avant** les trois autres : elle est la seule à ne rien demander sur le matériel, et elle donne au passeport de quoi titrer dès la première ouverture.

- `Stage` gagne un `case name` entre `.entry` et `.brew`, avec `questionNumber = 1` ; `brew`, `grind`, `water` passent à 2, 3, 4.
- **`SetupFlowSheet.swift:160` code `StepProgress(step: number - 1, total: 3)` en dur. Il passe à `total: 4`.** C'est la ligne qu'on oublie.
- `skip()` : `.name` → `.brew` sans rien écrire. `next()` : `commitName()` puis `.brew`.
- Question : « What should we call you? », un `TextRow` seul, `nextEnabled` toujours vrai — un nom est facultatif.
- Le nom va sur `SetupStore` (déjà persisté en JSON), pas dans `UserDefaults` : c'est une donnée de l'utilisateur, pas une préférence d'affichage.

Les libellés vont dans `Copy` (`App/Strings.swift`), comme tout le reste : un test de vocabulaire grep ce fichier.

---

## 4. Les cinq replis

### 4.1 Constat

`ProfileSheet.body` empile **12 sections et une cinquantaine de rangées** sur un seul niveau, dans l'ordre où elles ont été écrites. Trois choses coûtent cher :

- **Six rangées *Add a …***, une par type de matériel, y compris bouilloires, balances et accessoires que JBK ne possède pas. C'est le motif le plus répété de l'écran, et il parle de ce qui n'existe pas.
- **Le débogage à hauteur d'yeux.** `Display` arrive en cinquième position, avant la calibration et le compte ; `Developer` juste derrière. Deux sections qui ne survivront pas à la v1 occupent le milieu de la page.
- **Deux listes d'interrupteurs voisines.** `Features` et `Experimental AI` ont la même forme — titre, On / Off, phrase de repli — et se suivent sans rien pour les distinguer. Treize rangées identiques.

### 4.2 Le composant

`Kohi/Setup/SettingsFold.swift`. C'est `pill-accordion` de Bencho, traduit : on garde le mouvement, on change le corps.

Kohi n'a pas de pilule — il a des filets et des labels monospace. Le rang **reste un filet**, et ce qui s'ouvre est **un puits** (`surface.well`, corner 8 comme `FieldGroup`), pas une carte posée par-dessus : un réglage est une entaille dans le papier. Le `+` / `×` de Bencho devient le chevron 8 pt semibold que `accountRow` utilise déjà, pivoté de 90°.

Ressort : **`Motion.unfold`** (response 0.38, damping 0.63 — « a small overshoot that reads as paper opening, then still », c'est littéralement écrit pour ça), avec les nombres de `Motion.Unfold` : `scaleY` 0.72 au départ, `lift` −10, `rowStagger` 0.04 sur les rangées. Un seul repli ouvert à la fois ; ouvrir le suivant referme le précédent.

Signature, alignée sur `SetupSection` :

```swift
SettingsFold(title: "My kit", tag: "8 pieces · 2 defaults", isOpen: $open, id: .kit) { … }
```

### 4.3 Le regroupement

| Aujourd'hui | Devient | Pourquoi |
|---|---|---|
| Your kit · Filters · Water · Defaults | **My kit** | Le kit passe en rail ; les six *Add a …* se replient en une page finale |
| Grind · Set up again | **Calibration** | Le convertisseur et le parcours d'installation sont le même sujet : accorder le matériel |
| Features · Experimental AI | **Intelligence** | Deux listes voisines de même forme, un seul repli ; les drapeaux produit passent en sous-ligne |
| Account · Import & export | **Account & data** | Ce qui sort du téléphone ou y revient |
| Display · Developer | **Test bench** | En bas, atténué. Hors de la version finale, et ça se voit |

L'ordre répond à « à quelle fréquence j'y reviens » : le matériel change une fois par mois, la calibration une fois par saison, l'intelligence une fois, le compte jamais.

Le **banc d'essai** porte aussi le sélecteur de sol du passeport (*Paper* / *Ink*, deux `CatalogueMark`), ce qui est exactement ce à quoi sert un banc. `#if DEBUG` reste autour du seul repli *Developer*.

Filtres et eau restent sous *My kit* pour ce lot. Ce sont des consommables et pas du matériel ; si ça gêne à l'usage, ils prendront leur propre repli — mais pas avant d'avoir été vus en place.

---

## 5. Le kit en rail

### 5.1 Constat

Huit pièces, une par rangée, avec six rangées d'ajout intercalées : **vingt rangées avant d'atteindre les filtres**.

### 5.2 Le composant

`Kohi/Setup/KitRail.swift`, d'après `stories` de Bencho : une barre segmentée, une page par segment, on tape un bord pour avancer.

**L'adaptation qui compte : pas de lecture automatique.** Chez Bencho une page passe toute seule au bout de trois secondes. Un réglage ne défile pas — on perdrait la pièce qu'on regardait. La barre segmentée est conservée **pour ce qu'elle dit** — où tu es, combien il y en a — mais elle ne minute rien. Reste le geste : balayer, taper un bord, et *Edit* ouvre l'`EquipmentSheet` qui existe déjà.

Une page : le glyphe `EquipmentGlyphView` en 30 pt, le `kind` en `catalogueLabel` à droite, le nom en SF 19 medium, le détail en `Typography.tag`, puis *Edit* et *Default for*. Transition `Motion.snappy`, offset 10 pt dans le sens du balayage.

La **dernière page est l'ajout** : les six types en marques côte à côte, plus « Or from a photo — soon ». Les six rangées deviennent une page.

Pas de `TabView(.page)` : le rail vit dans un `ScrollView` vertical, et deux scrolls imbriqués se disputent le geste. Un `HStack` décalé avec `DragGesture(minimumDistance: 18)` et `Motion.snappy` à la pose.

---

## 6. Le rang est son contrôle

`path-panel` est la seule des quatre références qui ne demande **rien de neuf**. `GrindRail`, `AxisRail` et `LiquidToggle` sont déjà des rangs-contrôles, posés et documentés en §9. Seuls les réglages sont restés au mot *On* / *Off* qu'on tape, pendant que le reste de l'app passait aux règles à crans.

- Les treize rangées de `flagRow` et `featureRow` prennent un `LiquidToggle` à droite. Le texte de repli reste : c'est lui qui dit ce qu'on perd.
- Les chips *Scans* / *Kohi cards* et *Label* / *Full bleed* deviennent un rang qu'on tape pour faire tourner la valeur, comme la rangée de couleur de `path-panel`.
- Haptique `Haptic.selection` à la bascule, via `View.haptic(_:trigger:)`.

Une rangée en pause (`flags.reason(feature) == "Paused"`) garde son interrupteur visible et désactivé avec sa raison écrite — règle d'affordance du lot 10.

---

## 7. Le scan adopte le token — suite, hors lot

C'est la preuve que le token valait le coup, et c'est pour ça que c'est écrit ici plutôt qu'oublié. Les 40 `.white` des 7 fichiers de `Scan/` se résolvent en `Surface.ink`, le blanc pur devient le papier chaud de l'archive, et les neuf opacités ad hoc tombent à trois rôles (`ink`, `inkMuted`, `hairline`).

Deux raisons de ne pas le faire maintenant : ça touche la partie la plus sensible à la caméra, et ça oblige à lever `preferredColorScheme(.light)` dans `KohiApp` — à faire avec un téléphone en main, sur un lot dédié.

---

## 8. Tests

Swift Testing (`import Testing`, `@Test`, `#expect`), suites injectées comme dans `SetupFlowTests` : `SetupStore(files: JSONDocumentStore(filename: "…-\(UUID().uuidString).json"))` et `UserDefaults(suiteName:)` pour les préférences.

| Suite | Ce qu'elle tient |
|---|---|
| `SurfaceTests` | `.paper` est exactement `Palette` d'aujourd'hui, rôle par rôle ; `.ink` n'emploie aucun blanc pur ; le défaut de l'environnement est `.paper` |
| `SurfaceStoreTests` | Une installation neuve ouvre sur `.ink` ; le choix survit à une relance ; une valeur inconnue retombe sur `.ink` |
| `PassportStatsTests` | Les quatre chiffres sur une archive montée à la main ; archive vide → carte muette ; pays vides et doublons de torréfacteurs écartés |
| `OriginStampTests` | La silhouette est stable d'un lancement à l'autre pour un même ISO ; les 42 codes de `OriginCode.allCodes` en ont une |
| `PassportFactsTests` | Jamais deux fois le même fait d'affilée ; un fait sans donnée sort du tirage |
| `SetupFlowTests` (étendu) | Sauter le nom ne crée rien ; `total` vaut 4 ; le nom saisi arrive dans `SetupStore` |

---

## 9. Mises à jour de `design-system.md`

Le design system décrit déjà les deux surfaces en prose. Ce lot les rend exécutables, et la doc doit suivre — sinon la prose et le code redivergent.

- **§3 Couleur** : `Palette` ne s'adresse plus directement aux vues pour les six rôles de sol. Ajouter la phrase et renvoyer vers `Surface`.
- **§7 Surfaces** : les trois sous-sections *Archive (papier)*, *Profil* et *Scan (obscur)* gagnent leur token (`Surface.paper`, `Surface.ink`), et la table des composants de parcours gagne `SettingsFold`, `KitRail`, `PassportCard`, `CoffeeGlobe`, `OriginStamp`.
- **§7 Profil** : le premier label n'est plus *YOUR KIT* mais le passeport, suivi de cinq replis. La règle « pas de titre Angusta » tient.
- **§9 Composants** : trois entrées neuves.
- Noter que **`Palette.primary` et `secondary` restent hors du sol** : ils identifient brew A et brew B et ne disent rien d'un ground.

---

## 10. Ordre de travail

Chaque étape se pose seule, tests verts, rien à moitié migré à la fin d'une étape.

| # | Étape | Résultat visible |
|---|---|---|
| 1 | ✅ `Surface` + `SurfaceStore` + câblage + `catalogueLabel` | **aucun pixel ne change** |
| 2 | ✅ `PassportCard`, `CoffeeGlobe`, `OriginStamp`, `PassportStats`, `PassportFacts` | la carte en haut de `ProfileSheet`, sur fond encre |
| 3 | ✅ Le nom en quatrième question | une étape de plus à l'onboarding |
| 4 | ✅ `SettingsFold` + regroupement en cinq zones + banc d'essai | `ProfileSheet` restructuré |
| 5 | ✅ `KitRail` | vingt rangées deviennent un rail |
| 6 | ✅ Rangs-contrôles | les réglages rejoignent le design system |

L'étape 1 est volontairement invisible. C'est ce qui rend les étapes 2 et 7 bon marché, et c'est la seule qu'il ne faut pas sauter.
