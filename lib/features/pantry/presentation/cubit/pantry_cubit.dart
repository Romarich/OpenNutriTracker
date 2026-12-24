import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/data/pantry_view_prefs.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_shopping_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/shopping_lookup.dart';

/// Writes one food to the user's diary on [day]. Grams (or ml) of [meal].
typedef PantryIntakeLogger =
    Future<void> Function(
      MealEntity meal,
      double amountG,
      IntakeTypeEntity type,
      DateTime day,
    );

class PantryState extends Equatable {
  final bool loading;
  final List<PantryItemEntity> items;
  final List<ShoppingListItemEntity> shopping;
  final List<RecipeEntity> recipes;
  final List<RecipeMatch> matches;

  /// Planned meals not cooked yet, earliest first (past days included, so a
  /// meal that slipped is not lost).
  final List<PlannedMealEntity> plan;

  /// Each planned meal's recipe against today's stock, by planned-meal id.
  /// Missing when the recipe was deleted.
  final Map<String, RecipeMatch> planMatches;

  /// Stock each planned meal would use that will be past its date by then,
  /// by planned-meal id. Absent when there is none.
  final Map<String, List<PantryItemEntity>> planWarnings;

  /// Where food is kept, in list order.
  final List<StorageLocationEntity> locations;

  /// What was taken from the stock, latest first.
  final List<StockMovementEntity> movements;

  /// Ids of the places folded in the stock list.
  final Set<String> collapsed;

  const PantryState({
    this.loading = true,
    this.items = const [],
    this.shopping = const [],
    this.recipes = const [],
    this.matches = const [],
    this.plan = const [],
    this.planMatches = const {},
    this.planWarnings = const {},
    this.locations = const [],
    this.movements = const [],
    this.collapsed = const {},
  });

  StorageLocationEntity? location(String id) =>
      locations.where((l) => l.id == id).firstOrNull;

  @override
  List<Object?> get props => [
    loading,
    items,
    shopping,
    recipes,
    matches,
    plan,
    planMatches,
    planWarnings,
    locations,
    movements,
    collapsed,
  ];
}

class PantryCubit extends Cubit<PantryState> {
  final PantryRepository _repository;
  final List<RecipeEntity> Function() _loadRecipes;
  final PantryIntakeLogger _logIntake;
  final MatchRecipesUseCase _match;
  final PlanStockConsumptionUseCase _plan;
  final PantryViewPrefs _viewPrefs;
  StreamSubscription<void>? _sub;
  StreamSubscription<void>? _recipeSub;

  PantryCubit(
    this._repository, {
    required List<RecipeEntity> Function() loadRecipes,
    required PantryIntakeLogger logIntake,

    /// Fires when the recipe library changes, so a recipe created or edited
    /// while this screen is open shows up.
    Stream<void>? recipeChanges,
    MatchRecipesUseCase match = const MatchRecipesUseCase(),
    PlanStockConsumptionUseCase plan = const PlanStockConsumptionUseCase(),
    PantryViewPrefs? viewPrefs,
  }) : _loadRecipes = loadRecipes,
       _viewPrefs = viewPrefs ?? PantryViewPrefs.inMemory(),
       _logIntake = logIntake,
       _match = match,
       _plan = plan,
       super(const PantryState()) {
    _sub = _repository.watch().listen((_) => refresh());
    _recipeSub = recipeChanges?.listen((_) => refresh());
    refresh();
  }

