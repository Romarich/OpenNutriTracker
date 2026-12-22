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

  /// The id of the `StorageLocationEntity` it is kept in. May name a place deleted
  /// on another phone; the stock list then shows it apart.
  final String locationId;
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
    required this.locationId,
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
    // UTC dates: local midnights are 23 or 25 hours apart around a daylight
    // saving change, which would make inDays one short.
    final a = DateTime.utc(today.year, today.month, today.day);
    final b = DateTime.utc(expiry.year, expiry.month, expiry.day);
    return b.difference(a).inDays;
  }

  /// Grams one unit of this row weighs: 1 for g and ml, the portion weight
  /// for a portion, the food's serving for a piece. Null when not known.
  double? get gramsPerUnit => switch (unit) {
    PantryUnit.g || PantryUnit.ml => 1,
    PantryUnit.portion => portionWeightG,
    PantryUnit.piece => snapshotMeal?.scalableServingQuantity,
  };

  factory PantryItemEntity.fromDBO(PantryItemDBO dbo) => PantryItemEntity(
    id: dbo.id,
    kind: PantryItemKind.parse(dbo.kind),
    name: dbo.name,
    snapshotMeal: dbo.snapshotMeal == null
        ? null
        : MealEntity.fromMealDBO(dbo.snapshotMeal!),
    quantity: dbo.quantity,
    unit: PantryUnit.parse(dbo.unit),
    locationId: dbo.location,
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
    location: locationId,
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
    String? locationId,
    DateTime? expiresOn,
    bool clearExpiresOn = false,
    double? portionWeightG,
    bool clearPortionWeight = false,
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
    locationId: locationId ?? this.locationId,
    expiresOn: clearExpiresOn ? null : (expiresOn ?? this.expiresOn),
    portionWeightG: clearPortionWeight
        ? null
        : (portionWeightG ?? this.portionWeightG),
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
    locationId,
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
