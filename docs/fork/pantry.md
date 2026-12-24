# Frigo et placards (fonctionnalité du fork)

Cette fonctionnalité n'existe que dans ce fork (`romarich/opennutritracker`).
Elle couvre l'issue upstream
[#745](https://github.com/simonoppowa/OpenNutriTracker/issues/745) (plats
préparés à l'avance) et va plus loin : inventaire, recettes selon le stock et
liste de courses.

On y accède depuis l'onglet **Profil**, section Recettes, ligne
**Frigo et placards**. Le bouton **+** propose aussi **Depuis le stock** :
on choisit un article du stock, la quantité et le repas, et il est ajouté au
journal du jour affiché puis retiré du stock. Sur l'écran d'ajout d'un
repas, la pastille **Stock** (après Favoris) liste les mêmes articles, filtrés
par la recherche. Ces deux listes ne montrent que les plats préparés et les
aliments marqués « Se mange tel quel » ; le reste est derrière « Afficher
aussi les aliments à cuisiner ».

## Ce que ça fait

| Onglet | Rôle |
| ------ | ---- |
| Stock | Ce qu'on a, rangé par emplacement, ce qui périme bientôt en premier. Chaque emplacement se replie d'un toucher et affiche son nombre d'articles (le repli est propre au téléphone). Les emplacements se gèrent avec l'icône étagère en haut : ajouter (Armoire 1, Cave…), renommer, changer l'icône, réordonner, supprimer (les articles partent dans le premier emplacement restant). Ajout par recherche d'aliment ou scan de code-barres, plat préparé depuis une recette, ou article libre. Toucher un article : le manger (il part dans le journal et sort du stock), le modifier ou le supprimer. |
| Cuisiner | **Au programme** : les recettes prévues, jour par jour (avec le repas et la quantité de recette), et pour chacune ce qui est en stock. On planifie depuis cet onglet ou avec l'icône calendrier sur la fiche d'une recette. « Préparer les courses du programme » ajoute à la liste ce qui manque pour tout le programme, en tenant compte du stock partagé entre les repas. « Cuisiner » retire les quantités du stock (le paquet le plus ancien d'abord), peut ranger le plat au frigo en portions et sort le repas du programme. **Selon ton stock** : toutes les recettes, classées selon la part d'ingrédients en stock puis selon ce qui périme le plus tôt. |
| Courses | Liste cochable. « Ranger les articles cochés » les fait passer dans le stock. |

La correspondance entre un aliment du stock et un ingrédient de recette se fait
par code-barres, puis par nom identique, puis par nom approché (sans accents,
ni majuscules, ni pluriels, un nom contenu dans l'autre). Le nom approché ne
vaut pas quand le nom long ajoute un « de … » au court : « Lait de coco »
n'est pas du « Lait », « Pomme de terre » n'est pas une « Pomme », mais
« Filet de poulet » est du « Poulet ». Pour cuisiner, le stock le plus sûr
passe d'abord, puis ce qui périme le plus tôt. Un aliment périmé ne compte
plus, et deux ingrédients d'une recette ne comptent jamais le même paquet.
Les pièces (œufs…) dont le poids est connu sont pesées et retirées comme le
reste.

Les courses ne font jamais de doublon : un aliment déjà sur la liste voit sa
quantité complétée, et les articles cochés (dans le caddie) comptent. Sur la
fiche d'une recette et dans Cuisiner, chaque ingrédient dit s'il est en stock
et où, ou s'il est déjà dans les courses.

## Aliments ouverts

Toucher un article, puis **Je l'ai ouvert** : on donne la date et le nombre de
jours pendant lequel il se garde une fois ouvert (c'est écrit sur
l'emballage). Sa date limite devient la plus proche entre la date imprimée et
« ouvert le » + ce nombre de jours, partout où le stock regarde une date :
tri, recettes proposées, programme. L'appli retient le nombre de jours par
aliment et le remet au prochain achat ; on peut aussi le remplir d'avance dans
« Modifier ».

- S'il y a plusieurs paquets (3 bouteilles), un seul est ouvert et le reste
  devient un article à part, non ouvert.
- Prendre dans un paquet fermé l'ouvre tout seul, si on sait combien de temps
  il se garde.
- Un encadré en haut du stock liste ce qui est ouvert et à finir dans les deux
  jours. Une notification part à 9 h la veille du dernier jour, et le jour
  même (`pantry_reminders.dart`, planifiées sur le téléphone).

## Ce qui reste

Chaque article garde sa quantité pleine (`fullQuantity`) : une barre montre ce
qui reste. La quantité baisse :

- **en ajoutant l'aliment au journal**, par n'importe quel écran
  (`pantry_diary_link.dart`, appelé par les trois cas d'usage
  Add/Update/DeleteIntake). Seule une correspondance sûre compte : même
  code-barres ou même recette, ou même nom. Supprimer ou corriger l'entrée
  remet ou reprend la différence (jusqu'à 7 jours après). La saisie rapide
  (calories seules) ne retire rien, ni un repas daté d'avant l'arrivée de
  l'aliment ;
- **sans le journal**, avec « Retirer sans l'ajouter au journal » (invités,
  perte) ;
- **en cuisinant** une recette.

« Corriger ce qui reste » recale le compte (vide, ¼, ½, ¾, plein, ou une
valeur). L'icône horloge ouvre l'historique, où chaque ligne peut être remise
dans le stock. L'historique (`PantryMovementBox`, type Hive 154) est exporté et
partagé avec l'autre téléphone, sans dire qui a mangé quoi ; le journal, lui,
ne quitte pas le téléphone.

## Où est le code

Tout est dans `lib/features/pantry/`, plus :

- une tuile dans `lib/features/profile/profile_page.dart` (l'accès au frigo) ;
- une ligne « Depuis le stock » dans `lib/core/presentation/widgets/add_item_bottom_sheet.dart` ;
- une icône « Planifier » et le bloc « Dans ton stock » dans `lib/features/recipes/presentation/screens/recipe_detail_screen.dart` ;
- la pastille Stock dans `lib/features/add_meal/presentation/add_meal_screen.dart` (une valeur d'enum, un cas, une pastille) ;
- le lien avec le journal : un paramètre `stock` dans les cas d'usage
  Add/Update/DeleteIntake (branché dans `locator.dart`), et quelques lignes
  « Fork-only » dans `quick_add_bottom_sheet.dart`, `intake_vertical_list.dart`,
  `meal_detail_bottom_sheet.dart`, `add_meal_screen.dart` et
  `bulk_add_screen.dart` ;
- une ligne dans `lib/main.dart` pour les rappels ;
- les lignes générées dans `lib/hive_registrar.g.dart` ;
- les tests dans `test/unit_test/pantry/` et `test/widget_test/pantry/`.

Choix faits pour que les mises à jour depuis upstream restent faciles :

- **Rien dans `HiveDBProvider`, et seulement la sauvegarde et le lien avec le
  journal dans `locator.dart`.**
  `PantryModule` ouvre ses boîtes Hive tout seul à la première ouverture de
  l'écran, avec `HiveDBProvider.openScopedBox` (chiffrées comme les autres).
- **Pas de chaîne dans les fichiers `intl_*.arb`.** Weblate les réécrit en
  amont plusieurs fois par semaine. Les textes sont dans
  `presentation/pantry_strings.dart`, en français et en anglais.
- **Identifiants Hive 150 à 154**, loin de ceux d'upstream (0 à 23 en
  décembre 2026), pour qu'un nouveau type upstream ne tombe jamais sur le même
  numéro. Pas 200 ni 201 : `Hive.initFlutter` y enregistre ses propres
  adaptateurs (couleur et heure), et l'appli plante au démarrage.

Les boîtes (`PantryItemBox`, `PantryShoppingListBox`, `PantryMealPlanBox`,
`PantryLocationBox`, `PantryMovementBox`) sont globales : elles sont partagées par tous les profils
du téléphone, comme les recettes. `PantryViewPrefsBox` garde seulement les
emplacements repliés de ce téléphone ; elle n'est ni exportée ni
synchronisée.

Les emplacements d'origine gardent les identifiants `fridge`, `freezer` et
`cupboard`, qui sont les valeurs que les articles avaient avant : un stock
existant se range tout seul, sans migration. Leur nom reste vide tant qu'on ne
les renomme pas, pour suivre la langue du téléphone.

## Sauvegarde

**Réglages > Exporter** (format JSON) met aussi le stock, les emplacements, les
courses et le programme dans le zip, dans un seul fichier `fork_pantry.json`.
**Importer** les restaure. Le format CSV ne les contient pas, comme les recettes.

- À l'import, pour chaque ligne, la version modifiée le plus récemment gagne :
  une vieille sauvegarde ne fait pas revenir ce qui a été mangé depuis, et
  importer deux fois le même zip ne change rien.
- Un zip sans ce fichier (appli officielle, ancienne version du fork)
  s'importe comme avant. L'appli officielle ignore le fichier.
- Un fichier illisible fait refuser tout le zip avant la moindre écriture.
- Les emplacements repliés sont propres au téléphone et ne sont pas exportés.

Le code est dans `lib/features/pantry/data/pantry_backup.dart`, appelé depuis
`export_data_usecase.dart` et `import_data_usecase.dart` et branché par deux
lignes dans `locator.dart`. Une nouvelle boîte du module doit y être ajoutée.

## Base partagée à deux

Le stock, les courses, le programme, les emplacements et les recettes peuvent
être partagés entre plusieurs téléphones : voir [partage.md](partage.md). La
synchro repose sur trois règles, à garder pour toute nouvelle boîte :

- chaque ligne a un identifiant stable, qui sert aussi de clé Hive ;
- chaque écriture met à jour `updatedAt` ;
- une suppression ne supprime pas la ligne : elle remplit `deletedAt`.

## Récupérer les nouveautés d'upstream

Une fois pour toutes, ajouter le dépôt d'origine :

```sh
git remote add upstream https://github.com/simonoppowa/OpenNutriTracker.git
```

Ensuite, à chaque nouvelle version :

```sh
git fetch upstream
git checkout main
git merge upstream/main      # ou upstream/develop pour suivre au plus près
dart run build_runner build --delete-conflicting-outputs
flutter test
git push
```

GitHub propose aussi le bouton **Sync fork** sur la page du fork, qui fait la
même fusion quand il n'y a pas de conflit.

Les seuls conflits possibles avec cette fonctionnalité sont dans
`profile_page.dart` (si upstream modifie la section Recettes),
`add_item_bottom_sheet.dart` (si upstream modifie la ligne Recettes du menu +),
`add_meal_screen.dart` (si upstream modifie les pastilles de source),
`recipe_detail_screen.dart` (si upstream modifie la barre du haut d'une recette) et
`hive_registrar.g.dart` (fichier généré : en cas de conflit, garder n'importe
quelle version puis relancer `build_runner`).
