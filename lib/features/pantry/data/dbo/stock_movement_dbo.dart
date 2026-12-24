import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';

part 'stock_movement_dbo.g.dart';

/// One change of a stocked food's quantity: what was taken, when and why.
/// Same sync-ready fields as `PantryItemDBO`; a movement that is undone gets
/// a [deletedAt].
@HiveType(typeId: 154)
@JsonSerializable(explicitToJson: true)
class StockMovementDBO extends HiveObject {
  @HiveField(0)
  final String id;

  /// The `PantryItemDBO` it was taken from, which may be used up since.
  @HiveField(1)
  final String itemId;

  /// Kept so the history still reads right once the item is gone.
  @HiveField(2)
  final String itemName;

  /// What was taken, in [unit]. Negative when stock was added.
  @HiveField(3)
  final double amount;

  /// `g`, `ml`, `piece` or `portion`.
  @HiveField(4)
  final String unit;

  /// `diary`, `other`, `cooked` or `corrected`.
  @HiveField(5)
  final String reason;

  /// For `diary`: the entry, which only exists on the phone that logged it.
  @HiveField(6)
  final String? intakeId;

  /// Whether it used the item up, so undoing it brings the item back.
  @HiveField(7)
  final bool emptied;

  @HiveField(8)
  final DateTime createdAt;

  @HiveField(9)
  final DateTime updatedAt;

  @HiveField(10)
  final DateTime? deletedAt;

  @HiveField(11)
  final String? householdId;

  StockMovementDBO({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.amount,
    required this.unit,
    required this.reason,
    required this.intakeId,
    required this.emptied,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.householdId,
  });

  factory StockMovementDBO.fromJson(Map<String, dynamic> json) =>
      _$StockMovementDBOFromJson(json);

  Map<String, dynamic> toJson() => _$StockMovementDBOToJson(this);
}
