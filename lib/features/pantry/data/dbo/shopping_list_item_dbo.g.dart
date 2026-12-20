// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shopping_list_item_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ShoppingListItemDBOAdapter extends TypeAdapter<ShoppingListItemDBO> {
  @override
  final typeId = 201;

  @override
  ShoppingListItemDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ShoppingListItemDBO(
      id: fields[0] as String,
      name: fields[1] as String,
      snapshotMeal: fields[2] as MealDBO?,
      quantity: (fields[3] as num?)?.toDouble(),
      unit: fields[4] as String,
      checked: fields[5] as bool,
      recipeId: fields[6] as String?,
      createdAt: fields[7] as DateTime,
      updatedAt: fields[8] as DateTime,
      deletedAt: fields[9] as DateTime?,
      householdId: fields[10] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, ShoppingListItemDBO obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.snapshotMeal)
      ..writeByte(3)
      ..write(obj.quantity)
      ..writeByte(4)
      ..write(obj.unit)
      ..writeByte(5)
      ..write(obj.checked)
      ..writeByte(6)
      ..write(obj.recipeId)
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
      other is ShoppingListItemDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ShoppingListItemDBO _$ShoppingListItemDBOFromJson(Map<String, dynamic> json) =>
    ShoppingListItemDBO(
      id: json['id'] as String,
      name: json['name'] as String,
      snapshotMeal: json['snapshotMeal'] == null
          ? null
          : MealDBO.fromJson(json['snapshotMeal'] as Map<String, dynamic>),
      quantity: (json['quantity'] as num?)?.toDouble(),
      unit: json['unit'] as String,
      checked: json['checked'] as bool,
      recipeId: json['recipeId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.parse(json['deletedAt'] as String),
      householdId: json['householdId'] as String?,
    );

Map<String, dynamic> _$ShoppingListItemDBOToJson(
  ShoppingListItemDBO instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'snapshotMeal': instance.snapshotMeal?.toJson(),
  'quantity': instance.quantity,
  'unit': instance.unit,
  'checked': instance.checked,
  'recipeId': instance.recipeId,
  'createdAt': instance.createdAt.toIso8601String(),
  'updatedAt': instance.updatedAt.toIso8601String(),
  'deletedAt': instance.deletedAt?.toIso8601String(),
  'householdId': instance.householdId,
};
