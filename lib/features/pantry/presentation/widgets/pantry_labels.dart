import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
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

  String reasonLabel(StockMovementReason reason) => switch (reason) {
    StockMovementReason.diary => reasonDiary,
    StockMovementReason.other => reasonOther,
    StockMovementReason.cooked => reasonCooked,
    StockMovementReason.corrected => reasonCorrected,
  };

  /// "750 ml", or "750 ml sur 1000 ml" once some of it is gone.
  String remaining(PantryItemEntity item) {
    final left = amount(item.quantity, item.unit);
    final fullness = item.fullness;
    return fullness == null || fullness > 0.995
        ? left
        : outOf(left, amount(item.fullQuantity!, item.unit));
  }

  String amount(double quantity, PantryUnit unit) =>
      '${formatAmount(quantity)} ${unitLabel(unit)}';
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

/// At most one decimal, none for a whole number.
String formatAmount(double v) =>
    v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);

/// Parses "1,5" as well as "1.5".
double? parseAmount(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));
