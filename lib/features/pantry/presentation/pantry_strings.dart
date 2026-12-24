import 'package:flutter/widgets.dart';

/// The pantry screens' strings, in French and English.
///
/// Kept out of `intl_*.arb` on purpose: those files are rewritten by
/// upstream's Weblate every few days, so fork-only keys there would
/// conflict on nearly every sync. Any other language falls back to English,
/// as the app does for an untranslated key. If the feature goes upstream,
/// these move to `intl_en.arb`.
class PantryStrings {
  final bool _fr;

  const PantryStrings._(this._fr);

  static PantryStrings of(BuildContext context) =>
      PantryStrings._(Localizations.localeOf(context).languageCode == 'fr');

  /// For text shown outside the app's screens, such as notifications.
  factory PantryStrings.forLanguage(String languageCode) =>
      PantryStrings._(languageCode == 'fr');

  String _t(String fr, String en) => _fr ? fr : en;

  String get title => _t('Frigo et placards', 'Fridge and pantry');
  String get tabStock => _t('Stock', 'Stock');
  String get tabCook => _t('Cuisiner', 'Cook');
  String get tabShopping => _t('Courses', 'Shopping');

  String get fridge => _t('Frigo', 'Fridge');
  String get freezer => _t('Congélateur', 'Freezer');
  String get cupboard => _t('Placard', 'Cupboard');
  String get shelf => _t('Étagère', 'Shelf');
  String get cellar => _t('Cave', 'Cellar');
  String get otherPlace => _t('Autre', 'Other');
  String get unknownPlace => _t('Sans emplacement', 'No location');
  String get places => _t('Emplacements', 'Locations');
  String get managePlaces => _t('Gérer les emplacements', 'Manage locations');
  String get addPlace => _t('Ajouter un emplacement', 'Add a location');
  String get renamePlace => _t('Modifier l’emplacement', 'Edit location');
  String get placeName => _t('Nom (ex. Armoire 1)', 'Name (e.g. Cupboard 1)');
  String get placeIcon => _t('Icône', 'Icon');
  String get deletePlace => _t('Supprimer l’emplacement', 'Delete location');
  String movePlaceItems(int n, String to) => n == 0
      ? _t('Il est vide.', 'It is empty.')
      : _t(
          '${n == 1 ? 'Son article ira' : 'Ses $n articles iront'} dans « $to ».',
          '${n == 1 ? 'Its item moves' : 'Its $n items move'} to "$to".',
        );
  String get lastPlace => _t(
    'Il faut garder au moins un emplacement.',
    'At least one location has to stay.',
  );
  String itemCount(int n) => '$n';

  String get unitG => 'g';
  String get unitMl => 'ml';
  String get unitPiece => _t('pièce(s)', 'piece(s)');
  String get unitPortion => _t('portion(s)', 'portion(s)');

  String get emptyStock => _t(
    'Le frigo est vide. Ajoute des aliments avec le bouton +.',
    'Nothing in stock yet. Add food with the + button.',
  );
  String get emptyCook => _t(
    'Aucune recette enregistrée. Crée-en une dans Recettes : elle apparaîtra ici avec ce que tu as en stock.',
    'No saved recipes yet. Create one in Recipes: it shows up here with what you have in stock.',
  );
  String get emptyShopping =>
      _t('La liste de courses est vide.', 'The shopping list is empty.');

  String get add => _t('Ajouter', 'Add');
  String get addFood =>
      _t('Un aliment (recherche ou scan)', 'A food (search or scan)');
  String get addPrepared => _t(
    'Un plat préparé à partir d’une recette',
    'A dish cooked from a recipe',
  );
  String get addFreeItem => _t('Un article libre', 'A free-text item');
  String get pickRecipe => _t('Choisir une recette', 'Pick a recipe');
  String get noRecipes =>
      _t('Aucune recette enregistrée.', 'No saved recipes.');

  String get name => _t('Nom', 'Name');
  String get quantity => _t('Quantité', 'Quantity');
  String get unit => _t('Unité', 'Unit');
  String get location => _t('Emplacement', 'Location');
  String get expiry => _t('À consommer avant', 'Use by');
  String get noExpiry => _t('Pas de date', 'No date');
  String get portionWeight =>
      _t('Poids d’une portion (g)', 'Weight of one portion (g)');
  String get preparedDish => _t('Plat préparé', 'Prepared dish');
  String get save => _t('Enregistrer', 'Save');
  String get cancel => _t('Annuler', 'Cancel');
  String get delete => _t('Supprimer', 'Delete');
  String get edit => _t('Modifier', 'Edit');
  String get eat => _t('Manger (ajouter au journal)', 'Eat (log it)');
  String get eatTitle => _t('Ajouter au journal', 'Log it');
  String get mealType => _t('Repas', 'Meal');
  String get breakfast => _t('Petit-déjeuner', 'Breakfast');
  String get lunch => _t('Déjeuner', 'Lunch');
  String get dinner => _t('Dîner', 'Dinner');
  String get snack => _t('En-cas', 'Snack');
  String get logged => _t(
    'Ajouté au journal et retiré du stock',
    'Logged and taken out of stock',
  );

