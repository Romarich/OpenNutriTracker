import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';

part 'pantry_item_dbo.g.dart';

/// One thing the household has in stock: a raw ingredient (a pack of
/// pasta, 500 g of chicken) or a dish cooked ahead of time (#745).
///
/// Fork-only feature. Type ids 150+ are kept well away from upstream's
/// (0–30 at the time of writing) so a future upstream DBO can never collide
/// with this one when the fork is synced. Not 200 or 201: `Hive.initFlutter`
/// registers its Color and TimeOfDay adapters there.
///
/// Sync-ready by design (#79): every row carries a stable uuid, an
/// [updatedAt] for last-write-wins merges and a [deletedAt] tombstone so
/// a deletion can travel to the other phone instead of the row coming back
/// on the next sync. Nothing reads [householdId] yet: null means "only on
/// this device".
@HiveType(typeId: 150)
@JsonSerializable(explicitToJson: true)
class PantryItemDBO extends HiveObject {
  @HiveField(0)
  final String id;

  /// `ingredient` or `prepared`. Stored as a string rather than a Hive
  /// enum so a kind added later decodes on an older build instead of
  /// throwing (relevant once two phones sync at different versions).
  @HiveField(1)
  final String kind;

  @HiveField(2)
  final String name;

  /// A copy of the food as it was when stocked, like a recipe ingredient
  /// keeps one. Null for a free-text item ("restes de soupe").
  @HiveField(3)
  final MealDBO? snapshotMeal;

  @HiveField(4)
  final double quantity;

  /// `g`, `ml`, `piece` or `portion`.
  @HiveField(5)
  final String unit;

  /// The id of a `StorageLocationDBO`. Before places could be edited it
  /// held `fridge`, `freezer` or `cupboard`, which are still the ids of the
  /// built-in places.
  @HiveField(6)
  final String location;

  @HiveField(7)
  final DateTime? expiresOn;

  /// For a prepared dish: the grams one portion weighs, so eating a portion
  /// logs the right amount.
  @HiveField(8)
  final double? portionWeightG;

  /// For a prepared dish cooked from a saved recipe.
  @HiveField(9)
  final String? recipeId;

  @HiveField(10)
  final DateTime createdAt;

  @HiveField(11)
  final DateTime updatedAt;

  @HiveField(12)
  final DateTime? deletedAt;

  @HiveField(13)
  final String? householdId;

  /// An ingredient that can be eaten as it is (a yoghurt, an apple), as
  /// opposed to one that needs cooking. Null on rows saved before the field
  /// existed, read as false.
  @HiveField(14)
  final bool? readyToEat;

  /// The day the packet was opened, null while it is closed.
  @HiveField(15)
  final DateTime? openedOn;

  /// How many days the food keeps once opened, as the packet says. Can be
  /// set before opening; null when not known.
  @HiveField(16)
  final int? daysAfterOpening;

  /// The quantity when it was full, in [unit], to tell how empty it is.
  /// Null on rows saved before the field existed.
  @HiveField(17)
  final double? fullQuantity;

  PantryItemDBO({
    required this.id,
    required this.kind,
    required this.name,
    required this.snapshotMeal,
    required this.quantity,
    required this.unit,
    required this.location,
    required this.expiresOn,
    required this.portionWeightG,
    required this.recipeId,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.householdId,
    this.readyToEat,
    this.openedOn,
    this.daysAfterOpening,
    this.fullQuantity,
  });

  factory PantryItemDBO.fromJson(Map<String, dynamic> json) =>
      _$PantryItemDBOFromJson(json);

  Map<String, dynamic> toJson() => _$PantryItemDBOToJson(this);
}
