import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  setUpAll(registerHiveAdaptersOnce);

  late TestPantryBoxes boxes;
  setUp(() async => boxes = await TestPantryBoxes.open());
  tearDown(() => boxes.dispose());

  test('an older install keeps its stock in the built-in places', () async {
    // A row saved before places could be edited holds 'freezer'.
    final old = stock('peas', 'Petits pois', 500, locationId: 'freezer');
    await boxes.items.put(old.id, old.toDBO());
    final repository = boxes.repository();

    await repository.seedLocations();

    expect(repository.getLocations().map((l) => l.id), [
      'fridge',
      'freezer',
      'cupboard',
    ]);
    expect(repository.getItem('peas')!.locationId, 'freezer');
    expect(repository.getLocations().every((l) => l.name == null), isTrue);
  });

  test('seeding leaves an edited set alone, deleted places included', () async {
    final repository = boxes.repository(now: () => DateTime(2026, 12, 22));
    await repository.seedLocations();
    await repository.deleteLocation('cupboard', moveTo: 'fridge');
    await repository.seedLocations();
    expect(repository.getLocations().map((l) => l.id), ['fridge', 'freezer']);
  });

  test('add, reorder and delete a place; its stock moves', () async {
    final repository = boxes.repository(now: () => DateTime(2026, 12, 22));
    await repository.seedLocations();
    final armoire = StorageLocationEntity(
      id: 'a1',
      name: 'Armoire 1',
      kind: StorageKind.cupboard,
      sortOrder: 3,
      createdAt: DateTime(2026, 12, 22),
      updatedAt: DateTime(2026, 12, 22),
    );
    await repository.saveLocation(armoire);
    await repository.saveItem(stock('rice', 'Riz', 1000, locationId: 'a1'));

    final places = repository.getLocations();
    await repository.reorderLocations([places.last, ...places.take(3)]);
    expect(repository.getLocations().first.name, 'Armoire 1');

    await repository.deleteLocation('a1', moveTo: 'freezer');
    expect(repository.getLocations().map((l) => l.id), [
      'fridge',
      'freezer',
      'cupboard',
    ]);
    expect(repository.getItem('rice')!.locationId, 'freezer');
  });

  test('a rename made on a phone beats the seeded place in a merge', () async {
    final repository = boxes.repository(now: () => DateTime(2026, 12, 22));
    await repository.seedLocations();
    final renamed = StorageLocationEntity.defaults.first.copyWith(
      name: 'Frigo cuisine',
      updatedAt: DateTime(2026, 12, 21),
    );
    await repository.mergeRemoteLocations([renamed.toDBO()]);
    expect(repository.getLocations().first.name, 'Frigo cuisine');

    // An older default from a phone that just seeded does not undo it.
    await repository.mergeRemoteLocations([
      StorageLocationEntity.defaults.first.toDBO(),
    ]);
    expect(repository.getLocations().first.name, 'Frigo cuisine');
  });

  test('stock rows keep the location id in the old field', () {
    final dbo = stock('x', 'X', 1, locationId: 'a1').toDBO();
    expect(dbo, isA<PantryItemDBO>());
    expect(dbo.location, 'a1');
  });
}
