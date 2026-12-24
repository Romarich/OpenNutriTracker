import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';

/// Which stocked food will be past its date by the day a meal is planned.
///
/// A row whose last good day (its use-by date, or sooner once opened) falls before the planned day can't be counted on
/// for that meal: it is left out of the meal's stock (so the ingredient goes
/// to the shopping list) and shown as a warning. A row due on the day itself
/// still counts.
class PlanFreshness {
  final FoodNameMatcher _matcher;

  const PlanFreshness([this._matcher = const FoodNameMatcher()]);

  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

  bool expiredBy(PantryItemEntity row, DateTime day) {
    final expiry = row.goodUntil;
    return expiry != null && _date(expiry).isBefore(_date(day));
  }

  /// The stock still good on [day].
  Iterable<PantryItemEntity> usableOn(
    Iterable<PantryItemEntity> stock,
    DateTime day,
  ) => stock.where((row) => !expiredBy(row, day));

  /// Rows [recipe] would use that will be past their date on [day], soonest
  /// first.
  List<PantryItemEntity> expiringFor(
    RecipeEntity recipe,
    Iterable<PantryItemEntity> stock,
    DateTime day,
  ) {
    final rows =
        stock
            .where(
              (row) =>
                  !row.isDeleted &&
                  !row.isPrepared &&
                  row.quantity > 0 &&
                  expiredBy(row, day) &&
                  recipe.ingredients.any(
                    (i) => _matcher.sameFood(
                      row.snapshotMeal,
                      row.name,
                      i.snapshotMeal,
                    ),
                  ),
            )
            .toList()
          ..sort((a, b) => a.goodUntil!.compareTo(b.goodUntil!));
    return rows;
  }
}
