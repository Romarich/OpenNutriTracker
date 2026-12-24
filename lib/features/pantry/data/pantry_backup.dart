import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';

/// The pantry's share of the app's JSON backup: one extra file in the zip
/// Settings → Export writes, holding the stock, the storage places, the
/// shopping list, the meal plan and the history. Which places are folded is this phone's
/// own business and stays out.
///
/// One file rather than four so upstream's export and import code only
/// needs one call each. Upstream builds ignore the file, and a zip without
/// it imports as before.
class PantryBackup {
  static const fileName = 'fork_pantry.json';
  static const version = 1;

  final Future<PantryRepository> Function() _openRepository;

  const PantryBackup({
    Future<PantryRepository> Function() openRepository =
        PantryModule.repository,
  }) : _openRepository = openRepository;

  /// Adds the pantry file to [archive] and returns the relative slugs of the
  /// photos its rows show, for the caller to add to the zip.
  Future<List<String>> addTo(Archive archive) async {
    final repository = await _openRepository();
    final items = repository.allItemRows();
    final shopping = repository.allShoppingRows();
    final bytes = utf8.encode(
      jsonEncode({
        'version': version,
        'locations': [
          for (final row in repository.allLocationRows()) row.toJson(),
        ],
        'items': [for (final row in items) row.toJson()],
        'shopping': [for (final row in shopping) row.toJson()],
        'plan': [for (final row in repository.allPlanRows()) row.toJson()],
        'movements': [
          for (final row in repository.allMovementRows()) row.toJson(),
        ],
      }),
    );
    archive.addFile(ArchiveFile(fileName, bytes.length, bytes));
    return {
      for (final row in items)
        if (row.deletedAt == null)
          ?UserImageStorage.sanitizeRelative(
            row.snapshotMeal?.localImagePath ?? '',
          ),
      for (final row in shopping)
        if (row.deletedAt == null)
          ?UserImageStorage.sanitizeRelative(
            row.snapshotMeal?.localImagePath ?? '',
          ),
    }.toList();
  }

  /// Parses the pantry file's [content] without writing anything, so the
  /// importer can reject a bad zip while the device is untouched. Null for a
  /// file written by a newer, incompatible build, which is skipped.
  ///
  /// Throws on malformed content.
  static PantryBackupData? parse(String content) {
    final json =
        jsonDecode(
              content,
              reviver: (key, value) {
                // "1e400" decodes to an infinity that no later export could
                // encode.
                if (value is double && !value.isFinite) {
                  throw FormatException('Not a finite number', '$key');
                }
                return value;
              },
            )
            as Map<String, dynamic>;
    if ((json['version'] as num) > version) return null;
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) fromJson) => [
      for (final row in json[key] as List? ?? const [])
        fromJson(row as Map<String, dynamic>),
    ];
    return PantryBackupData(
      rows('locations', StorageLocationDBO.fromJson),
      rows('items', PantryItemDBO.fromJson),
      rows('shopping', ShoppingListItemDBO.fromJson),
      rows('plan', PlannedMealDBO.fromJson),
      rows('movements', StockMovementDBO.fromJson),
    );
  }

  /// Merges [data] into the pantry: for each row the most recently changed
  /// copy wins, so an old backup never brings back food eaten since, and
  /// importing the same zip twice changes nothing.
  Future<void> restore(PantryBackupData data) async {
    final repository = await _openRepository();
    // Places first, so a row never shows before the place it is in.
    await repository.mergeRemoteLocations(data.locations);
    await repository.mergeRemoteItems(data.items);
    await repository.mergeRemoteShopping(data.shopping);
    await repository.mergeRemotePlan(data.plan);
    await repository.mergeRemoteMovements(data.movements);
  }
}

class PantryBackupData {
  final List<StorageLocationDBO> locations;
  final List<PantryItemDBO> items;
  final List<ShoppingListItemDBO> shopping;
  final List<PlannedMealDBO> plan;

  /// Empty in a backup made before the history existed.
  final List<StockMovementDBO> movements;

  const PantryBackupData(
    this.locations,
    this.items,
    this.shopping,
    this.plan, [
    this.movements = const [],
  ]);
}
