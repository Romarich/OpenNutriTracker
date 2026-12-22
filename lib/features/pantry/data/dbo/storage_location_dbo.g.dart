// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'storage_location_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class StorageLocationDBOAdapter extends TypeAdapter<StorageLocationDBO> {
  @override
  final typeId = 153;

  @override
  StorageLocationDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return StorageLocationDBO(
      id: fields[0] as String,
      name: fields[1] as String?,
      kind: fields[2] as String,
      sortOrder: (fields[3] as num).toInt(),
      createdAt: fields[4] as DateTime,
      updatedAt: fields[5] as DateTime,
      deletedAt: fields[6] as DateTime?,
      householdId: fields[7] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, StorageLocationDBO obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.kind)
      ..writeByte(3)
      ..write(obj.sortOrder)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.updatedAt)
      ..writeByte(6)
      ..write(obj.deletedAt)
      ..writeByte(7)
      ..write(obj.householdId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StorageLocationDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

StorageLocationDBO _$StorageLocationDBOFromJson(Map<String, dynamic> json) =>
    StorageLocationDBO(
      id: json['id'] as String,
      name: json['name'] as String?,
      kind: json['kind'] as String,
      sortOrder: (json['sortOrder'] as num).toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.parse(json['deletedAt'] as String),
      householdId: json['householdId'] as String?,
    );

Map<String, dynamic> _$StorageLocationDBOToJson(StorageLocationDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'kind': instance.kind,
      'sortOrder': instance.sortOrder,
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'deletedAt': instance.deletedAt?.toIso8601String(),
      'householdId': instance.householdId,
    };
