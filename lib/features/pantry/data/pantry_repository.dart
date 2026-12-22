import 'dart:async';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';

/// Reads and writes the household stock and shopping list.
///
/// Rows are keyed by their uuid in both boxes, and a delete only stamps
/// `deletedAt` (a tombstone) so a later sync can tell "deleted here" from
/// "never seen here". Every write stamps `updatedAt` from [_now], which is
/// what [mergeRemoteItems] compares.
class PantryRepository {
  final Box<PantryItemDBO> _itemBox;
  final Box<ShoppingListItemDBO> _shoppingBox;
  final Box<PlannedMealDBO> _planBox;
  final Box<StorageLocationDBO> _locationBox;
  final DateTime Function() _now;

  PantryRepository(
    this._itemBox,
    this._shoppingBox,
    this._planBox,
    this._locationBox, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  DateTime now() => _now();

  /// Fires after any write to any of the boxes.
  Stream<void> watch() {
    final controller = StreamController<void>.broadcast();
    final subs = <StreamSubscription<dynamic>>[];
    controller.onListen = () {
      subs
        ..add(_itemBox.watch().listen((_) => controller.add(null)))
        ..add(_shoppingBox.watch().listen((_) => controller.add(null)))
        ..add(_planBox.watch().listen((_) => controller.add(null)))
        ..add(_locationBox.watch().listen((_) => controller.add(null)));
    };
    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
      subs.clear();
    };
    return controller.stream;
  }

  // --- Stock ---------------------------------------------------------------

  List<PantryItemEntity> getItems() => _itemBox.values
      .where((dbo) => dbo.deletedAt == null)
      .map(PantryItemEntity.fromDBO)
      .toList();

  PantryItemEntity? getItem(String id) {
    final dbo = _itemBox.get(id);
    if (dbo == null || dbo.deletedAt != null) return null;
    return PantryItemEntity.fromDBO(dbo);
  }

  Future<void> saveItem(PantryItemEntity item) =>
      _itemBox.put(item.id, item.copyWith(updatedAt: _now()).toDBO());

  Future<void> saveItems(Iterable<PantryItemEntity> items) {
    final stamp = _now();
    return _itemBox.putAll({
      for (final item in items)
        item.id: item.copyWith(updatedAt: stamp).toDBO(),
    });
  }

  Future<void> deleteItem(String id) async {
    final dbo = _itemBox.get(id);
    if (dbo == null || dbo.deletedAt != null) return;
    final stamp = _now();
    await _itemBox.put(
      id,
      PantryItemEntity.fromDBO(
        dbo,
      ).copyWith(updatedAt: stamp, deletedAt: stamp).toDBO(),
    );
  }

  /// Last-write-wins merge of rows coming from another device: a remote row
  /// replaces the local one only when its `updatedAt` is later. Tombstones
  /// merge like any other row. Not wired to anything yet — it is the entry
  /// point a household sync (#79) would call.
  Future<void> mergeRemoteItems(Iterable<PantryItemDBO> remote) async {
    final winners = <String, PantryItemDBO>{};
    for (final row in remote) {
      final local = winners[row.id] ?? _itemBox.get(row.id);
      if (local == null || row.updatedAt.isAfter(local.updatedAt)) {
        winners[row.id] = row;
      }
    }
    await _itemBox.putAll(winners);
  }

  // --- Shopping list -------------------------------------------------------

  List<ShoppingListItemEntity> getShoppingList() => _shoppingBox.values
      .where((dbo) => dbo.deletedAt == null)
      .map(ShoppingListItemEntity.fromDBO)
      .toList();

  Future<void> saveShoppingItems(Iterable<ShoppingListItemEntity> items) {
    final stamp = _now();
    return _shoppingBox.putAll({
      for (final item in items)
        item.id: item.copyWith(updatedAt: stamp).toDBO(),
    });
  }

  Future<void> deleteShoppingItems(Iterable<String> ids) async {
    final stamp = _now();
    final updates = <String, ShoppingListItemDBO>{};
    for (final id in ids) {
      final dbo = _shoppingBox.get(id);
      if (dbo == null || dbo.deletedAt != null) continue;
      updates[id] = ShoppingListItemEntity.fromDBO(
        dbo,
      ).copyWith(updatedAt: stamp, deletedAt: stamp).toDBO();
    }
    await _shoppingBox.putAll(updates);
  }

  // --- Meal plan -----------------------------------------------------------

  List<PlannedMealEntity> getPlan() => _planBox.values
      .where((dbo) => dbo.deletedAt == null)
      .map(PlannedMealEntity.fromDBO)
      .toList();

