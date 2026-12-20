import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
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
}) => PantryItemEntity(
  id: id,
  kind: kind,
  name: name,
  snapshotMeal: meal,
  quantity: quantity,
  unit: unit,
  location: PantryLocation.fridge,
  expiresOn: expiresOn,
  portionWeightG: portionWeightG,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);
