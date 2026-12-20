import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_eat_screen.dart';

import '../../helpers/hive_test_setup.dart';
import '../../unit_test/pantry/pantry_fixtures.dart';

void main() {
  late Box<PantryItemDBO> items;
  late Box<ShoppingListItemDBO> shopping;
  late PantryRepository repository;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    Hive.init('.');
    final suffix = DateTime.now().microsecondsSinceEpoch;
    // In memory: the eat flow writes from the widget test's fake-async
    // zone, where a disk flush would never complete.
    items = await Hive.openBox<PantryItemDBO>(
      'pantry_eat_items_$suffix',
      bytes: Uint8List(0),
    );
    shopping = await Hive.openBox<ShoppingListItemDBO>(
      'pantry_eat_shop_$suffix',
      bytes: Uint8List(0),
    );
    repository = PantryRepository(items, shopping);
  });

  tearDown(() async {
    await items.close();
    await shopping.close();
  });

  testWidgets('logs a portion on the sheet\'s day and takes it off stock', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 18);
    final logged = <(double, IntakeTypeEntity, DateTime)>[];
    await tester.runAsync(
      () => repository.saveItems([
        stock(
          'dish',
          'Lasagnes',
          3,
          unit: PantryUnit.portion,
          kind: PantryItemKind.prepared,
          portionWeightG: 350,
          meal: food('Lasagnes', code: 'r1'),
        ),
        // Free text: nothing to log, so not offered.
        stock('free', 'Restes de soupe', 1, unit: PantryUnit.piece),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PantryEatScreen(
                    day: day,
                    suggestedType: IntakeTypeEntity.lunch,
                    openRepository: () async => repository,
                    logIntake: (meal, grams, type, d) async =>
                        logged.add((grams, type, d)),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Lasagnes'), findsOneWidget);
    expect(find.text('Restes de soupe'), findsNothing);

    await tester.tap(find.text('Lasagnes'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    expect(logged.single, (350.0, IntakeTypeEntity.lunch, day));
    expect(repository.getItem('dish')!.quantity, 2);
    expect(find.text('open'), findsOneWidget, reason: 'screen closed');

    // Let the snackbar time out before the boxes are deleted.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
