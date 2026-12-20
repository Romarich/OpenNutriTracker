// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'planned_meal_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class PlannedMealDBOAdapter extends TypeAdapter<PlannedMealDBO> {
  @override
  final typeId = 152;

  @override
  PlannedMealDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PlannedMealDBO(
      id: fields[0] as String,
      recipeId: fields[1] as String,
      recipeName: fields[2] as String,
      day: fields[3] as DateTime,
      mealType: fields[4] as String?,
      batches: (fields[5] as num).toDouble(),
      cookedAt: fields[6] as DateTime?,
      createdAt: fields[7] as DateTime,
      updatedAt: fields[8] as DateTime,
      deletedAt: fields[9] as DateTime?,
      householdId: fields[10] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, PlannedMealDBO obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.recipeId)
      ..writeByte(2)
      ..write(obj.recipeName)
      ..writeByte(3)
      ..write(obj.day)
      ..writeByte(4)
      ..write(obj.mealType)
      ..writeByte(5)
      ..write(obj.batches)
      ..writeByte(6)
      ..write(obj.cookedAt)
      ..writeByte(7)
      ..write(obj.createdAt)
      ..writeByte(8)
      ..write(obj.updatedAt)
      ..writeByte(9)
      ..write(obj.deletedAt)
      ..writeByte(10)
      ..write(obj.householdId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlannedMealDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PlannedMealDBO _$PlannedMealDBOFromJson(Map<String, dynamic> json) =>
    PlannedMealDBO(
      id: json['id'] as String,
      recipeId: json['recipeId'] as String,
      recipeName: json['recipeName'] as String,
      day: DateTime.parse(json['day'] as String),
      mealType: json['mealType'] as String?,
      batches: (json['batches'] as num).toDouble(),
      cookedAt: json['cookedAt'] == null
          ? null
          : DateTime.parse(json['cookedAt'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.parse(json['deletedAt'] as String),
      householdId: json['householdId'] as String?,
    );

Map<String, dynamic> _$PlannedMealDBOToJson(PlannedMealDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'recipeId': instance.recipeId,
      'recipeName': instance.recipeName,
      'day': instance.day.toIso8601String(),
      'mealType': instance.mealType,
      'batches': instance.batches,
      'cookedAt': instance.cookedAt?.toIso8601String(),
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'deletedAt': instance.deletedAt?.toIso8601String(),
      'householdId': instance.householdId,
    };
