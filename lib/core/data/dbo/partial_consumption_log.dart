import 'package:hive/hive.dart';

@HiveType(typeId: 4) // Next available type ID
class PartialConsumptionLog extends HiveObject {
  @HiveField(0)
  String logId;

  @HiveField(1)
  String itemId; // Référence au FridgeItem consommé

  @HiveField(2)
  double consumedAmount;

  @HiveField(3)
  String unitOfMeasureUsed; 

  @HiveField(4)
  DateTime logTimestamp;

  PartialConsumptionLog({
    required this.logId,
    required this.itemId,
    required this.consumedAmount,
    required this.unitOfMeasureUsed,
    required this.logTimestamp,
  });
}