import 'dart:typed_data';

import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';

MealEntity food(String name, {String? code, String unit = 'g'}) => MealEntity(
  code: code,
  name: name,
  url: null,
  mealQuantity: null,
  mealUnit: unit,
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);

RecipeEntity recipe(
  String name,
  Map<MealEntity, double> ingredients, {
  int? servings,
  String? id,
}) {
  final total = ingredients.values.fold<double>(0, (a, b) => a + b);
  return RecipeEntity(
    id: id ?? 'r-$name',
    name: name,
    description: null,
    ingredients: [
      for (final e in ingredients.entries)
        RecipeIngredientEntity(
          snapshotMeal: e.key,
          amount: e.value,
          unit: 'g',
          convertedAmountG: e.value,
        ),
    ],
    totalWeightG: total,
    aggregatedNutrimentsPer100: MealNutrimentsEntity.empty(),
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    servingsCount: servings,
  );
}

PantryItemEntity stock(
  String id,
  String name,
  double quantity, {
  PantryUnit unit = PantryUnit.g,
  DateTime? expiresOn,
  MealEntity? meal,
  PantryItemKind kind = PantryItemKind.ingredient,
  double? portionWeightG,
  String locationId = 'fridge',
}) => PantryItemEntity(
  id: id,
  kind: kind,
  name: name,
  snapshotMeal: meal,
  quantity: quantity,
  unit: unit,
  locationId: locationId,
  expiresOn: expiresOn,
  portionWeightG: portionWeightG,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

/// The pantry boxes, opened for one test.
class TestPantryBoxes {
  final Box<PantryItemDBO> items;
  final Box<ShoppingListItemDBO> shopping;
  final Box<PlannedMealDBO> plan;
  final Box<StorageLocationDBO> locations;
  final Box<StockMovementDBO> movements;
  final bool _inMemory;

  TestPantryBoxes._(
    this.items,
    this.shopping,
    this.plan,
    this.locations,
    this.movements,
    this._inMemory,
  );

  /// [inMemory] for widget tests whose writes run in the fake-async zone,
  /// where a disk flush never completes.
  static Future<TestPantryBoxes> open({bool inMemory = false}) async {
    Hive.init('.');
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final bytes = inMemory ? Uint8List(0) : null;
    return TestPantryBoxes._(
      await Hive.openBox<PantryItemDBO>('pantry_items_$suffix', bytes: bytes),
      await Hive.openBox<ShoppingListItemDBO>(
        'pantry_shopping_$suffix',
        bytes: bytes,
      ),
      await Hive.openBox<PlannedMealDBO>('pantry_plan_$suffix', bytes: bytes),
      await Hive.openBox<StorageLocationDBO>(
        'pantry_locations_$suffix',
        bytes: bytes,
      ),
      await Hive.openBox<StockMovementDBO>(
        'pantry_movements_$suffix',
        bytes: bytes,
      ),
      inMemory,
    );
  }

  PantryRepository repository({DateTime Function()? now}) =>
      PantryRepository(items, shopping, plan, locations, movements, now: now);

  Future<void> dispose() async {
    for (final box in <Box<dynamic>>[
      items,
      shopping,
      plan,
      locations,
      movements,
    ]) {
      if (_inMemory) {
        await box.close();
      } else {
        await box.deleteFromDisk();
      }
    }
  }
}
