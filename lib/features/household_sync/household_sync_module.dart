import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/domain/usecase/delete_recipe_usecase.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/data/pantry_sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/recipe_sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/sync_state_store.dart';
import 'package:opennutritracker/features/household_sync/domain/household_sync_engine.dart';
import 'package:opennutritracker/features/household_sync/household_sync_controller.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';

/// Entry point of the fork-only household sync (issue #79): the stock,
/// shopping list, meal plan, storage places and recipes shared between
/// phones through a server at home. The food diary never leaves the phone.
///
/// Like `PantryModule`, it wires itself instead of adding lines to
/// `locator.dart` and `HiveDBProvider`. Upstream files only carry one line,
/// the call to [start] in `main.dart`.
class HouseholdSyncModule {
  static final _log = Logger('HouseholdSyncModule');
  static Future<HouseholdSyncController>? _controller;
  static HouseholdSyncController? _opened;
  static RecipeSyncSource? _recipes;
  static AppLifecycleListener? _lifecycle;

  static Future<HouseholdSyncController> controller() =>
      _controller ??= _open().catchError((Object e) {
        _controller = null;
        throw e;
      });

  /// Points [controller] at [controller] in tests; null restores the
  /// default.
  @visibleForTesting
  static void overrideForTest(HouseholdSyncController? controller) =>
      _controller = controller == null ? null : Future.value(controller);

  /// Resumes syncing at app start, if this phone shares its stock. Never
  /// throws: the app must open whatever happens here.
  static Future<void> start() async {
    try {
      (await controller()).start();
    } catch (e, stackTrace) {
      _log.severe('Household sync could not start', e, stackTrace);
    }
  }

  /// Wraps the import of a backup. While the stock is shared, a recipe
  /// changed since the backup keeps its current version, and nothing is
  /// sent until the import is complete.
  static Future<T> whileImporting<T>(Future<T> Function() import) async {
    final controller = _opened;
    final recipes = _recipes;
    if (controller == null || recipes == null || !controller.isConnected) {
      return import();
    }
    return importInto(controller, recipes, import);
  }

  @visibleForTesting
  static Future<T> importInto<T>(
    HouseholdSyncController controller,
    RecipeSyncSource recipes,
    Future<T> Function() import,
  ) => controller.whilePaused(() async {
    final putBackNewer = await recipes.guardAgainstOlderVersions();
    try {
      return await import();
    } finally {
      await putBackNewer();
    }
  });

  static Future<HouseholdSyncController> _open() async {
    final db = locator<HiveDBProvider>();
    // Opens the pantry boxes and creates the built-in storage places.
    await PantryModule.repository();
    final state = SyncStateStore(
      await db.openScopedBox<String>(SyncStateStore.boxName, ''),
    );

    final items = PantrySyncSource.items(
      await db.openScopedBox<PantryItemDBO>(PantryModule.itemBoxName, ''),
    );
    final shopping = PantrySyncSource.shopping(
      await db.openScopedBox<ShoppingListItemDBO>(
        PantryModule.shoppingBoxName,
        '',
      ),
    );
    final plan = PantrySyncSource.plan(
      await db.openScopedBox<PlannedMealDBO>(PantryModule.planBoxName, ''),
    );
    final locations = PantrySyncSource.locations(
      await db.openScopedBox<StorageLocationDBO>(
        PantryModule.locationBoxName,
        '',
      ),
    );
    final movements = PantrySyncSource.movements(
      await db.openScopedBox<StockMovementDBO>(
        PantryModule.movementBoxName,
        '',
      ),
    );
    final recipes = RecipeSyncSource(
      locator<RecipeDataSource>(),
      delete: locator<DeleteRecipeUseCase>().delete,
    );

    final sources = [locations, recipes, items, shopping, plan, movements];
    final api = HouseholdApi();
    final controller = HouseholdSyncController(
      api: api,
      state: state,
      sources: sources,
      engine: HouseholdSyncEngine(
        api: api,
        state: state,
        sources: sources,
        photos: recipes,
        onFirstReceived: mergeTwinRecipes(recipes, [items, shopping, plan]),
      ),
      onReceived: (kinds) {
        // The pantry screens follow their boxes, the recipe list doesn't.
        if (kinds.contains(recipes.kind)) {
          locator<RecipesBloc>().add(const LoadRecipesEvent());
        }
      },
    );
    _opened = controller;
    _recipes = recipes;
    _lifecycle?.dispose();
    _lifecycle = AppLifecycleListener(
      onResume: () => controller.setForeground(true),
      onPause: () => controller.setForeground(false),
    );
    return controller;
  }

  /// When a phone joins with a recipe the household already has (the same
  /// QR code imported on both), keeps the household's and points this
  /// phone's rows at it.
  static Future<void> Function(String, String, Map<String, dynamic>)
  mergeTwinRecipes(
    RecipeSyncSource recipes,
    List<PantrySyncSource> pointingAtRecipes,
  ) => (kind, id, data) async {
    if (kind != recipes.kind || await recipes.read(id) != null) return;
    final twin = recipes.findTwin(data);
    if (twin == null) return;
    for (final source in pointingAtRecipes) {
      await source.replaceRecipe(twin, id);
    }
    await recipes.remove(twin);
  };
}
