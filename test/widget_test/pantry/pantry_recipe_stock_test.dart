import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_recipe_stock.dart';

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

  testWidgets('a recipe page shows where its ingredients are', (tester) async {
    final now = DateTime(2026, 12, 22);
    await tester.runAsync(() async {
      await repository.saveItem(
        stock('a', 'Pâtes', 500, locationId: 'cupboard'),
      );
      await repository.saveShoppingItems([
        ShoppingListItemEntity(
          id: 's',
          name: 'Beurre',
          snapshotMeal: food('Beurre'),
          quantity: 250,
          unit: PantryUnit.g,
          checked: false,
          createdAt: now,
          updatedAt: now,
        ),
      ]);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              PantryRecipeStock(
                recipe: recipe('Pâtes au beurre', {
                  food('Pâtes'): 200,
                  food('Beurre'): 20,
                  food('Sel'): 2,
                }),
                openRepository: () async => repository,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('In your stock'), findsOneWidget);
    expect(find.text('In stock · Cupboard'), findsOneWidget);
    expect(find.text('On the shopping list (250 g)'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
  });
}
