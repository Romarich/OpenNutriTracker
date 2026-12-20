import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';

enum IngredientAvailability {
  /// Enough in stock (or in stock with no comparable quantity).
  available,

  /// In stock, but less than the recipe needs.
  partial,
  missing,
}

class IngredientMatch {
  final RecipeIngredientEntity ingredient;
  final IngredientAvailability availability;

  /// The stocked rows that count for this ingredient, soonest to expire
  /// first.
  final List<PantryItemEntity> stock;

  /// Grams still to buy; 0 when available.
  final double missingG;

  const IngredientMatch({
    required this.ingredient,
    required this.availability,
    required this.stock,
    required this.missingG,
  });
}

class RecipeMatch {
  final RecipeEntity recipe;
  final List<IngredientMatch> ingredients;

  /// Smallest days-to-expiry among the stock this recipe would use, null
  /// when none of it has a date.
  final int? soonestExpiryDays;

  const RecipeMatch({
    required this.recipe,
    required this.ingredients,
    required this.soonestExpiryDays,
  });

  int get total => ingredients.length;

  int get availableCount => ingredients
      .where((i) => i.availability == IngredientAvailability.available)
      .length;

  /// Share of ingredients fully in stock, 0–1. A partial one counts half.
  double get coverage {
    if (ingredients.isEmpty) return 0;
    final partial = ingredients
        .where((i) => i.availability == IngredientAvailability.partial)
        .length;
    return (availableCount + partial * 0.5) / total;
  }

  bool get canCook => total > 0 && availableCount == total;

  List<IngredientMatch> get missing => ingredients
      .where((i) => i.availability != IngredientAvailability.available)
      .toList();
}
