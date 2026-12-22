import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/data/pantry_view_prefs.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_shopping_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';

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
  PantryItemEntity preparedFromRecipe(RecipeEntity recipe, {int? portions}) {
    final count = portions ?? recipe.servingsCount ?? 1;
    final item = newItem(
      name: recipe.name,
      meal: recipe.toMealEntity(),
      kind: PantryItemKind.prepared,
    );
    return item.copyWith(
      quantity: count.toDouble(),
      portionWeightG: count > 0 ? recipe.totalWeightG / count : null,
      expiresOn: _repository.now().add(const Duration(days: 3)),
      recipeId: recipe.id,
    );
  }

  Future<void> saveItem(PantryItemEntity item) => _repository.saveItem(item);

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
  Future<void> cook(
    RecipeMatch match, {
    int? keepPortions,
    String? locationId,
  }) async {
    await _apply(_plan.forRecipe(match));
    if (keepPortions != null && keepPortions > 0) {
      await _repository.saveItem(
        preparedFromRecipe(
          match.recipe,
          portions: keepPortions,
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
  Future<void> cookPlanned(PlannedMealEntity meal, {int? keepPortions}) async {
    final match = state.planMatches[meal.id];
    if (match != null) await cook(match, keepPortions: keepPortions);
    await _repository.savePlanned(meal.copyWith(cookedAt: _repository.now()));
  }

  /// Adds to the shopping list what the planned meals need and the stock
  /// lacks, skipping what the list already has unchecked. Returns how many
  /// lines were added.
  Future<int> shopForPlan() async {
    const matcher = FoodNameMatcher();
    final lines = const PlanShoppingUseCase()(
      state.plan,
      {for (final r in state.recipes) r.id: r},
      state.items,
      _repository.now(),
    );
    final onList = {
      for (final s in state.shopping)
        if (!s.checked) matcher.tokens(s.name).join(' '),
    };
    final now = _repository.now();
    final toAdd = [
      for (final line in lines)
        if (!onList.contains(matcher.tokens(line.name).join(' ')))
          ShoppingListItemEntity(
            id: IdGenerator.getUniqueID(),
            name: line.name,
            snapshotMeal: line.meal,
            quantity: line.grams?.ceilToDouble(),
            unit:
                MealEntity.liquidUnits.contains(
                  line.meal.mealUnit?.toLowerCase(),
                )
                ? PantryUnit.ml
                : PantryUnit.g,
            checked: false,
            createdAt: now,
            updatedAt: now,
          ),
    ];
    await _repository.saveShoppingItems(toAdd);
    return toAdd.length;
  }

  Future<void> _apply(StockChange change) =>
      applyStockChange(_repository, change);

  // --- Shopping list -------------------------------------------------------

  Future<int> addMissingToShopping(RecipeMatch match) async {
    final now = _repository.now();
    final existing = state.shopping
        .where((s) => !s.checked)
        .map((s) => s.name.toLowerCase())
        .toSet();
    final lines = <ShoppingListItemEntity>[];
    for (final missing in match.missing) {
      final meal = missing.ingredient.snapshotMeal;
      final name = meal.name ?? '';
      if (name.isEmpty || existing.contains(name.toLowerCase())) continue;
      lines.add(
        ShoppingListItemEntity(
          id: IdGenerator.getUniqueID(),
          name: name,
          snapshotMeal: meal,
          quantity: missing.missingG > 0
              ? missing.missingG.ceilToDouble()
              : null,
          unit: MealEntity.liquidUnits.contains(meal.mealUnit?.toLowerCase())
              ? PantryUnit.ml
              : PantryUnit.g,
          checked: false,
          recipeId: match.recipe.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await _repository.saveShoppingItems(lines);
    return lines.length;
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
  await logIntake(meal, grams, type, day);
  await applyStockChange(repository, plan.take(item, amount));
}

Future<void> applyStockChange(
  PantryRepository repository,
  StockChange change,
) async {
  if (change.updated.isNotEmpty) {
    await repository.saveItems(change.updated);
  }
  for (final id in change.emptied) {
    await repository.deleteItem(id);
  }
}
