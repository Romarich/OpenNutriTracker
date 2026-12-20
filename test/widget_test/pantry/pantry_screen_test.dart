import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_screen.dart';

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
    items = await Hive.openBox<PantryItemDBO>('pantry_w_items_$suffix');
    shopping = await Hive.openBox<ShoppingListItemDBO>('pantry_w_shop_$suffix');
    repository = PantryRepository(items, shopping);
  });

  tearDown(() async {
    await items.deleteFromDisk();
    await shopping.deleteFromDisk();
  });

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
