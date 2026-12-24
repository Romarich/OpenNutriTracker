import 'package:flutter/foundation.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/data/pantry_view_prefs.dart';

/// Entry point of the fork-only pantry feature.
///
/// It wires itself lazily, the first time the screen opens, instead of
/// adding lines to `locator.dart` and `HiveDBProvider`: those two files
/// change upstream almost every week, and every line the fork adds there
/// is a merge conflict waiting to happen.
///
/// The boxes are global (empty profile suffix), like the recipe library:
/// the fridge belongs to the household, not to one profile.
class PantryModule {
  static const itemBoxName = 'PantryItemBox';
  static const shoppingBoxName = 'PantryShoppingListBox';
  static const planBoxName = 'PantryMealPlanBox';
  static const locationBoxName = 'PantryLocationBox';
  static const movementBoxName = 'PantryMovementBox';
  static const viewPrefsBoxName = 'PantryViewPrefsBox';

  static Future<PantryRepository>? _repository;
  static Future<PantryViewPrefs>? _viewPrefs;

  /// This phone's display choices. Falls back to unsaved choices when the
  /// box can't be opened (and in tests, where no database is set up).
  static Future<PantryViewPrefs> viewPrefs() => _viewPrefs ??=
      Future.sync(
            () => locator<HiveDBProvider>().openScopedBox<dynamic>(
              viewPrefsBoxName,
              '',
            ),
          )
          .then(PantryViewPrefs.new)
          .catchError((Object _) => PantryViewPrefs.inMemory());

  /// Points [repository] at [repository] in tests; null restores the
  /// default.
  @visibleForTesting
  static void overrideForTest(PantryRepository? repository) {
    _repository = repository == null ? null : Future.value(repository);
    _viewPrefs = repository == null
        ? null
        : Future.value(PantryViewPrefs.inMemory());
  }

  static Future<PantryRepository> repository() =>
      _repository ??= _open().catchError((Object e) {
        _repository = null;
        throw e;
      });

  static Future<PantryRepository> _open() async {
    final db = locator<HiveDBProvider>();
    final items = await db.openScopedBox<PantryItemDBO>(itemBoxName, '');
    final shopping = await db.openScopedBox<ShoppingListItemDBO>(
      shoppingBoxName,
      '',
    );
    final plan = await db.openScopedBox<PlannedMealDBO>(planBoxName, '');
    final locations = await db.openScopedBox<StorageLocationDBO>(
      locationBoxName,
      '',
    );
    final movements = await db.openScopedBox<StockMovementDBO>(
      movementBoxName,
      '',
    );
    final repository = PantryRepository(
      items,
      shopping,
      plan,
      locations,
      movements,
    );
    await repository.seedLocations();
    return repository;
  }
}
