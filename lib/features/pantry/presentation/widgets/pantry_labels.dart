import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';

extension PantryLabels on PantryStrings {
  String locationLabel(PantryLocation location) => switch (location) {
    PantryLocation.fridge => fridge,
    PantryLocation.freezer => freezer,
    PantryLocation.cupboard => cupboard,
  };

  String unitLabel(PantryUnit unit) => switch (unit) {
    PantryUnit.g => unitG,
    PantryUnit.ml => unitMl,
    PantryUnit.piece => unitPiece,
    PantryUnit.portion => unitPortion,
  };

  String intakeLabel(IntakeTypeEntity type) => switch (type) {
    IntakeTypeEntity.breakfast => breakfast,
    IntakeTypeEntity.lunch => lunch,
    IntakeTypeEntity.dinner => dinner,
    IntakeTypeEntity.snack => snack,
  };

  String amount(double quantity, PantryUnit unit) {
    final n = quantity == quantity.roundToDouble()
        ? quantity.toStringAsFixed(0)
        : quantity.toStringAsFixed(1);
    return '$n ${unitLabel(unit)}';
  }
}

IconData locationIcon(PantryLocation location) => switch (location) {
  PantryLocation.fridge => Icons.kitchen_outlined,
  PantryLocation.freezer => Icons.ac_unit,
  PantryLocation.cupboard => Icons.inventory_2_outlined,
};

/// Red once past its date, amber within two days, nothing otherwise.
Color? expiryColor(BuildContext context, int? days) {
  if (days == null) return null;
  if (days < 0) return Theme.of(context).colorScheme.error;
  if (days <= 2) return Colors.orange.shade700;
  return null;
}

/// Parses "1,5" as well as "1.5".
double? parseAmount(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));