  String expiresIn(int days) {
    if (days < 0) return _t('Périmé', 'Expired');
    if (days == 0) return _t('Aujourd’hui', 'Today');
    if (days == 1) return _t('Demain', 'Tomorrow');
    return _t('$days j', '$days d');
  }

  String ingredientsInStock(int have, int total) => _t(
    '$have/$total ingrédients en stock',
    '$have/$total ingredients in stock',
  );
  String get useSoon =>
      _t('Utilise ce qui périme bientôt', 'Uses food expiring soon');
  String get cook => _t('Cuisiner', 'Cook');
  String get cookTitle => _t('Cuisiner la recette', 'Cook the recipe');
  String get cookExplain => _t(
    'Les quantités de la recette seront retirées du stock, en commençant par ce qui périme le plus tôt.',
    'The recipe amounts are taken out of stock, starting with what expires first.',
  );
  String get keepLeftovers =>
      _t('Ranger le plat au frigo', 'Put the dish in the fridge');
  String get portions => _t('Portions', 'Portions');
  String get cooked =>
      _t('Recette cuisinée, stock mis à jour', 'Cooked, stock updated');
  String get addMissingToList =>
      _t('Ajouter les manquants aux courses', 'Add missing items to the list');
  String addedToList(int n) => switch (n) {
    0 => _t(
      'Tout est déjà dans la liste des courses',
      'Everything is already on the shopping list',
    ),
    1 => _t('1 article ajouté aux courses', '1 item added to the list'),
    _ => _t('$n articles ajoutés aux courses', '$n items added to the list'),
  };
  String onShoppingList(String? amount) => amount == null
      ? _t('Dans les courses', 'On the shopping list')
      : _t('Dans les courses ($amount)', 'On the shopping list ($amount)');
  String get allOnList => _t('Tout est dans les courses', 'All on the list');
  String get inYourStock => _t('Dans ton stock', 'In your stock');
  String missingAmount(String amount) =>
      _t('manque $amount', '$amount missing');
  String get inStock => _t('En stock', 'In stock');
  String get missing => _t('Manquant', 'Missing');

  String get plan => _t('Planifier', 'Plan');
  String get planTitle => _t('Planifier la recette', 'Plan the recipe');
  String get planHeader => _t('Au programme', 'Planned');
  String get planEmpty => _t(
    'Rien de prévu. Planifie une recette avec le bouton Planifier, ici ou depuis la fiche d’une recette.',
    'Nothing planned. Plan a recipe with the Plan button, here or from a recipe page.',
  );
  String get suggestionsHeader => _t('Selon ton stock', 'Based on your stock');
  String get day => _t('Jour', 'Day');
  String get anyMeal => _t('N’importe quand', 'Any time');
  String get batches => _t('Quantité de recette', 'Recipe batches');
  String batchesLabel(double n) => n == 1
      ? _t('1 fois la recette', 'Recipe once')
      : _t('${_n(n)} fois la recette', 'Recipe x${_n(n)}');
  String get shopForPlan =>
      _t('Préparer les courses du programme', 'Shop for the plan');
  String get move => _t('Changer de jour', 'Move to another day');
  String get unplan => _t('Retirer du programme', 'Remove from plan');
  String get recipeDeleted => _t('Recette supprimée', 'Recipe deleted');
  String planned(String day) => _t('Prévu le $day', 'Planned for $day');
  String get today => _t('Aujourd’hui', 'Today');
  String get tomorrow => _t('Demain', 'Tomorrow');
  String get late => _t('En retard', 'Overdue');
  String get staleHeader => _t(
    'Attention, sera périmé ce jour-là :',
    'Careful, past its date by that day:',
  );
  String staleRow(String name, String date) =>
      _t('$name (à consommer avant le $date)', '$name (use by $date)');
  String staleSnack(String names) => _t(
    'Attention : $names sera périmé ce jour-là, à racheter',
    'Careful: $names will be past its date by then, buy it again',
  );

