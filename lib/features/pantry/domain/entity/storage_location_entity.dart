import 'package:equatable/equatable.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';

/// Picks a place's icon.
enum StorageKind {
  fridge,
  freezer,
  cupboard,
  shelf,
  cellar,
  other;

  static StorageKind parse(String value) => StorageKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => other,
  );
}

/// A place the household keeps food. See [StorageLocationDBO].
class StorageLocationEntity extends Equatable {
  static const fridgeId = 'fridge';
  static const freezerId = 'freezer';
  static const cupboardId = 'cupboard';

  /// Stamp of the built-in places, older than any real edit so that a
  /// rename made on either phone wins a sync.
  static final seededAt = DateTime.utc(2000);

  /// The places a new install starts with.
  static final defaults = [
    StorageLocationEntity(
      id: fridgeId,
      kind: StorageKind.fridge,
      sortOrder: 0,
      createdAt: seededAt,
      updatedAt: seededAt,
    ),
    StorageLocationEntity(
      id: freezerId,
      kind: StorageKind.freezer,
      sortOrder: 1,
      createdAt: seededAt,
      updatedAt: seededAt,
    ),
    StorageLocationEntity(
      id: cupboardId,
      kind: StorageKind.cupboard,
      sortOrder: 2,
      createdAt: seededAt,
      updatedAt: seededAt,
    ),
  ];

  final String id;

  /// Null for a built-in place that keeps its translated name.
  final String? name;
  final StorageKind kind;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? householdId;

  const StorageLocationEntity({
    required this.id,
    required this.kind,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.name,
    this.deletedAt,
    this.householdId,
  });

  bool get isDeleted => deletedAt != null;

  factory StorageLocationEntity.fromDBO(StorageLocationDBO dbo) =>
      StorageLocationEntity(
        id: dbo.id,
        name: dbo.name,
        kind: StorageKind.parse(dbo.kind),
        sortOrder: dbo.sortOrder,
        createdAt: dbo.createdAt,
        updatedAt: dbo.updatedAt,
        deletedAt: dbo.deletedAt,
        householdId: dbo.householdId,
      );

  StorageLocationDBO toDBO() => StorageLocationDBO(
    id: id,
    name: name,
    kind: kind.name,
    sortOrder: sortOrder,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    householdId: householdId,
  );

  StorageLocationEntity copyWith({
    String? name,
    StorageKind? kind,
    int? sortOrder,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => StorageLocationEntity(
    id: id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    householdId: householdId,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    kind,
    sortOrder,
    createdAt,
    updatedAt,
    deletedAt,
    householdId,
  ];
}
