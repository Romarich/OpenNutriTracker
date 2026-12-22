import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_screen.dart';

import '../../helpers/hive_test_setup.dart';
import '../../unit_test/pantry/pantry_fixtures.dart';

void main() {
  late TestPantryBoxes boxes;
  late PantryRepository repository;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    boxes = await TestPantryBoxes.open(inMemory: true);
    repository = boxes.repository();
    await repository.seedLocations();
  });

  tearDown(() => boxes.dispose());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PantryScreen(
          openRepository: () async => repository,
          loadRecipes: () => [
            recipe('Pâtes au beurre', {food('Pâtes'): 200, food('Beurre'): 20}),
          ],
          logIntake: (_, _, _, _) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists the stock by location with expiry', (tester) async {
    await tester.runAsync(
      () => repository.saveItems([
        stock('a', 'Pâtes', 500, expiresOn: DateTime.now()),
        stock('b', 'Beurre doux', 250),
      ]),
    );
    await pump(tester);

    expect(find.text('Fridge and pantry'), findsOneWidget);
    expect(find.text('Pâtes'), findsOneWidget);
    expect(find.text('Beurre doux'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('suggests recipes and adds missing items to the list', (
    tester,
  ) async {
    await tester.runAsync(() => repository.saveItem(stock('a', 'Pâtes', 500)));
    await pump(tester);

    await tester.tap(find.text('Cook'));
    await tester.pumpAndSettle();
    expect(find.text('Pâtes au beurre'), findsOneWidget);
    expect(find.text('1/2 ingredients in stock'), findsOneWidget);

    await tester.tap(find.text('Pâtes au beurre'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Add missing items to the list'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(repository.getShoppingList().single.name, 'Beurre');

    // The ingredient now says it is on the list, and the button is gone.
    expect(find.text('On the shopping list (20 g)'), findsOneWidget);
    expect(find.text('Add missing items to the list'), findsNothing);
    expect(find.textContaining('In stock · Fridge'), findsOneWidget);
  });

  testWidgets('folds a place and keeps its count', (tester) async {
    await tester.runAsync(
      () => repository.saveItems([
        stock('a', 'Pâtes', 500, locationId: 'cupboard'),
        stock('b', 'Beurre doux', 250),
        stock('c', 'Lait', 1000),
      ]),
    );
    await pump(tester);

    expect(find.text('Fridge'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Freezer'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    await tester.tap(find.text('Fridge'));
    await tester.pumpAndSettle();
    expect(find.text('Beurre doux'), findsNothing);
    expect(find.text('2'), findsOneWidget, reason: 'count stays');
    expect(find.text('Pâtes'), findsOneWidget);

    await tester.tap(find.text('Fridge'));
    await tester.pumpAndSettle();
    expect(find.text('Beurre doux'), findsOneWidget);
  });

  testWidgets('adds a place', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Manage locations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a location'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Armoire 1');
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Armoire 1'), findsOneWidget);
    expect(repository.getLocations().last.name, 'Armoire 1');
  });

  testWidgets('shows the plan by day above the suggestions', (tester) async {
    final now = DateTime.now();
    await tester.runAsync(
      () => repository.savePlanned(
        PlannedMealEntity(
          id: 'p1',
          recipeId: 'r-Pâtes au beurre',
          recipeName: 'Pâtes au beurre',
          day: PlannedMealEntity.dateOnly(now),
          createdAt: now,
          updatedAt: now,
        ),
      ),
    );
    await pump(tester);
    await tester.tap(find.text('Cook'));
    await tester.pumpAndSettle();

    expect(find.text('Planned'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Shop for the plan'), findsOneWidget);
    expect(find.text('Based on your stock'), findsOneWidget);
    // Once in the plan, once in the suggestions.
    expect(find.text('Pâtes au beurre'), findsNWidgets(2));
  });

  testWidgets('shows an empty state with no stock', (tester) async {
    await pump(tester);
    expect(find.textContaining('Nothing in stock yet'), findsOneWidget);

    // The recipe is still offered, with nothing in stock.
    await tester.tap(find.text('Cook'));
    await tester.pumpAndSettle();
    expect(find.text('Pâtes au beurre'), findsOneWidget);
    expect(find.text('0/2 ingredients in stock'), findsOneWidget);
  });
}