  static String _n(double n) =>
      n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);

  String get fridgeTab => _t('Stock', 'Stock');
  String get fromFridge => _t('Depuis le stock', 'From the stock');
  String get readyToEat => _t('Se mange tel quel', 'Ready to eat');
  String get readyToEatHint => _t(
    'Proposé en collation, sans devoir cuisiner',
    'Offered as a snack, no cooking needed',
  );
  String showToCook(int n) => n == 1
      ? _t(
          'Afficher aussi l’aliment à cuisiner',
          'Also show the food that needs cooking',
        )
      : _t(
          'Afficher aussi les $n aliments à cuisiner',
          'Also show the $n foods that need cooking',
        );
  String get hideToCook =>
      _t('Masquer les aliments à cuisiner', 'Hide foods that need cooking');
  String get toCookHeader => _t('À cuisiner', 'Needs cooking');
  String get markReady =>
      _t('Marquer « se mange tel quel »', 'Mark as ready to eat');
  String get nothingReady => _t(
    'Rien n’est marqué « se mange tel quel » dans le stock. Coche-le sur un aliment (yaourt, fruit…) pour le voir ici.',
    'Nothing in stock is marked ready to eat. Tick it on a food (yoghurt, fruit…) to see it here.',
  );
  String get nothingToEat => _t(
    'Rien dans le stock ne peut être ajouté au journal. Il faut un aliment trouvé par recherche ou scan, ou un plat préparé.',
    'Nothing in stock can be logged. It takes a food found by search or scan, or a prepared dish.',
  );
  String get openPantry => _t('Ouvrir le stock', 'Open the stock');

  String get newShoppingItem => _t('Ajouter un article…', 'Add an item…');
  String get storeChecked =>
      _t('Ranger les articles cochés', 'Put checked items away');
  String get clearChecked =>
      _t('Effacer les articles cochés', 'Clear checked items');
  String stored(int n) =>
      _t('$n article(s) rangé(s) dans le stock', '$n item(s) moved to stock');

  // --- Opened food ---------------------------------------------------------

  String get markOpened => _t('Je l’ai ouvert', 'I opened it');
  String get openTitle => _t('Aliment ouvert', 'Opened food');
  String get openedOnLabel => _t('Ouvert le', 'Opened on');
  String get notOpened => _t('Pas encore ouvert', 'Not opened yet');
  String get daysAfterOpening =>
      _t('Jours après ouverture', 'Days once opened');
  String get daysAfterOpeningHint => _t(
    'C’est écrit sur l’emballage. L’appli s’en souviendra la prochaine fois.',
    'It is on the packet. The app remembers it for next time.',
  );
  String get openedQuantity => _t('Quantité ouverte', 'Opened quantity');
  String get openedQuantityHint => _t(
    'Le reste est rangé à part, comme non ouvert.',
    'The rest is kept apart, as not opened.',
  );
  String openedOn(String date) => _t('ouvert le $date', 'opened $date');
  String outOf(String left, String full) =>
      _t('$left sur $full', '$left of $full');

  String get eatSoonHeader =>
      _t('Ouvert, bientôt plus bon', 'Opened, going off soon');

  /// [days] left before an opened food is no longer good.
  String openedWarning(String name, int days) => switch (days) {
    < 0 => _t(
      '$name : ouvert depuis trop longtemps, plus bon à consommer',
      '$name: opened too long ago, no longer good to eat',
    ),
    0 => _t(
      '$name : dernier jour pour le consommer',
      '$name: last day to eat it',
    ),
    1 => _t('$name : à finir d’ici demain', '$name: finish it by tomorrow'),
    _ => _t(
      '$name : à finir d’ici $days jours',
      '$name: finish it within $days days',
    ),
  };
  String get reminderChannel => _t('Aliments ouverts', 'Opened food');
  String get reminderChannelDescription => _t(
    'Prévient la veille et le dernier jour où un aliment ouvert est encore bon',
    'Warns the day before and on the last day an opened food is good',
  );

  // --- What is left --------------------------------------------------------

  String get takeOut =>
      _t('Retirer sans l’ajouter au journal', 'Take out without logging it');
  String get takeOutHint => _t(
    'Pour des invités, une perte… Ton journal ne change pas.',
    'For guests, a spill… Your diary does not change.',
  );
  String get takenOut => _t('Retiré du stock', 'Taken out of stock');
  String get fixRemaining =>
      _t('Corriger ce qui reste', 'Correct what is left');
  String get empty => _t('Vide', 'Empty');
  String get full => _t('Plein', 'Full');
  String takenLeft(String name, String left) => _t(
    'Déduit du stock : $name (reste $left)',
    'Taken off the stock: $name ($left left)',
  );
  String takenEmpty(String name) => _t(
    'Déduit du stock : $name (il n’en reste plus)',
    'Taken off the stock: $name (none left)',
  );
  String takenMore(int n) => _t('et $n autres', 'and $n more');

  // --- History -------------------------------------------------------------

  String get history => _t('Historique', 'History');
  String get historyTitle => _t('Historique du stock', 'Stock history');
  String get emptyHistory => _t(
    'Rien n’a encore été retiré du stock.',
    'Nothing has been taken out of stock yet.',
  );
  String get reasonDiary => _t('Ajouté au journal', 'Logged in the diary');
  String get reasonOther => _t('Hors journal', 'Not logged');
  String get reasonCooked => _t('Cuisiné', 'Cooked');
  String get reasonCorrected => _t('Corrigé à la main', 'Corrected by hand');
  String get undoMovement => _t('Remettre dans le stock', 'Put back in stock');
  String get undone => _t('Stock remis comme avant', 'Stock put back');
}
