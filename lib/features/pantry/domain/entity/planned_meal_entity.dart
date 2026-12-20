import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';

class PlannedMealEntity extends Equatable {
  final String id;
  final String recipeId;
  final String recipeName;
  final DateTime day;
  final IntakeTypeEntity? mealType;
  final double batches;
  final DateTime? cookedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? householdId;

  const PlannedMealEntity({
    required this.id,
    required this.recipeId,
    required this.recipeName,
    required this.day,
    required this.createdAt,
    required this.updatedAt,
    this.mealType,
    this.batches = 1,
    this.cookedAt,
    this.deletedAt,
    this.householdId,
  });

  bool get isCooked => cookedAt != null;

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  factory PlannedMealEntity.fromDBO(PlannedMealDBO dbo) => PlannedMealEntity(
    id: dbo.id,
    recipeId: dbo.recipeId,
    recipeName: dbo.recipeName,
    day: dbo.day,
    mealType: IntakeTypeEntity.values
        .where((t) => t.name == dbo.mealType)
        .firstOrNull,
    batches: dbo.batches,
    cookedAt: dbo.cookedAt,
    createdAt: dbo.createdAt,
    updatedAt: dbo.updatedAt,
    deletedAt: dbo.deletedAt,
    householdId: dbo.householdId,
  );

  PlannedMealDBO toDBO() => PlannedMealDBO(
    id: id,
    recipeId: recipeId,
    recipeName: recipeName,
    day: day,
    mealType: mealType?.name,
    batches: batches,
    cookedAt: cookedAt,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    householdId: householdId,
  );

  PlannedMealEntity copyWith({
    DateTime? day,
    IntakeTypeEntity? mealType,
    bool clearMealType = false,
    double? batches,
    DateTime? cookedAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => PlannedMealEntity(
    id: id,
    recipeId: recipeId,
    recipeName: recipeName,
    day: day ?? this.day,
    mealType: clearMealType ? null : (mealType ?? this.mealType),
    batches: batches ?? this.batches,
    cookedAt: cookedAt ?? this.cookedAt,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    householdId: householdId,
  );

  @override
  List<Object?> get props => [
    id,
    recipeId,
    recipeName,
    day,
    mealType,
    batches,
    cookedAt,
    createdAt,
    updatedAt,
    deletedAt,
    householdId,
  ];
}
