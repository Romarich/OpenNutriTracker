import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/household_sync/data/row_json.dart';
import 'package:opennutritracker/features/household_sync/data/sync_source.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';

/// Shares one of the pantry boxes. They all hold rows keyed by id, with
/// `updatedAt` and a `deletedAt` tombstone.
class PantrySyncSource<T extends HiveObject> extends SyncSource {
  @override
  final String kind;

  @override
  final MergePolicy policy;

  final Box<T> _box;
  final Map<String, dynamic> Function(T row) _toJson;
  final T Function(Map<String, dynamic> json) _fromJson;

  /// Hive hands back the same object until the row is written again, so an
  /// unchanged row is only converted once.
  final Expando<RowData> _converted = Expando();

  PantrySyncSource({
    required this.kind,
    required this.policy,
    required Box<T> box,
    required Map<String, dynamic> Function(T row) toJson,
    required T Function(Map<String, dynamic> json) fromJson,
  }) : _box = box,
       _toJson = toJson,
       _fromJson = fromJson;

  static PantrySyncSource<PantryItemDBO> items(Box<PantryItemDBO> box) =>
      PantrySyncSource(
        kind: 'pantry_item',
        policy: const MergePolicy(
          groups: [
            {'quantity', 'unit', 'portionWeightG', 'fullQuantity'},
          ],
          addsUpQuantities: true,
        ),
        box: box,
        toJson: (row) => row.toJson(),
        fromJson: PantryItemDBO.fromJson,
      );

  static PantrySyncSource<ShoppingListItemDBO> shopping(
    Box<ShoppingListItemDBO> box,
  ) => PantrySyncSource(
    kind: 'shopping_item',
    policy: const MergePolicy(
      groups: [
        {'quantity', 'unit'},
      ],
    ),
    box: box,
    toJson: (row) => row.toJson(),
    fromJson: ShoppingListItemDBO.fromJson,
  );

  static PantrySyncSource<PlannedMealDBO> plan(Box<PlannedMealDBO> box) =>
      PantrySyncSource(
        kind: 'planned_meal',
        policy: const MergePolicy(),
        box: box,
        toJson: (row) => row.toJson(),
        fromJson: PlannedMealDBO.fromJson,
      );

  static PantrySyncSource<StockMovementDBO> movements(
    Box<StockMovementDBO> box,
  ) => PantrySyncSource(
    kind: 'stock_movement',
    policy: const MergePolicy(),
    box: box,
    toJson: (row) => row.toJson(),
    fromJson: StockMovementDBO.fromJson,
  );

  static PantrySyncSource<StorageLocationDBO> locations(
    Box<StorageLocationDBO> box,
  ) => PantrySyncSource(
    kind: 'storage_location',
    policy: const MergePolicy(),
    box: box,
    toJson: (row) => row.toJson(),
    fromJson: StorageLocationDBO.fromJson,
  );

  /// Null for a deleted row.
  RowData? _data(T row) {
    final data = _converted[row] ??= _travel(row);
    return data['deletedAt'] == null ? data : null;
  }

  RowData _travel(T row) {
    final json = toTravelJson(_toJson(row))..remove('householdId');
    // A photo of a custom food lives on the phone that took it.
    (json['snapshotMeal'] as Map?)?.remove('localImagePath');
    return json;
  }

  @override
  Future<Map<String, RowData?>> readAll() async => {
    for (final key in _box.keys.cast<String>()) key: _data(_box.get(key) as T),
  };

  @override
  Future<RowData?> read(String id) async {
    final row = _box.get(id);
    return row == null ? null : _data(row);
  }

  @override
  DateTime? deletedAt(String id) {
    final row = _box.get(id);
    return row == null
        ? null
        : DateTime.tryParse('${_toJson(row)['deletedAt']}');
  }

  @override
  RowData normalize(RowData data) => _travel(_fromJson(fromTravelJson(data)));

  @override
  Future<void> write(String id, RowData data) {
    final json = fromTravelJson(data);
    final current = _box.get(id);
    if (current != null) {
      final before = _toJson(current);
      json['householdId'] = before['householdId'];
      final meal = json['snapshotMeal'] as Map?;
      final mealBefore = before['snapshotMeal'] as Map?;
      if (meal != null && meal['code'] == mealBefore?['code']) {
        meal['localImagePath'] = mealBefore?['localImagePath'];
      }
    }
    return _box.put(id, _fromJson(json));
  }

  @override
  Future<void> remove(String id) async {
    final row = _box.get(id);
    if (row == null) return;
    final now = DateTime.now().toIso8601String();
    await _box.put(
      id,
      _fromJson({..._toJson(row), 'deletedAt': now, 'updatedAt': now}),
    );
  }

  /// Points the rows that used recipe [from] at [to].
  Future<void> replaceRecipe(String from, String to) async {
    for (final key in _box.keys.toList()) {
      final json = _toJson(_box.get(key) as T);
      // A shopping line can name several recipes, separated by commas.
      final ids = (json['recipeId'] as String? ?? '').split(',');
      if (!ids.contains(from)) continue;
      final replaced = {for (final id in ids) id == from ? to : id}.join(',');
      await _box.put(key, _fromJson({...json, 'recipeId': replaced}));
    }
  }

  @override
  Stream<void> watch() => _box.watch().map((_) {});
}
