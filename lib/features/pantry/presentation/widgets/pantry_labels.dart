import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';

extension PantryLabels on PantryStrings {
  /// The user's name for [location], or the built-in place's translated
  /// name.
  String locationLabel(StorageLocationEntity? location) {
    if (location == null) return unknownPlace;
    final name = location.name;
    if (name != null && name.trim().isNotEmpty) return name;
    return switch (location.id) {
      StorageLocationEntity.fridgeId => fridge,
      StorageLocationEntity.freezerId => freezer,
      StorageLocationEntity.cupboardId => cupboard,
      _ => kindLabel(location.kind),
    };
  }

  String kindLabel(StorageKind kind) => switch (kind) {
    StorageKind.fridge => fridge,
    StorageKind.freezer => freezer,
    StorageKind.cupboard => cupboard,
    StorageKind.shelf => shelf,
    StorageKind.cellar => cellar,
    StorageKind.other => otherPlace,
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

IconData locationIcon(StorageLocationEntity? location) =>
    storageIcon(location?.kind ?? StorageKind.other);

IconData storageIcon(StorageKind kind) => switch (kind) {
  StorageKind.fridge => Icons.kitchen_outlined,
  StorageKind.freezer => Icons.ac_unit,
  StorageKind.cupboard => Icons.inventory_2_outlined,
  StorageKind.shelf => Icons.shelves,
  StorageKind.cellar => Icons.wine_bar_outlined,
  StorageKind.other => Icons.place_outlined,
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