  Future<void> savePlanned(PlannedMealEntity meal) =>
      _planBox.put(meal.id, meal.copyWith(updatedAt: _now()).toDBO());

  Future<void> deletePlanned(String id) async {
    final dbo = _planBox.get(id);
    if (dbo == null || dbo.deletedAt != null) return;
    final stamp = _now();
    await _planBox.put(
      id,
      PlannedMealEntity.fromDBO(
        dbo,
      ).copyWith(updatedAt: stamp, deletedAt: stamp).toDBO(),
    );
  }

  // --- Storage places ------------------------------------------------------

  /// Writes the built-in places on a box that has never held any, so a
  /// fresh install, and an install from before places could be edited,
  /// starts with Fridge, Freezer and Cupboard. A box that held places, even
  /// only deleted ones, is left alone.
  Future<void> seedLocations() async {
    if (_locationBox.isNotEmpty) return;
    await _locationBox.putAll({
      for (final l in StorageLocationEntity.defaults) l.id: l.toDBO(),
    });
  }

  /// Places in their list order.
  List<StorageLocationEntity> getLocations() =>
      _locationBox.values
          .where((dbo) => dbo.deletedAt == null)
          .map(StorageLocationEntity.fromDBO)
          .toList()
        ..sort((a, b) {
          final byOrder = a.sortOrder.compareTo(b.sortOrder);
          return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
        });

  Future<void> saveLocation(StorageLocationEntity location) => _locationBox.put(
    location.id,
    location.copyWith(updatedAt: _now()).toDBO(),
  );

  /// Saves [ordered] with sort orders following the list.
  Future<void> reorderLocations(List<StorageLocationEntity> ordered) {
    final stamp = _now();
    return _locationBox.putAll({
      for (final (i, l) in ordered.indexed)
        l.id: l.copyWith(sortOrder: i, updatedAt: stamp).toDBO(),
    });
  }

  /// Deletes a place and moves what it held to [moveTo].
  Future<void> deleteLocation(String id, {required String moveTo}) async {
    final dbo = _locationBox.get(id);
    if (dbo == null || dbo.deletedAt != null) return;
    final stamp = _now();
    final moved = [
      for (final item in getItems())
        if (item.locationId == id) item.copyWith(locationId: moveTo),
    ];
    await saveItems(moved);
    await _locationBox.put(
      id,
      StorageLocationEntity.fromDBO(
        dbo,
      ).copyWith(updatedAt: stamp, deletedAt: stamp).toDBO(),
    );
  }

  /// Last-write-wins merge of places from another device, like
  /// [mergeRemoteItems].
  Future<void> mergeRemoteLocations(Iterable<StorageLocationDBO> remote) async {
    final winners = <String, StorageLocationDBO>{};
    for (final row in remote) {
      final local = winners[row.id] ?? _locationBox.get(row.id);
      if (local == null || row.updatedAt.isAfter(local.updatedAt)) {
        winners[row.id] = row;
      }
    }
    await _locationBox.putAll(winners);
  }

  // --- Backup --------------------------------------------------------------

  /// Every stored row, tombstones included, so a restore elsewhere also
  /// learns what was used up.
  List<PantryItemDBO> allItemRows() => _itemBox.values.toList();
  List<ShoppingListItemDBO> allShoppingRows() => _shoppingBox.values.toList();
  List<PlannedMealDBO> allPlanRows() => _planBox.values.toList();
  List<StorageLocationDBO> allLocationRows() => _locationBox.values.toList();

  /// [mergeRemoteItems] for the shopping list.
  Future<void> mergeRemoteShopping(Iterable<ShoppingListItemDBO> remote) =>
      _mergeNewest(_shoppingBox, remote, (r) => r.id, (r) => r.updatedAt);

  /// [mergeRemoteItems] for the meal plan.
  Future<void> mergeRemotePlan(Iterable<PlannedMealDBO> remote) =>
      _mergeNewest(_planBox, remote, (r) => r.id, (r) => r.updatedAt);

  static Future<void> _mergeNewest<T>(
    Box<T> box,
    Iterable<T> remote,
    String Function(T) idOf,
    DateTime Function(T) updatedAtOf,
  ) async {
    final winners = <String, T>{};
    for (final row in remote) {
      final id = idOf(row);
      final local = winners[id] ?? box.get(id);
      if (local == null || updatedAtOf(row).isAfter(updatedAtOf(local))) {
        winners[id] = row;
      }
    }
    await box.putAll(winners);
  }
}
