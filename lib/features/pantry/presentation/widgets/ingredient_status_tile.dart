import 'package:flutter/material.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/shopping_lookup.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

/// The unticked shopping lines for [ingredient].
List<ShoppingListItemEntity> openLinesFor(
  IngredientMatch ingredient,
  Iterable<ShoppingListItemEntity> shopping,
) {
  final food = ingredient.ingredient.snapshotMeal;
  return const ShoppingLookup()
      .linesFor(food.name, shopping, food: food)
      .where((l) => !l.checked)
      .toList();
}

/// Whether every ingredient [match] lacks is already on the list.
bool allMissingListed(
  RecipeMatch match,
  Iterable<ShoppingListItemEntity> shopping,
) => match.missing.every((i) => openLinesFor(i, shopping).isNotEmpty);

/// One recipe ingredient: in stock and where, short, or already on the
/// shopping list.
class IngredientStatusTile extends StatelessWidget {
  final IngredientMatch ingredient;
  final List<ShoppingListItemEntity> shopping;
  final List<StorageLocationEntity> locations;

  const IngredientStatusTile({
    super.key,
    required this.ingredient,
    required this.shopping,
    required this.locations,
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final food = ingredient.ingredient.snapshotMeal;
    final available = ingredient.availability;
    final places = {
      for (final row in ingredient.stock)
        if (row.quantity > 0)
          s.locationLabel(
            locations.where((l) => l.id == row.locationId).firstOrNull,
          ),
    }.join(', ');
    final lines = available == IngredientAvailability.available
        ? const <ShoppingListItemEntity>[]
        : openLinesFor(ingredient, shopping);
    final listed = lines.isNotEmpty;
    final listedQuantity = lines.fold<double?>(
      null,
      (sum, l) => l.quantity == null ? sum : (sum ?? 0) + l.quantity!,
    );
    final parts = <String>[
      switch (available) {
        IngredientAvailability.available => s.inStock,
        IngredientAvailability.partial => s.missingAmount(
          s.amount(ingredient.missingG.ceilToDouble(), PantryUnit.g),
        ),
        IngredientAvailability.missing => listed ? '' : s.missing,
      },
      if (places.isNotEmpty) places,
      if (listed)
        s.onShoppingList(
          listedQuantity == null
              ? null
              : s.amount(listedQuantity, lines.first.unit),
        ),
    ].where((p) => p.isNotEmpty).toList();
    return ListTile(
      dense: true,
      leading: Icon(
        switch (available) {
          IngredientAvailability.available => Icons.check,
          _ when listed => Icons.shopping_cart_outlined,
          IngredientAvailability.partial => Icons.timelapse,
          IngredientAvailability.missing => Icons.close,
        },
        size: 18,
        color: available == IngredientAvailability.available
            ? scheme.primary
            : (listed ? scheme.tertiary : null),
      ),
      title: Text(
        food.name ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(parts.join(' · '), maxLines: 2),
      trailing: Text(
        s.amount(ingredient.ingredient.convertedAmountG, PantryUnit.g),
      ),
    );
  }
}
