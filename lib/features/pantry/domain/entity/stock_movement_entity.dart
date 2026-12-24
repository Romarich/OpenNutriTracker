import 'package:equatable/equatable.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';

enum StockMovementReason {
  /// Logged in a diary.
  diary,

  /// Eaten or used without going through a diary (guests, for instance).
  other,
  cooked,

  /// The quantity left was set by hand.
  corrected;

  static StockMovementReason parse(String value) => StockMovementReason.values
      .firstWhere((r) => r.name == value, orElse: () => other);
}

/// One change of a stocked food's quantity.
class StockMovementEntity extends Equatable {
  final String id;
  final String itemId;
  final String itemName;

  /// What was taken, in [unit]. Negative when stock was added.
  final double amount;
  final PantryUnit unit;
  final StockMovementReason reason;
  final String? intakeId;
  final bool emptied;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? householdId;

  const StockMovementEntity({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.amount,
    required this.unit,
    required this.reason,
    required this.createdAt,
    required this.updatedAt,
    this.intakeId,
    this.emptied = false,
    this.deletedAt,
    this.householdId,
  });

  factory StockMovementEntity.fromDBO(StockMovementDBO dbo) =>
      StockMovementEntity(
        id: dbo.id,
        itemId: dbo.itemId,
        itemName: dbo.itemName,
        amount: dbo.amount,
        unit: PantryUnit.parse(dbo.unit),
        reason: StockMovementReason.parse(dbo.reason),
        intakeId: dbo.intakeId,
        emptied: dbo.emptied,
        createdAt: dbo.createdAt,
        updatedAt: dbo.updatedAt,
        deletedAt: dbo.deletedAt,
        householdId: dbo.householdId,
      );

  StockMovementDBO toDBO() => StockMovementDBO(
    id: id,
    itemId: itemId,
    itemName: itemName,
    amount: amount,
    unit: unit.name,
    reason: reason.name,
    intakeId: intakeId,
    emptied: emptied,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    householdId: householdId,
  );

  StockMovementEntity copyWith({
    String? intakeId,
    bool? emptied,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => StockMovementEntity(
    id: id,
    itemId: itemId,
    itemName: itemName,
    amount: amount,
    unit: unit,
    reason: reason,
    intakeId: intakeId ?? this.intakeId,
    emptied: emptied ?? this.emptied,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    householdId: householdId,
  );

  @override
  List<Object?> get props => [
    id,
    itemId,
    itemName,
    amount,
    unit,
    reason,
    intakeId,
    emptied,
    createdAt,
    updatedAt,
    deletedAt,
    householdId,
  ];
}
