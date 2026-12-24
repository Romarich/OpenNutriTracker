import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_backup.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  late TestPantryBoxes sourceBoxes;
  late TestPantryBoxes targetBoxes;
  late PantryRepository source;
  late PantryRepository target;
  late DateTime clock;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    clock = DateTime(2026, 12, 22, 12);
    sourceBoxes = await TestPantryBoxes.open();
    targetBoxes = await TestPantryBoxes.open();
    source = sourceBoxes.repository(now: () => clock);
    target = targetBoxes.repository(now: () => clock);
  });

  tearDown(() async {
    await sourceBoxes.dispose();
    await targetBoxes.dispose();
  });

  Future<String> export(PantryRepository repository) async {
    final archive = Archive();
    await PantryBackup(openRepository: () async => repository).addTo(archive);
    final zip = ZipDecoder().decodeBytes(ZipEncoder().encode(archive));
    return utf8.decode(
      zip.findFile(PantryBackup.fileName)!.content as List<int>,
    );
  }

  Future<void> restore(PantryRepository repository, String content) =>
      PantryBackup(
        openRepository: () async => repository,
      ).restore(PantryBackup.parse(content)!);

  test('stock, places, list and plan come back as they were', () async {
    await source.seedLocations();
    await target.seedLocations();
    await source.saveLocation(
      source.getLocations().first.copyWith(name: 'Frigo du garage'),
    );
    await source.saveLocation(
      StorageLocationEntity(
        id: 'cellar',
        name: 'Cave',
        kind: StorageKind.cellar,
        sortOrder: 3,
        createdAt: clock,
        updatedAt: clock,
      ),
    );
    await source.saveItem(
      stock(
        'dish',
        'Lasagnes',
        2.5,
        unit: PantryUnit.portion,
        kind: PantryItemKind.prepared,
        portionWeightG: 350,
        expiresOn: DateTime(2026, 12, 24),
        meal: food('Lasagnes', code: 'r1'),
      ).copyWith(locationId: 'cellar', readyToEat: true),
    );
    await source.saveShoppingItems([
      ShoppingListItemEntity(
        id: 's',
        name: 'Riz',
        snapshotMeal: food('Riz', code: '7'),
        quantity: 500,
        unit: PantryUnit.g,
        checked: true,
        createdAt: clock,
        updatedAt: clock,
      ),
    ]);
    await source.savePlanned(
      PlannedMealEntity(
        id: 'p',
        recipeId: 'r1',
        recipeName: 'Lasagnes',
        day: DateTime(2026, 12, 25),
        mealType: IntakeTypeEntity.dinner,
        batches: 1.5,
        createdAt: clock,
        updatedAt: clock,
      ),
    );

    await source.setRemaining(
      source.getItems().single,
      source.getItems().single.quantity / 2,
    );

    await restore(target, await export(source));

    expect(target.getMovements(), hasLength(1));
    expect(target.getMovements(), source.getMovements());
    expect(target.getItems(), source.getItems());
    expect(target.getShoppingList(), source.getShoppingList());
    expect(target.getPlan(), source.getPlan());
    expect(target.getLocations(), source.getLocations());
    expect(target.getLocations(), hasLength(4));
    expect(target.getItems(), hasLength(1));
    expect(target.getShoppingList(), hasLength(1));
    expect(target.getPlan(), hasLength(1));
  });

  test('an old backup does not undo later changes', () async {
    await source.saveItem(stock('rice', 'Riz', 500));
    await source.saveItem(stock('milk', 'Lait', 1000));
    final backup = await export(source);

    clock = clock.add(const Duration(days: 1));
    await source.saveItem(stock('rice', 'Riz', 200));
    await source.deleteItem('milk');
    await source.saveItem(stock('eggs', 'Oeufs', 6));

    await restore(source, backup);

    expect(source.getItem('rice')!.quantity, 200);
    expect(source.getItem('milk'), isNull);
    expect(source.getItem('eggs')!.quantity, 6);
  });

  test('a newer backup updates the device and removes what is gone', () async {
    await source.saveItem(stock('rice', 'Riz', 500));
    await source.saveItem(stock('milk', 'Lait', 1000));
    await restore(target, await export(source));

    clock = clock.add(const Duration(days: 1));
    await source.saveItem(stock('rice', 'Riz', 200));
    await source.deleteItem('milk');
    final backup = await export(source);
    await restore(target, backup);
    await restore(target, backup);

    expect(target.getItems().map((i) => (i.id, i.quantity)), [('rice', 200.0)]);
  });

  test('a file without places keeps the ones on the device', () async {
    await target.seedLocations();
    await restore(target, '{"version":1,"items":[],"shopping":[],"plan":[]}');
    expect(target.getLocations(), hasLength(3));
  });

  test('a malformed file throws, a newer version is skipped', () {
    expect(() => PantryBackup.parse('[]'), throwsA(anything));
    expect(
      () => PantryBackup.parse('{"version":1,"items":[{"id":3}]}'),
      throwsA(anything),
    );
    expect(PantryBackup.parse('{"version":2,"items":"?"}'), isNull);
  });
}
