import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  late Box<PantryItemDBO> items;
  late Box<ShoppingListItemDBO> shopping;
  late PantryRepository repository;
  var clock = DateTime(2026, 12, 20, 12);

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    Hive.init('.');
    final suffix = DateTime.now().microsecondsSinceEpoch;
    items = await Hive.openBox<PantryItemDBO>('pantry_items_test_$suffix');
    shopping = await Hive.openBox<ShoppingListItemDBO>(
      'pantry_shopping_test_$suffix',
    );
    clock = DateTime(2026, 12, 20, 12);
    repository = PantryRepository(items, shopping, now: () => clock);
  });

  tearDown(() async {
    await items.deleteFromDisk();
    await shopping.deleteFromDisk();
  });

  group('PantryRepository', () {
    test('saves, reads back and stamps updatedAt', () async {
      await repository.saveItem(
        stock('a', 'Pâtes', 500, meal: food('Pâtes', code: '1')),
      );
      final read = repository.getItem('a')!;
      expect(read.name, 'Pâtes');
      expect(read.snapshotMeal?.code, '1');
      expect(read.updatedAt, clock);
    });

    test('delete leaves a tombstone that reads hide', () async {
      await repository.saveItem(stock('a', 'Pâtes', 500));
      clock = clock.add(const Duration(minutes: 1));
      await repository.deleteItem('a');

      expect(repository.getItems(), isEmpty);
      expect(items.get('a')!.deletedAt, clock);
    });

    test('remote rows merge last-write-wins, tombstones included', () async {
      await repository.saveItem(stock('a', 'Pâtes', 500));
      final older = stock('a', 'Pâtes', 100).toDBO();
      final newerDelete = PantryItemEntity.fromDBO(older)
          .copyWith(
            updatedAt: DateTime(2026, 12, 21),
            deletedAt: DateTime(2026, 12, 21),
          )
          .toDBO();

      await repository.mergeRemoteItems([older]);
      expect(repository.getItem('a')!.quantity, 500);

      await repository.mergeRemoteItems([newerDelete]);
      expect(repository.getItem('a'), isNull);
    });

    test('a row survives a JSON round trip (sync payload)', () {
      final dbo = stock(
        'a',
        'Lasagnes',
        3,
        unit: PantryUnit.portion,
        kind: PantryItemKind.prepared,
        portionWeightG: 350,
        expiresOn: DateTime(2026, 12, 23),
        meal: food('Lasagnes', code: 'r1'),
      ).toDBO();
      final back = PantryItemEntity.fromDBO(
        PantryItemDBO.fromJson(
          jsonDecode(jsonEncode(dbo.toJson())) as Map<String, dynamic>,
        ),
      );
      expect(back, PantryItemEntity.fromDBO(dbo));
    });
  });

  group('PantryCubit', () {
    late List<(MealEntity, double, IntakeTypeEntity)> logged;
    late PantryCubit cubit;

    setUp(() {
      logged = [];
      cubit = PantryCubit(
        repository,
        loadRecipes: () => [],
        logIntake: (meal, grams, type, day) async =>
            logged.add((meal, grams, type)),
      );
    });

    tearDown(() => cubit.close());

    test(
      'eating a portion logs its weight and takes it off the stock',
      () async {
        final dish = cubit.preparedFromRecipe(
          recipe('Lasagnes', {
            food('Pâtes'): 400,
            food('Sauce'): 800,
          }, servings: 4),
        );
        expect(dish.portionWeightG, 300);
        expect(dish.unit, PantryUnit.portion);
        await cubit.saveItem(dish);

        await cubit.eat(dish, 1, IntakeTypeEntity.dinner);

        expect(logged.single.$2, 300);
        expect(logged.single.$3, IntakeTypeEntity.dinner);
        expect(logged.single.$1.source, MealSourceEntity.recipe);
        expect(repository.getItem(dish.id)!.quantity, 3);
      },
    );

    test('cooking draws the stock down and can keep the dish', () async {
      await repository.saveItem(stock('riz', 'Riz', 500));
      final r = recipe('Riz cantonais', {food('Riz'): 200}, servings: 2);
      final match = const MatchRecipesUseCase().matchRecipe(
        r,
        repository.getItems(),
        clock,
      );

      await cubit.cook(match, keepPortions: 2);

      final rows = repository.getItems();
      expect(rows.firstWhere((i) => i.id == 'riz').quantity, 300);
      final dish = rows.firstWhere((i) => i.isPrepared);
      expect(dish.quantity, 2);
      expect(dish.recipeId, r.id);
    });

    test(
      'missing ingredients go to the list, checked ones into stock',
      () async {
        final r = recipe('Crêpes', {food('Farine'): 250, food('Lait'): 500});
        final match = const MatchRecipesUseCase().matchRecipe(r, [], clock);

        expect(await cubit.addMissingToShopping(match), 2);
        cubit.refresh();
        expect(await cubit.addMissingToShopping(match), 0, reason: 'no dupes');

        cubit.refresh();
        await cubit.toggleShopping(
          cubit.state.shopping.firstWhere((s) => s.name == 'Farine'),
        );
        cubit.refresh();
        expect(await cubit.storeChecked(), 1);

        cubit.refresh();
        expect(cubit.state.shopping, hasLength(1));
        expect(repository.getItems().single.name, 'Farine');
        expect(repository.getItems().single.quantity, 250);
      },
    );
  });
}
