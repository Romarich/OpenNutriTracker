import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';

/// "What can I cook?": scores every recipe against the stock.
class MatchRecipesUseCase {
  final FoodNameMatcher _matcher;

  const MatchRecipesUseCase([this._matcher = const FoodNameMatcher()]);

  /// Recipes sorted best first: most ingredients in stock, then the one
  /// that uses up the food closest to its date, then by name. Every recipe
  /// is listed, even with nothing in stock: its missing ingredients can still
  /// go to the shopping list.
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
      matches.add(matchRecipe(recipe, ingredientsInStock, today));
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

  /// Scores [recipe] against [stock]. Food past its date on [today] does
  /// not count as available. Each ingredient draws on what the ones before it left, so
  /// two ingredients can't both count the same pack.
  RecipeMatch matchRecipe(
    RecipeEntity recipe,
    Iterable<PantryItemEntity> stock,
    DateTime today,
  ) {
    const freshness = PlanFreshness();
    final usable = <PantryItemEntity>[];
    final expired = <PantryItemEntity>[];
    for (final row in stock) {
      (freshness.expiredBy(row, today) ? expired : usable).add(row);
    }
    // Grams each weighable row still has for the ingredients to come.
    final leftG = <String, double>{};
    int? soonest;
    final ingredientMatches = <IngredientMatch>[];
    for (final ingredient in recipe.ingredients) {
      final rows = rowsFor(ingredient.snapshotMeal, usable);
      for (final row in rows) {
        final days = row.daysUntilExpiry(today);
        if (days != null && (soonest == null || days < soonest)) {
          soonest = days;
        }
      }
      final availability = _availability(
        ingredient.convertedAmountG,
        rows,
        leftG,
      );
      ingredientMatches.add(
        IngredientMatch(
          ingredient: ingredient,
          availability: availability.value,
          // Food past its date doesn't count as available, but cooking
          // anyway uses it last, so the stock still goes down.
          stock: [...rows, ...rowsFor(ingredient.snapshotMeal, expired)],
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

  /// The rows that count for [food], surest match first, then soonest to
  /// expire.
  List<PantryItemEntity> rowsFor(
    MealEntity food,
    Iterable<PantryItemEntity> stock,
  ) {
    final scored =
        [
          for (final row in stock)
            if (_matcher.quality(row.snapshotMeal, row.name, food) case final q
                when q > 0)
              (row, q),
        ]..sort((a, b) {
          final byQuality = b.$2.compareTo(a.$2);
          return byQuality != 0 ? byQuality : byExpiry(a.$1, b.$1);
        });
    return [for (final (row, _) in scored) row];
  }

  _Availability _availability(
    double neededG,
    List<PantryItemEntity> rows,
    Map<String, double> leftG,
  ) {
    if (rows.isEmpty) {
      return _Availability(IngredientAvailability.missing, neededG);
    }
    // A row whose weight can't be told (pieces of an unweighed food):
    // having it at all counts as having enough.
    if (rows.any((r) => r.gramsPerUnit == null) || neededG <= 0) {
      return const _Availability(IngredientAvailability.available, 0);
    }
    var need = neededG;
    for (final row in rows) {
      if (need <= 0) break;
      final have = leftG[row.id] ?? row.quantity * row.gramsPerUnit!;
      final take = have < need ? have : need;
      leftG[row.id] = have - take;
      need -= take;
    }
    if (need <= 0.5) {
      return const _Availability(IngredientAvailability.available, 0);
    }
    final have = neededG - need;
    return _Availability(
      have <= 0
          ? IngredientAvailability.missing
          : IngredientAvailability.partial,
      need,
    );
  }

  /// Soonest date first; rows without a date last. On a tie, the opened one
  /// first.
  static int byExpiry(PantryItemEntity a, PantryItemEntity b) {
    final ea = a.goodUntil;
    final eb = b.goodUntil;
    if (ea != null && eb == null) return -1;
    if (ea == null && eb != null) return 1;
    final byDate = ea == null ? 0 : ea.compareTo(eb!);
    if (byDate != 0) return byDate;
    if (a.isOpened != b.isOpened) return a.isOpened ? -1 : 1;
    return ea == null ? a.createdAt.compareTo(b.createdAt) : 0;
  }
}

class _Availability {
  final IngredientAvailability value;
  final double missingG;

  const _Availability(this.value, this.missingG);
}