  void refresh() {
    if (isClosed) return;
    final locations = _repository.getLocations();
    final order = {for (final (i, l) in locations.indexed) l.id: i};
    final items = _repository.getItems()
      ..sort((a, b) {
        final byLocation = (order[a.locationId] ?? order.length).compareTo(
          order[b.locationId] ?? order.length,
        );
        if (byLocation != 0) return byLocation;
        return MatchRecipesUseCase.byExpiry(a, b);
      });
    final shopping = _repository.getShoppingList()
      ..sort((a, b) {
        if (a.checked != b.checked) return a.checked ? 1 : -1;
        final byDate = a.createdAt.compareTo(b.createdAt);
        if (byDate != 0) return byDate;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final recipes = _loadRecipes();
    final now = _repository.now();
    final byId = {for (final r in recipes) r.id: r};
    final stockForCooking = items.where((i) => !i.isPrepared && i.quantity > 0);
    final plan = _repository.getPlan().where((m) => !m.isCooked).toList()
      ..sort((a, b) {
        final byDay = a.day.compareTo(b.day);
        if (byDay != 0) return byDay;
        return (a.mealType?.index ?? 99).compareTo(b.mealType?.index ?? 99);
      });
    emit(
      PantryState(
        loading: false,
        locations: locations,
        movements: _repository.getMovements(),
        collapsed: _viewPrefs.collapsed,
        items: items,
        shopping: shopping,
        recipes: recipes,
        matches: _match(recipes, items, now),
        plan: plan,
        planMatches: {
          for (final m in plan)
            if (byId[m.recipeId] != null)
              m.id: PlanShoppingUseCase.scaledMatch(
                _match,
                byId[m.recipeId]!,
                m.batches,
                const PlanFreshness().usableOn(stockForCooking, m.day),
                now,
              ),
        },
        planWarnings: {
          for (final m in plan)
            if (byId[m.recipeId] != null)
              if (const PlanFreshness().expiringFor(
                    byId[m.recipeId]!,
                    stockForCooking,
                    m.day,
                  )
                  case final rows when rows.isNotEmpty)
                m.id: rows,
        },
      ),
    );
  }

  // --- Stock ---------------------------------------------------------------

  PantryItemEntity newItem({
    required String name,
    MealEntity? meal,
    PantryItemKind kind = PantryItemKind.ingredient,
  }) {
    final now = _repository.now();
    final mealUnit = meal?.mealUnit?.toLowerCase();
    return PantryItemEntity(
      id: IdGenerator.getUniqueID(),
      kind: kind,
      name: name,
      snapshotMeal: meal,
      quantity: kind == PantryItemKind.prepared ? 1 : _defaultQuantity(meal),
      unit: kind == PantryItemKind.prepared
          ? PantryUnit.portion
          : (meal == null
                ? PantryUnit.piece
                : (MealEntity.liquidUnits.contains(mealUnit)
                      ? PantryUnit.ml
                      : PantryUnit.g)),
      locationId: _defaultLocationId(kind),
      expiresOn: null,
      createdAt: now,
      updatedAt: now,
      daysAfterOpening: kind == PantryItemKind.prepared
          ? null
          : _repository.knownDaysAfterOpening(meal, name),
    );
  }

  /// The fridge when it still exists, else the first place.
  String _defaultLocationId(PantryItemKind kind) {
    final locations = _repository.getLocations();
    return locations
            .where((l) => l.kind == StorageKind.fridge)
            .firstOrNull
            ?.id ??
        locations.firstOrNull?.id ??
        StorageLocationEntity.fridgeId;
  }

  // --- Storage places --------------------------------------------------------

  /// Folds or unfolds a place in the stock list, on this phone only.
  Future<void> toggleCollapsed(String locationId) async {
    await _viewPrefs.setCollapsed(
      locationId,
      !state.collapsed.contains(locationId),
    );
    refresh();
  }

  Future<StorageLocationEntity> addLocation(
    String name,
    StorageKind kind,
  ) async {
    final now = _repository.now();
    final location = StorageLocationEntity(
      id: IdGenerator.getUniqueID(),
      name: name.trim(),
      kind: kind,
      sortOrder: state.locations.length,
      createdAt: now,
      updatedAt: now,
    );
    await _repository.saveLocation(location);
    return location;
  }

  Future<void> saveLocation(StorageLocationEntity location) =>
      _repository.saveLocation(location);

  Future<void> reorderLocations(List<StorageLocationEntity> ordered) =>
      _repository.reorderLocations(ordered);

  Future<void> deleteLocation(String id, {required String moveTo}) =>
      _repository.deleteLocation(id, moveTo: moveTo);

  /// The pack size when the food carries one ("500 g"), else 100.
  double _defaultQuantity(MealEntity? meal) {
    if (meal == null) return 1;
    final pack = double.tryParse(meal.mealQuantity ?? '');
    return pack != null && pack > 0 ? pack : 100;
  }

  /// A dish cooked from [recipe] and kept for later (#745).
  ///
  /// A portion weighs the recipe's weight over its servings, however many
  /// portions are kept; without servings, the [portions] kept are taken as
  /// the whole of [batches] times the recipe.
  PantryItemEntity preparedFromRecipe(
    RecipeEntity recipe, {
    int? portions,
    double batches = 1,
  }) {
    final servings = recipe.servingsCount;
    final count =
        portions ??
        (servings == null ? 1 : (servings * batches).round().clamp(1, 1 << 20));
    final portionWeight = servings != null && servings > 0
        ? recipe.totalWeightG / servings
        : (count > 0 ? recipe.totalWeightG * batches / count : null);
    final item = newItem(
      name: recipe.name,
      meal: recipe.toMealEntity(),
      kind: PantryItemKind.prepared,
    );
    return item.copyWith(
      quantity: count.toDouble(),
      portionWeightG: portionWeight,
      expiresOn: _repository.now().add(const Duration(days: 3)),
      recipeId: recipe.id,
    );
  }

  Future<void> saveItem(PantryItemEntity item) => _repository.editItem(item);

  /// Marks [item], or [quantity] of it, as opened on [on].
  Future<void> open(
    PantryItemEntity item, {
    required DateTime on,
    int? daysAfterOpening,
    double? quantity,
  }) => _repository.openItem(
    item,
    on: on,
    daysAfterOpening: daysAfterOpening,
    quantity: quantity,
  );

  /// Takes [amount] of [item] (in its own unit) without logging it in any
  /// diary: a guest ate it, it was spilled.
  Future<void> takeWithoutLogging(PantryItemEntity item, double amount) =>
      _repository.applyChange(
        _plan.take(item, amount),
        StockMovementReason.other,
      );

  /// Sets what is really left of [item]; 0 removes it from the stock.
  Future<void> setRemaining(PantryItemEntity item, double quantity) =>
      _repository.setRemaining(item, quantity);

  Future<void> undoMovement(StockMovementEntity movement) =>
      _repository.undoMovement(movement);

  Future<void> deleteItem(String id) => _repository.deleteItem(id);

  /// Logs [amount] of [item] (in the item's own unit) on [day] (today by
  /// default) and takes it off the stock.
  Future<void> eat(
    PantryItemEntity item,
    double amount,
    IntakeTypeEntity type, {
    DateTime? day,
  }) => eatFromPantry(
    _repository,
    _logIntake,
    item,
    amount,
    type,
    day ?? _repository.now(),
    plan: _plan,
  );

  /// The grams [amount] of [item] weighs, or null when it can't be told.
  static double? gramsFor(PantryItemEntity item, double amount) {
    switch (item.unit) {
      case PantryUnit.g:
      case PantryUnit.ml:
        return amount;
      case PantryUnit.portion:
        final w = item.portionWeightG;
        return w == null ? null : amount * w;
      case PantryUnit.piece:
        final w = item.snapshotMeal?.scalableServingQuantity;
        return w == null ? null : amount * w;
    }
  }

  // --- Cooking -------------------------------------------------------------

  /// Takes the recipe's ingredients off the stock and, when
  /// [keepPortions] is set, stores the dish as a prepared item.
  ///
  /// When [match] is a scaled recipe, pass the [recipe] as saved and the
  /// [batches], so the kept portions get the right weight.
  Future<void> cook(
    RecipeMatch match, {
    int? keepPortions,
    String? locationId,
    RecipeEntity? recipe,
    double batches = 1,
  }) async {
    await _apply(_plan.forRecipe(match));
    if (keepPortions != null && keepPortions > 0) {
      await _repository.saveItem(
        preparedFromRecipe(
          recipe ?? match.recipe,
          portions: keepPortions,
          batches: recipe == null ? 1 : batches,
        ).copyWith(locationId: locationId),
      );
    }
  }

  // --- Meal plan -----------------------------------------------------------

  /// Returns the stock the meal would use that will be past its date by
  /// [day], so the caller can warn.
  Future<List<PantryItemEntity>> planRecipe(
    RecipeEntity recipe,
    DateTime day, {
    IntakeTypeEntity? mealType,
    double batches = 1,
  }) async {
    final now = _repository.now();
    await _repository.savePlanned(
      PlannedMealEntity(
        id: IdGenerator.getUniqueID(),
        recipeId: recipe.id,
        recipeName: recipe.name,
        day: PlannedMealEntity.dateOnly(day),
        mealType: mealType,
        batches: batches,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return const PlanFreshness().expiringFor(
      recipe,
      _repository.getItems(),
      day,
    );
  }

  Future<void> movePlanned(PlannedMealEntity meal, DateTime day) => _repository
      .savePlanned(meal.copyWith(day: PlannedMealEntity.dateOnly(day)));

  Future<void> deletePlanned(String id) => _repository.deletePlanned(id);

  /// Cooks a planned meal: draws the stock down like [cook] and marks the
  /// meal done, which takes it off the plan.
  ///
  /// The stock is matched again as of now: cooking ahead of the planned day
  /// can use food that would be past its date by then.
  Future<void> cookPlanned(PlannedMealEntity meal, {int? keepPortions}) async {
    final recipe = state.recipes
        .where((r) => r.id == meal.recipeId)
        .firstOrNull;
    if (recipe != null) {
      final now = _repository.now();
      final match = PlanShoppingUseCase.scaledMatch(
        _match,
        recipe,
        meal.batches,
        _repository.getItems().where((i) => !i.isPrepared && i.quantity > 0),
        now,
      );
      await cook(
        match,
        keepPortions: keepPortions,
        recipe: recipe,
        batches: meal.batches,
      );
    }
    await _repository.savePlanned(meal.copyWith(cookedAt: _repository.now()));
  }

  /// Brings the shopping list up to what the planned meals need and the
  /// stock lacks. Lines already on the list, ticked ones included (they are
  /// in the trolley), count toward it: an existing line is topped up rather
  /// than duplicated, and pressing again adds nothing. Returns how many
  /// lines were added or topped up.
  Future<int> shopForPlan() async {
    final lines = const PlanShoppingUseCase()(
      state.plan,
      {for (final r in state.recipes) r.id: r},
      state.items,
      _repository.now(),
    );
    final changes = <ShoppingListItemEntity>[];
    for (final line in lines) {
      final onList = _linesFor(line.name, food: line.meal);
      if (line.grams == null) {
        if (onList.isEmpty) changes.add(_newLine(line.name, line.meal, null));
        continue;
      }
      final listed = onList.fold<double>(0, (s, l) => s + (l.quantity ?? 0));
      final short = (line.grams! - listed).ceilToDouble();
      if (short <= 0) continue;
      final open = onList.where((l) => !l.checked && l.quantity != null);
      changes.add(
        open.isEmpty
            ? _newLine(line.name, line.meal, short)
            : open.first.copyWith(quantity: open.first.quantity! + short),
      );
    }
    await _repository.saveShoppingItems(changes);
    return changes.length;
  }

  /// The list lines for the same food as [name].
  List<ShoppingListItemEntity> _linesFor(String name, {MealEntity? food}) =>
      const ShoppingLookup().linesFor(name, state.shopping, food: food);

  ShoppingListItemEntity _newLine(
    String name,
    MealEntity meal,
    double? grams, {
    String? recipeId,
  }) {
    final now = _repository.now();
    return ShoppingListItemEntity(
      id: IdGenerator.getUniqueID(),
      name: name,
      snapshotMeal: meal,
      quantity: grams,
      unit: MealEntity.liquidUnits.contains(meal.mealUnit?.toLowerCase())
          ? PantryUnit.ml
          : PantryUnit.g,
      checked: false,
      recipeId: recipeId,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> _apply(StockChange change) =>
      _repository.applyChange(change, StockMovementReason.cooked);

  // --- Shopping list -------------------------------------------------------

  /// Puts what [match] lacks on the shopping list. A food already listed
  /// for another reason is topped up by what this recipe lacks; one already
  /// listed for this recipe is left alone, so pressing twice adds nothing.
  /// Returns how many lines were added or topped up.
  Future<int> addMissingToShopping(RecipeMatch match) async {
    final recipeId = match.recipe.id;
    // The list as this call changes it, so an ingredient listed twice in
    // the recipe tops up the line the first one wrote.
    final working = {for (final l in state.shopping) l.id: l};
    final changed = <String>{};
    for (final missing in match.missing) {
      final meal = missing.ingredient.snapshotMeal;
      final name = (meal.name ?? '').trim();
      if (name.isEmpty) continue;
      final onList = const ShoppingLookup().linesFor(
        name,
        working.values,
        food: meal,
      );
      // Already listed for this recipe by an earlier press.
      if (onList.any(
        (l) => !changed.contains(l.id) && l.recipeIds.contains(recipeId),
      )) {
        continue;
      }
      final grams = missing.missingG > 0
          ? missing.missingG.ceilToDouble()
          : null;
      final open = onList.where((l) => !l.checked);
      final ShoppingListItemEntity line;
      if (open.isEmpty) {
        line = _newLine(name, meal, grams, recipeId: recipeId);
      } else {
        final current = open.first;
        line = current.copyWith(
          quantity: current.quantity == null || grams == null
              ? null
              : current.quantity! + grams,
          recipeIds: {...current.recipeIds, recipeId},
        );
      }
      working[line.id] = line;
      changed.add(line.id);
    }
    await _repository.saveShoppingItems([
      for (final id in changed) working[id]!,
    ]);
    return changed.length;
  }

  Future<void> addShoppingText(String text) async {
    final name = text.trim();
    if (name.isEmpty) return;
    final now = _repository.now();
    await _repository.saveShoppingItems([
      ShoppingListItemEntity(
        id: IdGenerator.getUniqueID(),
        name: name,
        snapshotMeal: null,
        quantity: null,
        unit: PantryUnit.piece,
        checked: false,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
  }

  Future<void> toggleShopping(ShoppingListItemEntity item) =>
      _repository.saveShoppingItems([item.copyWith(checked: !item.checked)]);

  /// Moves every checked line into the stock (fridge, no date) and off the
  /// list. Returns how many moved.
  Future<int> storeChecked() async {
    final checked = state.shopping.where((s) => s.checked).toList();
    final items = [
      for (final line in checked)
        newItem(name: line.name, meal: line.snapshotMeal).copyWith(
          quantity: line.quantity ?? (line.snapshotMeal == null ? 1 : null),
          unit: line.quantity == null && line.snapshotMeal == null
              ? PantryUnit.piece
              : null,
        ),
    ];
    await _repository.saveItems(items);
    await _repository.deleteShoppingItems(checked.map((s) => s.id));
    return items.length;
  }

  Future<void> clearChecked() => _repository.deleteShoppingItems(
    state.shopping.where((s) => s.checked).map((s) => s.id),
  );

  Future<void> deleteShoppingItem(String id) =>
      _repository.deleteShoppingItems([id]);

  @override
  Future<void> close() async {
    await _sub?.cancel();
    await _recipeSub?.cancel();
    return super.close();
  }
}

/// Logs [amount] of [item] (in the item's own unit) on [day] and takes it
/// off the stock. Does nothing for an item that can't be weighed.
Future<void> eatFromPantry(
  PantryRepository repository,
  PantryIntakeLogger logIntake,
  PantryItemEntity item,
  double amount,
  IntakeTypeEntity type,
  DateTime day, {
  PlanStockConsumptionUseCase plan = const PlanStockConsumptionUseCase(),
}) async {
  final meal = item.snapshotMeal;
  final grams = PantryCubit.gramsFor(item, amount);
  if (meal == null || grams == null || grams <= 0) return;
  // This very row is taken, so logging must not pick one on its own.
  final logged = await PantryDiaryLink.withoutTaking(
    () => logIntake(meal, grams, type, day),
  );
  await repository.applyChange(
    plan.take(item, amount),
    StockMovementReason.diary,
    intakeId: logged.firstOrNull,
  );
}
