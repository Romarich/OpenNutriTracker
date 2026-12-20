import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';

/// "What can I cook?": scores every recipe against the stock.
class MatchRecipesUseCase {
  final FoodNameMatcher _matcher;

  const MatchRecipesUseCase([this._matcher = const FoodNameMatcher()]);

  /// Recipes sorted best first: most ingredients in stock, then the one
  /// that uses up the food closest to its date, then by name. Recipes with
  /// no ingredient in stock at all are left out.
  List<RecipeMatch> call(
    List<RecipeEntity> recipes,
    List<PantryItemEntity> stock,
    DateTime today,
  ) {
    final ingredientsInStock = stock.where(
      (s) => !s.isDeleted && !s.isPrepared && s.quantity > 0,
    );
    final matches = <RecipeMatch>[];
    for (final recipe in recipes) {
      final match = matchRecipe(recipe, ingredientsInStock, today);
      if (match.ingredients.any(
        (i) => i.availability != IngredientAvailability.missing,
      )) {
        matches.add(match);
      }
    }
    matches.sort((a, b) {
      final byCoverage = b.coverage.compareTo(a.coverage);
      if (byCoverage != 0) return byCoverage;
      final ea = a.soonestExpiryDays ?? 1 << 30;
      final eb = b.soonestExpiryDays ?? 1 << 30;
      final byExpiry = ea.compareTo(eb);
      if (byExpiry != 0) return byExpiry;
      return a.recipe.name.toLowerCase().compareTo(b.recipe.name.toLowerCase());
    });
    return matches;
  }

  RecipeMatch matchRecipe(
    RecipeEntity recipe,
    Iterable<PantryItemEntity> stock,
    DateTime today,
  ) {
    int? soonest;
    final ingredientMatches = <IngredientMatch>[];
    for (final ingredient in recipe.ingredients) {
      final rows =
          stock
              .where(
                (s) => _matcher.sameFood(
                  s.snapshotMeal,
                  s.name,
                  ingredient.snapshotMeal,
                ),
              )
              .toList()
            ..sort(byExpiry);
      for (final row in rows) {
        final days = row.daysUntilExpiry(today);
        if (days != null && (soonest == null || days < soonest)) {
          soonest = days;
        }
      }
      final availability = _availability(ingredient.convertedAmountG, rows);
      ingredientMatches.add(
        IngredientMatch(
          ingredient: ingredient,
          availability: availability.value,
          stock: rows,
          missingG: availability.missingG,
        ),
      );
    }
    return RecipeMatch(
      recipe: recipe,
      ingredients: ingredientMatches,
      soonestExpiryDays: soonest,
    );
  }

  _Availability _availability(double neededG, List<PantryItemEntity> rows) {
    if (rows.isEmpty) {
      return _Availability(IngredientAvailability.missing, neededG);
    }
    // A row counted in pieces or portions can't be weighed against the
    // recipe: having it at all counts as having enough.
    if (rows.any((r) => !r.unit.isMass) || neededG <= 0) {
      return const _Availability(IngredientAvailability.available, 0);
    }
    final have = rows.fold<double>(0, (sum, r) => sum + r.quantity);
    if (have + 0.5 >= neededG) {
      return const _Availability(IngredientAvailability.available, 0);
    }
    return _Availability(IngredientAvailability.partial, neededG - have);
  }

  /// Soonest date first; rows without a date last.
  static int byExpiry(PantryItemEntity a, PantryItemEntity b) {
    final ea = a.expiresOn;
    final eb = b.expiresOn;
    if (ea == null && eb == null) return a.createdAt.compareTo(b.createdAt);
    if (ea == null) return 1;
    if (eb == null) return -1;
    return ea.compareTo(eb);
  }
}

class _Availability {
  final IngredientAvailability value;
  final double missingG;

  const _Availability(this.value, this.missingG);
}
