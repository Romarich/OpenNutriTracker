import 'dart:async';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';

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
  final DateTime Function() _now;

  PantryRepository(
    this._itemBox,
    this._shoppingBox,
    this._planBox, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  DateTime now() => _now();

  /// Fires after any write to either box.
  Stream<void> watch() {
    final controller = StreamController<void>.broadcast();
    final subs = <StreamSubscription<dynamic>>[];
    controller.onListen = () {
      subs
        ..add(_itemBox.watch().listen((_) => controller.add(null)))
        ..add(_shoppingBox.watch().listen((_) => controller.add(null)))
        ..add(_planBox.watch().listen((_) => controller.add(null)));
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
}
