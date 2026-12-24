// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stock_movement_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class StockMovementDBOAdapter extends TypeAdapter<StockMovementDBO> {
  @override
  final typeId = 154;

  @override
  StockMovementDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return StockMovementDBO(
      id: fields[0] as String,
      itemId: fields[1] as String,
      itemName: fields[2] as String,
      amount: (fields[3] as num).toDouble(),
      unit: fields[4] as String,
      reason: fields[5] as String,
      intakeId: fields[6] as String?,
      emptied: fields[7] as bool,
      createdAt: fields[8] as DateTime,
      updatedAt: fields[9] as DateTime,
      deletedAt: fields[10] as DateTime?,
      householdId: fields[11] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, StockMovementDBO obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.itemId)
      ..writeByte(2)
      ..write(obj.itemName)
      ..writeByte(3)
      ..write(obj.amount)
      ..writeByte(4)
      ..write(obj.unit)
      ..writeByte(5)
      ..write(obj.reason)
      ..writeByte(6)
      ..write(obj.intakeId)
      ..writeByte(7)
      ..write(obj.emptied)
      ..writeByte(8)
      ..write(obj.createdAt)
      ..writeByte(9)
      ..write(obj.updatedAt)
      ..writeByte(10)
      ..write(obj.deletedAt)
      ..writeByte(11)
      ..write(obj.householdId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StockMovementDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

StockMovementDBO _$StockMovementDBOFromJson(Map<String, dynamic> json) =>
    StockMovementDBO(
      id: json['id'] as String,
      itemId: json['itemId'] as String,
      itemName: json['itemName'] as String,
      amount: (json['amount'] as num).toDouble(),
      unit: json['unit'] as String,
      reason: json['reason'] as String,
      intakeId: json['intakeId'] as String?,
      emptied: json['emptied'] as bool,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.parse(json['deletedAt'] as String),
      householdId: json['householdId'] as String?,
    );

Map<String, dynamic> _$StockMovementDBOToJson(StockMovementDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'itemId': instance.itemId,
      'itemName': instance.itemName,
      'amount': instance.amount,
      'unit': instance.unit,
      'reason': instance.reason,
      'intakeId': instance.intakeId,
      'emptied': instance.emptied,
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'deletedAt': instance.deletedAt?.toIso8601String(),
      'householdId': instance.householdId,
    };
