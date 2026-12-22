import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';

class ShoppingListItemEntity extends Equatable {
  final String id;
  final String name;
  final MealEntity? snapshotMeal;
  final double? quantity;
  final PantryUnit unit;
  final bool checked;
  final String? recipeId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? householdId;

  const ShoppingListItemEntity({
    required this.id,
    required this.name,
    required this.snapshotMeal,
    required this.quantity,
    required this.unit,
    required this.checked,
    required this.createdAt,
    required this.updatedAt,
    this.recipeId,
    this.deletedAt,
    this.householdId,
  });

  bool get isDeleted => deletedAt != null;

  factory ShoppingListItemEntity.fromDBO(ShoppingListItemDBO dbo) =>
      ShoppingListItemEntity(
        id: dbo.id,
        name: dbo.name,
        snapshotMeal: dbo.snapshotMeal == null
            ? null
            : MealEntity.fromMealDBO(dbo.snapshotMeal!),
        quantity: dbo.quantity,
        unit: PantryUnit.parse(dbo.unit),
        checked: dbo.checked,
        recipeId: dbo.recipeId,
        createdAt: dbo.createdAt,
        updatedAt: dbo.updatedAt,
        deletedAt: dbo.deletedAt,
        householdId: dbo.householdId,
      );

  ShoppingListItemDBO toDBO() => ShoppingListItemDBO(
    id: id,
    name: name,
    snapshotMeal: snapshotMeal == null
        ? null
        : MealDBO.fromMealEntity(snapshotMeal!),
    quantity: quantity,
    unit: unit.name,
    checked: checked,
    recipeId: recipeId,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    householdId: householdId,
  );

  /// The recipes whose missing ingredients this line covers. Several ids
  /// are stored comma-separated in [recipeId], so the row format doesn't
  /// change.
  Set<String> get recipeIds => {
    ...?recipeId?.split(',').where((id) => id.isNotEmpty),
  };

  ShoppingListItemEntity copyWith({
    bool? checked,
    double? quantity,
    Set<String>? recipeIds,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => ShoppingListItemEntity(
    id: id,
    name: name,
    snapshotMeal: snapshotMeal,
    quantity: quantity ?? this.quantity,
    unit: unit,
    checked: checked ?? this.checked,
    recipeId: recipeIds == null
        ? recipeId
        : (recipeIds.isEmpty ? null : recipeIds.join(',')),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    householdId: householdId,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    snapshotMeal,
    quantity,
    unit,
    checked,
    recipeId,
    createdAt,
    updatedAt,
    deletedAt,
    householdId,
  ];
}
