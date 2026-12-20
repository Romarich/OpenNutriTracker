import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';

enum PantryItemKind {
  ingredient,
  prepared;

  static PantryItemKind parse(String value) => PantryItemKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => ingredient,
  );
}

enum PantryLocation {
  fridge,
  freezer,
  cupboard;

  static PantryLocation parse(String value) => PantryLocation.values.firstWhere(
    (l) => l.name == value,
    orElse: () => fridge,
  );
}

enum PantryUnit {
  g,
  ml,
  piece,
  portion;

  /// Whether a quantity in this unit can be compared with a recipe
  /// ingredient's grams.
  bool get isMass => this == g || this == ml;

  static PantryUnit parse(String value) =>
      PantryUnit.values.firstWhere((u) => u.name == value, orElse: () => g);
}

class PantryItemEntity extends Equatable {
  final String id;
  final PantryItemKind kind;
  final String name;
  final MealEntity? snapshotMeal;
  final double quantity;
  final PantryUnit unit;
  final PantryLocation location;
  final DateTime? expiresOn;
  final double? portionWeightG;
  final String? recipeId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? householdId;

  /// Can be eaten as it is, without cooking (see [eatsAsIs]).
  final bool readyToEat;

  const PantryItemEntity({
    required this.id,
    required this.kind,
    required this.name,
    required this.snapshotMeal,
    required this.quantity,
    required this.unit,
    required this.location,
    required this.expiresOn,
    required this.createdAt,
    required this.updatedAt,
    this.portionWeightG,
    this.recipeId,
    this.deletedAt,
    this.householdId,
    this.readyToEat = false,
  });

  bool get isDeleted => deletedAt != null;

  bool get isPrepared => kind == PantryItemKind.prepared;

  /// Offered as a snack: a prepared dish, or an ingredient marked as ready
  /// to eat.
  bool get eatsAsIs => isPrepared || readyToEat;

  /// Whole days until [expiresOn], counted from [today]'s date. Negative
  /// once past; null when no date was entered.
  int? daysUntilExpiry(DateTime today) {
    final expiry = expiresOn;
    if (expiry == null) return null;
    final a = DateTime(today.year, today.month, today.day);
    final b = DateTime(expiry.year, expiry.month, expiry.day);
    return b.difference(a).inDays;
  }

  factory PantryItemEntity.fromDBO(PantryItemDBO dbo) => PantryItemEntity(
    id: dbo.id,
    kind: PantryItemKind.parse(dbo.kind),
    name: dbo.name,
    snapshotMeal: dbo.snapshotMeal == null
        ? null
        : MealEntity.fromMealDBO(dbo.snapshotMeal!),
    quantity: dbo.quantity,
    unit: PantryUnit.parse(dbo.unit),
    location: PantryLocation.parse(dbo.location),
    expiresOn: dbo.expiresOn,
    portionWeightG: dbo.portionWeightG,
    recipeId: dbo.recipeId,
    createdAt: dbo.createdAt,
    updatedAt: dbo.updatedAt,
    deletedAt: dbo.deletedAt,
    householdId: dbo.householdId,
    readyToEat: dbo.readyToEat ?? false,
  );

  PantryItemDBO toDBO() => PantryItemDBO(
    id: id,
    kind: kind.name,
    name: name,
    snapshotMeal: snapshotMeal == null
        ? null
        : MealDBO.fromMealEntity(snapshotMeal!),
    quantity: quantity,
    unit: unit.name,
    location: location.name,
    expiresOn: expiresOn,
    portionWeightG: portionWeightG,
    recipeId: recipeId,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    householdId: householdId,
    readyToEat: readyToEat,
  );

  PantryItemEntity copyWith({
    PantryItemKind? kind,
    String? name,
    double? quantity,
    PantryUnit? unit,
    PantryLocation? location,
    DateTime? expiresOn,
    bool clearExpiresOn = false,
    double? portionWeightG,
    String? recipeId,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? readyToEat,
  }) => PantryItemEntity(
    id: id,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    snapshotMeal: snapshotMeal,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    location: location ?? this.location,
    expiresOn: clearExpiresOn ? null : (expiresOn ?? this.expiresOn),
    portionWeightG: portionWeightG ?? this.portionWeightG,
    recipeId: recipeId ?? this.recipeId,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    householdId: householdId,
    readyToEat: readyToEat ?? this.readyToEat,
  );

  @override
  List<Object?> get props => [
    id,
    kind,
    name,
    snapshotMeal,
    quantity,
    unit,
    location,
    expiresOn,
    portionWeightG,
    recipeId,
    createdAt,
    updatedAt,
    deletedAt,
    householdId,
    readyToEat,
  ];
}
