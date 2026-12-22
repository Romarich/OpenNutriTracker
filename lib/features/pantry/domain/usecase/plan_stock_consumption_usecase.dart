import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';

/// What cooking a recipe does to the stock.
class StockChange {
  /// Rows whose quantity went down but are not used up.
  final List<PantryItemEntity> updated;

  /// Ids of rows used up entirely.
  final List<String> emptied;

  const StockChange(this.updated, this.emptied);

  bool get isEmpty => updated.isEmpty && emptied.isEmpty;
}

/// Plans which stocked rows cooking a recipe uses, soonest to expire first,
/// so the oldest pack goes before the new one. Pure: the caller writes the
/// result.
class PlanStockConsumptionUseCase {
  /// Below this many grams a row counts as used up rather than kept as a
  /// crumb.
  static const emptyThresholdG = 1.0;

  const PlanStockConsumptionUseCase();

  /// [factor] scales the recipe (2 = a double batch).
  StockChange forRecipe(RecipeMatch match, {double factor = 1}) {
    final remaining = <String, PantryItemEntity>{};
    final emptied = <String>{};
    for (final ingredient in match.ingredients) {
      var need = ingredient.ingredient.convertedAmountG * factor;
      for (final original in ingredient.stock) {
        if (need <= 0) break;
        // Rows whose weight can't be told are left for the user to adjust.
        final perUnit = original.gramsPerUnit;
        if (perUnit == null || perUnit <= 0 || emptied.contains(original.id)) {
          continue;
        }
        final row = remaining[original.id] ?? original;
        final haveG = row.quantity * perUnit;
        final takeG = haveG < need ? haveG : need;
        need -= takeG;
        final left = row.quantity - takeG / perUnit;
        final threshold = row.unit.isMass ? emptyThresholdG : 0.01;
        if (left < threshold) {
          remaining.remove(row.id);
          emptied.add(row.id);
        } else {
          remaining[row.id] = row.copyWith(quantity: left);
        }
      }
    }
    return StockChange(remaining.values.toList(), emptied.toList());
  }

  /// Takes [amount] (in the row's own unit) off one row.
  StockChange take(PantryItemEntity row, double amount) {
    final left = row.quantity - amount;
    final threshold = row.unit.isMass ? emptyThresholdG : 0.01;
    if (left < threshold) return StockChange(const [], [row.id]);
    return StockChange([row.copyWith(quantity: left)], const []);
  }
}
