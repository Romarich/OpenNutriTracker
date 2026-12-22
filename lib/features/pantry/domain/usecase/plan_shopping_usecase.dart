import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';

/// One thing to buy for the plan.
class PlanShoppingLine {
  final String name;
  final MealEntity meal;

  /// Grams to buy, or null when the stock row is counted in pieces and only
  /// its absence is known.
  final double? grams;

  const PlanShoppingLine(this.name, this.meal, this.grams);
}

/// What the plan needs that the stock doesn't cover.
///
/// Walks the planned meals in date order against a copy of the stock, each
/// one drawing it down as cooking would, so two meals sharing an ingredient
/// don't both count the same pack. Missing amounts of the same food are
/// summed into one line.
class PlanShoppingUseCase {
  final MatchRecipesUseCase _match;
  final PlanStockConsumptionUseCase _plan;
  final FoodNameMatcher _matcher;

  const PlanShoppingUseCase([
    this._match = const MatchRecipesUseCase(),
    this._plan = const PlanStockConsumptionUseCase(),
    this._matcher = const FoodNameMatcher(),
  ]);

  List<PlanShoppingLine> call(
    List<PlannedMealEntity> planned,
    Map<String, RecipeEntity> recipesById,
    List<PantryItemEntity> stock,
    DateTime today,
  ) {
    final virtual = {
      for (final s in stock)
        if (!s.isDeleted && !s.isPrepared && s.quantity > 0) s.id: s,
    };
    final lines = <String, PlanShoppingLine>{};
    final ordered = [...planned]..sort((a, b) => a.day.compareTo(b.day));
    for (final meal in ordered) {
      if (meal.isCooked || meal.deletedAt != null) continue;
      final recipe = recipesById[meal.recipeId];
      if (recipe == null) continue;
      final scaled = _scaled(recipe, meal.batches);
      // Food past its date by the meal's day (or today, for a meal that
      // slipped) can't be counted on.
      final usable = const PlanFreshness().usableOn(
        virtual.values,
        meal.day.isBefore(today) ? today : meal.day,
      );
      final match = _match.matchRecipe(scaled, usable, today);
      for (final missing in match.missing) {
        final food = missing.ingredient.snapshotMeal;
        final name = (food.name ?? '').trim();
        if (name.isEmpty) continue;
        final key = _matcher.tokens(name).join(' ');
        final grams = missing.missingG > 0 ? missing.missingG : null;
        final previous = lines[key];
        lines[key] = PlanShoppingLine(
          previous?.name ?? name,
          previous?.meal ?? food,
          (previous?.grams ?? 0) + (grams ?? 0) == 0
              ? null
              : (previous?.grams ?? 0) + (grams ?? 0),
        );
      }
      final change = _plan.forRecipe(match);
      for (final row in change.updated) {
        virtual[row.id] = row;
      }
      change.emptied.forEach(virtual.remove);
    }
    return lines.values.toList();
  }

  static RecipeEntity _scaled(RecipeEntity recipe, double batches) {
    if (batches == 1) return recipe;
    final servings = recipe.servingsCount;
    return recipe.copyWith(
      totalWeightG: recipe.totalWeightG * batches,
      servingsCount: servings == null
          ? null
          : (servings * batches).round().clamp(1, 1 << 20),
      ingredients: [
        for (final i in recipe.ingredients)
          i.copyWith(
            amount: i.amount * batches,
            convertedAmountG: i.convertedAmountG * batches,
          ),
      ],
    );
  }

  /// [recipe] scaled to [batches], for cooking a planned meal.
  static RecipeMatch scaledMatch(
    MatchRecipesUseCase match,
    RecipeEntity recipe,
    double batches,
    Iterable<PantryItemEntity> stock,
    DateTime today,
  ) => match.matchRecipe(_scaled(recipe, batches), stock, today);
}
