import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_shopping_usecase.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  final today = DateTime(2026, 12, 20);

  PlannedMealEntity planned(
    String id,
    String recipeId,
    DateTime day, {
    double batches = 1,
    DateTime? cookedAt,
  }) => PlannedMealEntity(
    id: id,
    recipeId: recipeId,
    recipeName: recipeId,
    day: day,
    batches: batches,
    cookedAt: cookedAt,
    createdAt: today,
    updatedAt: today,
  );

  group('PlanShoppingUseCase', () {
    const useCase = PlanShoppingUseCase();
    final rice = recipe('Riz', {food('Riz'): 200}, id: 'rice');
    final curry = recipe('Curry', {
      food('Riz basmati'): 200,
      food('Lait de coco'): 400,
    }, id: 'curry');

    test('two meals share the stock instead of both counting it', () {
      final lines = useCase(
        [
          planned('1', 'rice', today),
          planned('2', 'curry', today.add(const Duration(days: 1))),
        ],
        {rice.id: rice, curry.id: curry},
        [stock('r', 'Riz', 300)],
        today,
      );
      final byName = {for (final l in lines) l.name: l.grams};
      // 300 g in stock, 400 g needed: 100 g of rice to buy.
      expect(byName['Riz basmati'], 100);
      expect(byName['Lait de coco'], 400);
      expect(byName.containsKey('Riz'), isFalse);
    });

    test('scales by batches, sums one food, skips cooked meals', () {
      final lines = useCase(
        [
          planned('1', 'rice', today, batches: 2),
          planned('2', 'rice', today),
          planned('3', 'curry', today, cookedAt: today),
        ],
        {rice.id: rice, curry.id: curry},
        [],
        today,
      );
      expect(lines.single.name, 'Riz');
      expect(lines.single.grams, 600);
    });
  });

  group('PlanFreshness', () {
    const freshness = PlanFreshness();
    final curry = recipe('Curry', {
      food('Riz basmati'): 200,
      food('Lait de coco'): 400,
    }, id: 'curry');

    test('warns about rows past their date by the day, not on the day', () {
      final stockRows = [
        stock('coco', 'Lait de coco', 400, expiresOn: DateTime(2026, 12, 21)),
        stock('riz', 'Riz', 500, expiresOn: DateTime(2026, 12, 22)),
        stock('beurre', 'Beurre', 100, expiresOn: DateTime(2026, 12, 19)),
      ];
      expect(
        freshness.expiringFor(curry, stockRows, DateTime(2026, 12, 21)),
        isEmpty,
      );
      final late = freshness.expiringFor(
        curry,
        stockRows,
        DateTime(2026, 12, 23, 19),
      );
      expect(late.map((r) => r.id), ['coco', 'riz']);
      expect(
        freshness.usableOn(stockRows, DateTime(2026, 12, 22)).map((r) => r.id),
        ['riz'],
      );
    });

    test('stale stock goes to the shopping list for that meal', () {
      final lines = const PlanShoppingUseCase()(
        [planned('1', 'curry', DateTime(2026, 12, 24))],
        {curry.id: curry},
        [
          stock('coco', 'Lait de coco', 400, expiresOn: DateTime(2026, 12, 22)),
          stock('riz', 'Riz', 500),
        ],
        today,
      );
      final byName = {for (final l in lines) l.name: l.grams};
      expect(byName, {'Lait de coco': 400});
    });
  });

  group('PantryCubit plan', () {
    late TestPantryBoxes boxes;
    late PantryRepository repository;
    late PantryCubit cubit;
    final rice = recipe('Riz', {food('Riz'): 200}, id: 'rice', servings: 2);

    setUpAll(registerHiveAdaptersOnce);

    setUp(() async {
      boxes = await TestPantryBoxes.open();
      repository = boxes.repository(now: () => DateTime(2026, 12, 20, 12));
      cubit = PantryCubit(
        repository,
        loadRecipes: () => [rice],
        logIntake: (_, _, _, _) async {},
      );
    });

    tearDown(() async {
      await cubit.close();
      await boxes.dispose();
    });

    test('plans, shops for and cooks a recipe', () async {
      await repository.saveItem(stock('r', 'Riz', 50));
      await cubit.planRecipe(
        rice,
        DateTime(2026, 12, 22, 19, 30),
        mealType: IntakeTypeEntity.dinner,
      );
      cubit.refresh();

      final meal = cubit.state.plan.single;
      expect(meal.day, DateTime(2026, 12, 22));
      expect(meal.mealType, IntakeTypeEntity.dinner);
      expect(cubit.state.planMatches[meal.id]!.availableCount, 0);

      expect(await cubit.shopForPlan(), 1);
      cubit.refresh();
      expect(cubit.state.shopping.single.quantity, 150);
      expect(await cubit.shopForPlan(), 0, reason: 'already on the list');

      await cubit.cookPlanned(meal);
      cubit.refresh();
      expect(cubit.state.plan, isEmpty);
      expect(repository.getItems(), isEmpty, reason: 'the 50 g were used');
    });

    test('flags a planned meal whose stock will be past its date', () async {
      await repository.saveItem(
        stock('r', 'Riz', 300, expiresOn: DateTime(2026, 12, 21)),
      );
      final stale = await cubit.planRecipe(rice, DateTime(2026, 12, 23));
      expect(stale.single.id, 'r');
      cubit.refresh();

      final meal = cubit.state.plan.single;
      expect(cubit.state.planWarnings[meal.id]!.single.id, 'r');
      expect(cubit.state.planMatches[meal.id]!.canCook, isFalse);

      await cubit.movePlanned(meal, DateTime(2026, 12, 21));
      cubit.refresh();
      expect(cubit.state.planWarnings, isEmpty);
      expect(cubit.state.planMatches.values.single.canCook, isTrue);
    });
  });
}
