import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/data/pantry_sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/recipe_sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/sync_source.dart';
import 'package:opennutritracker/features/household_sync/data/sync_state_store.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/domain/household_sync_engine.dart';
import 'package:opennutritracker/features/household_sync/household_sync_controller.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';

/// The boxes, recipes and sync of one simulated phone.
class TestPhone {
  static var _count = 0;

  final String _suffix;
  final Directory directory;
  final Box<PantryItemDBO> itemBox;
  final PantryRepository pantry;
  final RecipeDataSource recipes;
  final SyncStateStore state;
  final Box<String> stateBox;
  final List<Box<dynamic>> _boxes;
  final HouseholdSyncController controller;
  final HouseholdSyncEngine engine;
  final FlakyClient network;
  final RecipeSyncSource recipeSource;

  /// This phone's clock.
  Duration clockOffset;

  TestPhone._(
    this._suffix,
    this.directory,
    this.itemBox,
    this.pantry,
    this.recipes,
    this.state,
    this.stateBox,
    this._boxes,
    this.controller,
    this.engine,
    this.network,
    this.recipeSource,
    this.clockOffset,
  );

  /// [inMemory] for widget tests, whose fake clock never lets a disk write
  /// finish.
  static Future<TestPhone> create(
    http.Client client, {
    bool inMemory = false,
  }) async {
    final suffix = '${DateTime.now().microsecondsSinceEpoch}_${_count++}';
    final directory = await Directory.systemTemp.createTemp('phone');
    Hive.init(directory.path);
    Future<Box<T>> open<T>(String name) => Hive.openBox<T>(
      '$name$suffix',
      path: inMemory ? null : directory.path,
      bytes: inMemory ? Uint8List(0) : null,
    );

    final items = await open<PantryItemDBO>('items');
    final shopping = await open<ShoppingListItemDBO>('shopping');
    final plan = await open<PlannedMealDBO>('plan');
    final locations = await open<StorageLocationDBO>('locations');
    final movements = await open<StockMovementDBO>('movements');
    final recipeBox = await open<RecipeDBO>('recipes');
    final stateBox = await open<String>('state');

    late final TestPhone phone;
    final pantry = PantryRepository(
      items,
      shopping,
      plan,
      locations,
      movements,
      now: () => DateTime.now().add(phone.clockOffset),
    );
    await pantry.seedLocations();
    final recipes = RecipeDataSource(_RecipesOnly(recipeBox));
    final state = SyncStateStore(stateBox);
    final network = FlakyClient(client);
    final api = HouseholdApi(client: network);
    final itemSource = PantrySyncSource.items(items);
    final shoppingSource = PantrySyncSource.shopping(shopping);
    final planSource = PantrySyncSource.plan(plan);
    final recipeSource = RecipeSyncSource(
      recipes,
      delete: recipes.deleteRecipe,
      photoDirectory: () async => directory,
    );
    final sources = <SyncSource>[
      PantrySyncSource.locations(locations),
      recipeSource,
      itemSource,
      shoppingSource,
      planSource,
      PantrySyncSource.movements(movements),
    ];
    final engine = HouseholdSyncEngine(
      api: api,
      state: state,
      sources: sources,
      photos: recipeSource,
      onFirstReceived: HouseholdSyncModule.mergeTwinRecipes(recipeSource, [
        itemSource,
        shoppingSource,
        planSource,
      ]),
    );
    return phone = TestPhone._(
      suffix,
      directory,
      items,
      pantry,
      recipes,
      state,
      stateBox,
      [items, shopping, plan, locations, movements, recipeBox, stateBox],
      HouseholdSyncController(
        api: api,
        state: state,
        engine: engine,
        sources: sources,
      ),
      engine,
      network,
      recipeSource,
      Duration.zero,
    );
  }

  Future<void> join(HouseholdInvite invite) => controller.join(invite, _suffix);

  /// Syncs and fails the test if it didn't work.
  Future<void> sync() async {
    await controller.syncNow();
    if (controller.failure != null) throw controller.failure!;
    if (controller.massDeletion != null) throw controller.massDeletion!;
  }

  Future<void> saveRecipe(RecipeEntity recipe) =>
      recipes.saveRecipe(recipe.toDBO());

  RecipeEntity? recipe(String id) {
    final dbo = recipes.getRecipeById(id);
    return dbo == null ? null : RecipeEntity.fromDBO(dbo);
  }

  /// Everything shared, in a form two phones can be compared on.
  Map<String, Object?> get contents => {
    for (final i in pantry.getItems())
      'item ${i.id}': [
        i.name,
        i.quantity,
        i.unit,
        i.locationId,
        i.expiresOn,
        i.openedOn,
        i.daysAfterOpening,
      ],
    for (final s in pantry.getShoppingList())
      'shopping ${s.id}': [s.name, s.quantity, s.checked],
    for (final p in pantry.getPlan())
      'plan ${p.id}': [p.recipeId, p.day, p.batches, p.cookedAt],
    for (final l in pantry.getLocations())
      'place ${l.id}': [l.name, l.sortOrder],
    for (final m in pantry.getMovements())
      'movement ${m.id}': [m.itemId, m.amount, m.reason],
    for (final r in recipes.getAllRecipes())
      'recipe ${r.id}': [r.name, r.totalWeightG, r.ingredients.length],
  };

  Future<void> dispose() async {
    controller.dispose();
    for (final box in _boxes) {
      await box.close();
    }
    await directory.delete(recursive: true);
  }
}

/// A phone's network: can be cut, or lose the answer to a request the
/// server did handle.
class FlakyClient extends http.BaseClient {
  final http.Client _inner;
  bool online = true;
  bool loseNextSyncAnswer = false;

  /// Runs just before a sync request leaves.
  Future<void> Function()? beforeSync;

  FlakyClient(this._inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!online) throw http.ClientException('offline');
    final isSync = request.url.path.endsWith('/sync');
    if (isSync) {
      final hook = beforeSync;
      beforeSync = null;
      await hook?.call();
    }
    final response = await _inner.send(request);
    if (isSync && loseNextSyncAnswer) {
      loseNextSyncAnswer = false;
      await response.stream.drain<void>();
      throw http.ClientException('connection reset');
    }
    return response;
  }
}

class _RecipesOnly implements HiveDBProvider {
  @override
  final Box<RecipeDBO> recipeBox;

  _RecipesOnly(this.recipeBox);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List photoBytes(int seed) =>
    Uint8List.fromList([for (var i = 0; i < 4000; i++) (i * seed) % 251]);
