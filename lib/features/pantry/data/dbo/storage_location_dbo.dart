import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';

part 'storage_location_dbo.g.dart';

/// A place the household keeps food: the fridge, the freezer, "Armoire 1".
///
/// Stock rows point at one by [id] (`PantryItemDBO.location`). The three
/// built-in places keep the ids `fridge`, `freezer` and `cupboard`, which
/// are the values stock rows held before places could be edited, so rows
/// saved by an older build land in the right place with no migration.
///
/// [name] is null for a built-in place the user hasn't renamed: the app
/// shows it in the phone's language. Same sync-ready fields as the stock
/// (uuid, [updatedAt], [deletedAt] tombstone, [householdId]).
@HiveType(typeId: 153)
@JsonSerializable(explicitToJson: true)
class StorageLocationDBO extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String? name;

  /// Picks the icon: `fridge`, `freezer`, `cupboard`, `shelf`, `cellar` or
  /// `other`. A string so a kind added later decodes on an older build.
  @HiveField(2)
  final String kind;

  /// Position in the stock list, smallest first.
  @HiveField(3)
  final int sortOrder;

  @HiveField(4)
  final DateTime createdAt;

  @HiveField(5)
  final DateTime updatedAt;

  @HiveField(6)
  final DateTime? deletedAt;

  @HiveField(7)
  final String? householdId;

  StorageLocationDBO({
    required this.id,
    required this.name,
    required this.kind,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.householdId,
  });

  factory StorageLocationDBO.fromJson(Map<String, dynamic> json) =>
      _$StorageLocationDBOFromJson(json);

  Map<String, dynamic> toJson() => _$StorageLocationDBOToJson(this);
}
