import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';

/// Finds the shopping-list lines for a food: same barcode or id, or the
/// same words in the name.
class ShoppingLookup {
  final FoodNameMatcher _matcher;

  const ShoppingLookup([this._matcher = const FoodNameMatcher()]);

  String _key(String? name) => _matcher.tokens(name).join(' ');

  List<ShoppingListItemEntity> linesFor(
    String? name,
    Iterable<ShoppingListItemEntity> shopping, {
    MealEntity? food,
  }) {
    final key = _key(name);
    final code = food?.code;
    return [
      for (final line in shopping)
        if (!line.isDeleted &&
            ((key.isNotEmpty && _key(line.name) == key) ||
                (code != null &&
                    code.isNotEmpty &&
                    line.snapshotMeal?.code == code)))
          line,
    ];
  }
}
