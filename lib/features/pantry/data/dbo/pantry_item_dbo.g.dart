// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pantry_item_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class PantryItemDBOAdapter extends TypeAdapter<PantryItemDBO> {
  @override
  final typeId = 150;

  @override
  PantryItemDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PantryItemDBO(
      id: fields[0] as String,
      kind: fields[1] as String,
      name: fields[2] as String,
      snapshotMeal: fields[3] as MealDBO?,
      quantity: (fields[4] as num).toDouble(),
      unit: fields[5] as String,
      location: fields[6] as String,
      expiresOn: fields[7] as DateTime?,
      portionWeightG: (fields[8] as num?)?.toDouble(),
      recipeId: fields[9] as String?,
      createdAt: fields[10] as DateTime,
      updatedAt: fields[11] as DateTime,
      deletedAt: fields[12] as DateTime?,
      householdId: fields[13] as String?,
      readyToEat: fields[14] as bool?,
      openedOn: fields[15] as DateTime?,
      daysAfterOpening: (fields[16] as num?)?.toInt(),
      fullQuantity: (fields[17] as num?)?.toDouble(),
    );
  }

  @override
  void write(BinaryWriter writer, PantryItemDBO obj) {
    writer
      ..writeByte(18)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.kind)
      ..writeByte(2)
      ..write(obj.name)
      ..writeByte(3)
      ..write(obj.snapshotMeal)
      ..writeByte(4)
      ..write(obj.quantity)
      ..writeByte(5)
      ..write(obj.unit)
      ..writeByte(6)
      ..write(obj.location)
      ..writeByte(7)
      ..write(obj.expiresOn)
      ..writeByte(8)
      ..write(obj.portionWeightG)
      ..writeByte(9)
      ..write(obj.recipeId)
      ..writeByte(10)
      ..write(obj.createdAt)
      ..writeByte(11)
      ..write(obj.updatedAt)
      ..writeByte(12)
      ..write(obj.deletedAt)
      ..writeByte(13)
      ..write(obj.householdId)
      ..writeByte(14)
      ..write(obj.readyToEat)
      ..writeByte(15)
      ..write(obj.openedOn)
      ..writeByte(16)
      ..write(obj.daysAfterOpening)
      ..writeByte(17)
      ..write(obj.fullQuantity);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PantryItemDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PantryItemDBO _$PantryItemDBOFromJson(Map<String, dynamic> json) =>
    PantryItemDBO(
      id: json['id'] as String,
      kind: json['kind'] as String,
      name: json['name'] as String,
      snapshotMeal: json['snapshotMeal'] == null
          ? null
          : MealDBO.fromJson(json['snapshotMeal'] as Map<String, dynamic>),
      quantity: (json['quantity'] as num).toDouble(),
      unit: json['unit'] as String,
      location: json['location'] as String,
      expiresOn: json['expiresOn'] == null
          ? null
          : DateTime.parse(json['expiresOn'] as String),
      portionWeightG: (json['portionWeightG'] as num?)?.toDouble(),
      recipeId: json['recipeId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.parse(json['deletedAt'] as String),
      householdId: json['householdId'] as String?,
      readyToEat: json['readyToEat'] as bool?,
      openedOn: json['openedOn'] == null
          ? null
          : DateTime.parse(json['openedOn'] as String),
      daysAfterOpening: (json['daysAfterOpening'] as num?)?.toInt(),
      fullQuantity: (json['fullQuantity'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$PantryItemDBOToJson(PantryItemDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'kind': instance.kind,
      'name': instance.name,
      'snapshotMeal': instance.snapshotMeal?.toJson(),
      'quantity': instance.quantity,
      'unit': instance.unit,
      'location': instance.location,
      'expiresOn': instance.expiresOn?.toIso8601String(),
      'portionWeightG': instance.portionWeightG,
      'recipeId': instance.recipeId,
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'deletedAt': instance.deletedAt?.toIso8601String(),
      'householdId': instance.householdId,
      'readyToEat': instance.readyToEat,
      'openedOn': instance.openedOn?.toIso8601String(),
      'daysAfterOpening': instance.daysAfterOpening,
      'fullQuantity': instance.fullQuantity,
    };
