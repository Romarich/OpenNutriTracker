import 'package:hive/hive.dart';
// IMPORTANT: MUST regenerate this adapter via build_runner after adding fields or types.

@HiveType(typeId: 3) // Assuming typeId 0, 1, 2 are taken by other models
class FridgeItem extends HiveObject {
  @HiveField(0)
  String id; // Unique ID within the fridge system (UUID recommended for robustness)

  @HiveField(1)
  String name;

  @HiveField(2)
  double initialQuantity;

  @HiveField(3)
  double currentQuantity;

  @HiveField(4)
  String unitOfMeasure; // e.g., 'ml', 'bouteille', 'unité'

  @HiveField(5)
  DateTime? expiryDate; 

  FridgeItem({
    required this.id,
    required this.name,
    required this.initialQuantity,
    required this.currentQuantity,
    required this.unitOfMeasure,
    this.expiryDate,
  });
}