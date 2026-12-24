import 'dart:async';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';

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
  final Box<StockMovementDBO> _movementBox;
  final DateTime Function() _now;

  PantryRepository(
    this._itemBox,
    this._shoppingBox,
    this._planBox,
    this._locationBox,
    this._movementBox, {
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
        ..add(_locationBox.watch().listen((_) => controller.add(null)))
        ..add(_movementBox.watch().listen((_) => controller.add(null)));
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

  Future<void> saveItem(PantryItemEntity item) => saveItems([item]);

  Future<void> saveItems(Iterable<PantryItemEntity> items) {
    final stamp = _now();
    return _itemBox.putAll({
      for (final item in items)
        item.id: _withFullQuantity(item).copyWith(updatedAt: stamp).toDBO(),
    });
  }

  /// Keeps `fullQuantity` true to its meaning: the most the row held, in
  /// its current unit.
  PantryItemEntity _withFullQuantity(PantryItemEntity item) {
    final before = _itemBox.get(item.id);
    if (before != null && before.unit != item.unit.name) {
      return item.copyWith(fullQuantity: item.quantity);
    }
    final full = item.fullQuantity ?? before?.quantity ?? item.quantity;
    return item.copyWith(
      fullQuantity: item.quantity > full ? item.quantity : full,
    );
  }

  /// Saves what the user changed on an item's form. A new quantity on a
  /// packet nothing was taken from corrects its size; otherwise it corrects
  /// what is left, and shows in the history.
  Future<void> editItem(PantryItemEntity item) async {
    final before = getItem(item.id);
    if (before == null || before.unit != item.unit) return saveItem(item);
    final untouched =
        !before.isOpened &&
        (before.fullQuantity == null || before.fullQuantity == before.quantity);
    if (before.quantity == item.quantity || untouched) {
      return saveItem(
        untouched ? item.copyWith(fullQuantity: item.quantity) : item,
      );
    }
    final movement = _movement(
      before,
      before.quantity - item.quantity,
      StockMovementReason.corrected,
    );
    await saveItem(item);
    await _movementBox.put(movement.id, movement.toDBO());
  }

  /// How long this food kept once opened the last time the user said so,
  /// used-up packets included.
  int? knownDaysAfterOpening(MealEntity? meal, String name) {
    const matcher = FoodNameMatcher();
    final wanted = matcher.normalize(name);
    PantryItemDBO? latest;
    for (final row in _itemBox.values) {
      if (row.daysAfterOpening == null) continue;
      final code = meal?.code;
      final same =
          (code != null && code.isNotEmpty && row.snapshotMeal?.code == code) ||
          (wanted.isNotEmpty && matcher.normalize(row.name) == wanted);
      if (!same) continue;
      if (latest == null || row.updatedAt.isAfter(latest.updatedAt)) {
        latest = row;
      }
    }
    return latest?.daysAfterOpening;
  }

  /// Marks [item] as opened on [on]. When only [quantity] of it was opened
  /// (one bottle out of three), the rest becomes a closed row of its own.
  Future<void> openItem(
    PantryItemEntity item, {
    required DateTime on,
    int? daysAfterOpening,
    double? quantity,
  }) => saveItems(
    _split(
      item.copyWith(
        openedOn: DateTime(on.year, on.month, on.day),
        daysAfterOpening: daysAfterOpening,
        clearDaysAfterOpening: daysAfterOpening == null,
      ),
      quantity ?? item.quantity,
      full: quantity,
    ),
  );

  /// [opened] cut down to [quantity], plus a closed row for the rest. The
  /// opened packet keeps the id, so that undoing something taken from it
  /// goes back to it.
  List<PantryItemEntity> _split(
    PantryItemEntity opened,
    double quantity, {
    double? full,
  }) {
    final rest = opened.quantity - quantity;
    if (rest <= 0.001) return [opened];
    return [
      opened.copyWith(quantity: quantity, fullQuantity: full ?? quantity),
      opened.copyWith(
        id: IdGenerator.getUniqueID(),
        quantity: rest,
        fullQuantity: rest,
        clearOpenedOn: true,
      ),
    ];
  }

  // --- Taking from the stock -------------------------------------------------

  StockMovementEntity _movement(
    PantryItemEntity item,
    double amount,
    StockMovementReason reason, {
    bool emptied = false,
    String? intakeId,
    DateTime? at,
  }) {
    final now = _now();
    return StockMovementEntity(
      id: IdGenerator.getUniqueID(),
      itemId: item.id,
      itemName: item.name,
      amount: amount,
      unit: item.unit,
      reason: reason,
      intakeId: intakeId,
      emptied: emptied,
      createdAt: at ?? now,
      updatedAt: now,
    );
  }

  /// Writes [change] and what it took to the history. Returns the
  /// movements.
  ///
  /// Taking from a closed packet opens it, when how long it keeps once
  /// opened is known: without it, "opened" would say nothing useful.
  Future<List<StockMovementEntity>> applyChange(
    StockChange change,
    StockMovementReason reason, {
    String? intakeId,
    DateTime? at,
  }) async {
    final movements = <StockMovementEntity>[];
    final saved = <PantryItemEntity>[];
    for (final after in change.updated) {
      final before = getItem(after.id);
      if (before == null) continue;
      movements.add(
        _movement(
          before,
          before.quantity - after.quantity,
          reason,
          intakeId: intakeId,
          at: at,
        ),
      );
      saved.addAll(
        reason == StockMovementReason.corrected
            ? [after]
            : _openedByTaking(after),
      );
    }
    for (final id in change.emptied) {
      final before = getItem(id);
      if (before == null) continue;
      movements.add(
        _movement(
          before,
          before.quantity,
          reason,
          emptied: true,
          intakeId: intakeId,
          at: at,
        ),
      );
    }
    await saveItems(saved);
    for (final id in change.emptied) {
      await deleteItem(id);
    }
    await _movementBox.putAll({for (final m in movements) m.id: m.toDBO()});
    return movements;
  }

  List<PantryItemEntity> _openedByTaking(PantryItemEntity left) {
    if (left.isOpened || left.isPrepared || left.daysAfterOpening == null) {
      return [left];
    }
    if (!left.unit.isMass) return [left];
    final pack = left.packQuantity;
    // What is left in the packet that was started: all of it when the size
    // of a packet isn't known, nothing when whole packets were finished.
    final started = pack == null ? left.quantity : left.quantity % pack;
    if (started < PlanStockConsumptionUseCase.emptyThresholdG ||
        (pack != null &&
            pack - started < PlanStockConsumptionUseCase.emptyThresholdG)) {
      return [left];
    }
    final now = _now();
    return _split(
      left.copyWith(openedOn: DateTime(now.year, now.month, now.day)),
      started,
      full: pack,
    );
  }

  /// Sets what is left of [item] to [quantity], for when the count drifted.
  Future<void> setRemaining(PantryItemEntity item, double quantity) async {
    final before = getItem(item.id);
    if (before == null || before.quantity == quantity) return;
    await applyChange(
      quantity <= 0
          ? StockChange(const [], [item.id])
          : StockChange([before.copyWith(quantity: quantity)], const []),
      StockMovementReason.corrected,
    );
  }

  /// The history, latest first; of one item when [itemId] is given.
  List<StockMovementEntity> getMovements({String? itemId}) =>
      _movementBox.values
          .where(
            (m) =>
                m.deletedAt == null && (itemId == null || m.itemId == itemId),
          )
          .map(StockMovementEntity.fromDBO)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// What diary entry [intakeId] took from the stock.
  List<StockMovementEntity> movementsOfIntake(String intakeId) => [
    for (final m in _movementBox.values)
      if (m.deletedAt == null && m.intakeId == intakeId)
        StockMovementEntity.fromDBO(m),
  ];

  /// Hands what entry [from] took to entry [to], which replaces it.
  Future<void> moveIntake(String from, String to) {
    final now = _now();
    return _movementBox.putAll({
      for (final m in movementsOfIntake(from))
        m.id: m.copyWith(intakeId: to, updatedAt: now).toDBO(),
    });
  }

  /// Takes [movement] out of the history and puts what it took back.
  ///
  /// An item it used up comes back; one deleted by hand since does not. If
  /// the item's unit changed since, only the history is corrected.
  Future<void> undoMovement(StockMovementEntity movement) async {
    final stamp = _now();
    final dbo = _itemBox.get(movement.itemId);
    if (dbo != null && dbo.unit == movement.unit.name) {
      final item = PantryItemEntity.fromDBO(dbo);
      final usedUpBy = [
        for (final m in getMovements(itemId: movement.itemId))
          if (m.emptied) m,
      ];
      final base = item.isDeleted ? 0.0 : item.quantity;
      final quantity = base + movement.amount;
      if (quantity > 0 && (!item.isDeleted || usedUpBy.isNotEmpty)) {
        await saveItem(item.copyWith(quantity: quantity, clearDeletedAt: true));
        // It is back: from here on, deleting it is the user's doing.
        await _movementBox.putAll({
          for (final m in usedUpBy)
            m.id: m.copyWith(emptied: false, updatedAt: stamp).toDBO(),
        });
      }
    }
    await _movementBox.put(
      movement.id,
      movement.copyWith(updatedAt: stamp, deletedAt: stamp).toDBO(),
    );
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
  List<StockMovementDBO> allMovementRows() => _movementBox.values.toList();

  /// [mergeRemoteItems] for the shopping list.
  Future<void> mergeRemoteShopping(Iterable<ShoppingListItemDBO> remote) =>
      _mergeNewest(_shoppingBox, remote, (r) => r.id, (r) => r.updatedAt);

  /// [mergeRemoteItems] for the meal plan.
  Future<void> mergeRemotePlan(Iterable<PlannedMealDBO> remote) =>
      _mergeNewest(_planBox, remote, (r) => r.id, (r) => r.updatedAt);

  /// [mergeRemoteItems] for the history.
  Future<void> mergeRemoteMovements(Iterable<StockMovementDBO> remote) =>
      _mergeNewest(_movementBox, remote, (r) => r.id, (r) => r.updatedAt);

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
