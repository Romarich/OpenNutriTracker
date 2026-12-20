import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';

part 'planned_meal_dbo.g.dart';

/// A recipe the household plans to cook on a given day. Same sync-ready
/// fields as `PantryItemDBO` (uuid, [updatedAt], [deletedAt] tombstone,
/// [householdId]).
@HiveType(typeId: 152)
@JsonSerializable(explicitToJson: true)
class PlannedMealDBO extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String recipeId;

  /// Kept so the plan still reads right if the recipe is deleted.
  @HiveField(2)
  final String recipeName;

  /// The day, at local midnight.
  @HiveField(3)
  final DateTime day;

  /// `breakfast`, `lunch`, `dinner`, `snack`, or null for "some time that
  /// day".
  @HiveField(4)
  final String? mealType;

  /// How many batches of the recipe: 2 doubles every ingredient.
  @HiveField(5)
  final double batches;

  @HiveField(6)
  final DateTime? cookedAt;

  @HiveField(7)
  final DateTime createdAt;

  @HiveField(8)
  final DateTime updatedAt;

  @HiveField(9)
  final DateTime? deletedAt;

  @HiveField(10)
  final String? householdId;

  PlannedMealDBO({
    required this.id,
    required this.recipeId,
    required this.recipeName,
    required this.day,
    required this.mealType,
    required this.batches,
    required this.cookedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.householdId,
  });

  factory PlannedMealDBO.fromJson(Map<String, dynamic> json) =>
      _$PlannedMealDBOFromJson(json);

  Map<String, dynamic> toJson() => _$PlannedMealDBOToJson(this);
}
