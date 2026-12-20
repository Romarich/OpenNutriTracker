import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';

part 'shopping_list_item_dbo.g.dart';

/// One line of the household shopping list. Same sync-ready fields as
/// `PantryItemDBO` (uuid, [updatedAt], [deletedAt] tombstone, [householdId]).
@HiveType(typeId: 201)
@JsonSerializable(explicitToJson: true)
class ShoppingListItemDBO extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final MealDBO? snapshotMeal;

  @HiveField(3)
  final double? quantity;

  @HiveField(4)
  final String unit;

  @HiveField(5)
  final bool checked;

  /// The recipe whose missing ingredients put this line here, if any.
  @HiveField(6)
  final String? recipeId;

  @HiveField(7)
  final DateTime createdAt;

  @HiveField(8)
  final DateTime updatedAt;

  @HiveField(9)
  final DateTime? deletedAt;

  @HiveField(10)
  final String? householdId;

  ShoppingListItemDBO({
    required this.id,
    required this.name,
    required this.snapshotMeal,
    required this.quantity,
    required this.unit,
    required this.checked,
    required this.recipeId,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.householdId,
  });

  factory ShoppingListItemDBO.fromJson(Map<String, dynamic> json) =>
      _$ShoppingListItemDBOFromJson(json);

  Map<String, dynamic> toJson() => _$ShoppingListItemDBOToJson(this);
}
