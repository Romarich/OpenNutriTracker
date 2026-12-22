// Contrôle du module stock : chaque test décrit le comportement attendu.
// Les tests J1-J3 (changement d'heure) ne mordent qu'avec un fuseau qui en
// a un : TZ=Europe/Brussels flutter test test/unit_test/pantry/pantry_audit_repro_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_item_dialog.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_sheets.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  late TestPantryBoxes boxes;
  late PantryRepository repository;
  late List<double> logged;
  late List<RecipeEntity> recipes;
  late PantryCubit cubit;
  final clock = DateTime(2026, 12, 22, 12);
  final today = DateTime(2026, 12, 22);
  const match = MatchRecipesUseCase();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });

  group('cubit', () {
    setUp(() async {
      boxes = await TestPantryBoxes.open();
      repository = boxes.repository(now: () => clock);
      logged = [];
      recipes = [];
      cubit = PantryCubit(
        repository,
        loadRecipes: () => recipes,
        logIntake: (m, g, t, d) async => logged.add(g),
      );
    });
    tearDown(() async {
      await cubit.close();
      await boxes.dispose();
    });

    Future<PlannedMealEntity> plan(
      RecipeEntity r,
      DateTime day, {
      double batches = 1,
    }) async {
      await cubit.planRecipe(r, day, batches: batches);
      cubit.refresh();
      return cubit.state.plan.lastWhere((m) => m.recipeId == r.id);
    }

    test('A1 ranger 2 portions sur 4 garde le poids d’une portion', () async {
      final r = recipe('Lasagnes', {food('Pâtes'): 1200}, servings: 4);
      await cubit.cook(match.matchRecipe(r, [], today), keepPortions: 2);
      final dish = repository.getItems().single;
      expect(dish.portionWeightG, 300);
    });

    test('A2 double recette : la portion pèse autant', () async {
      final r = recipe('Riz', {food('Riz'): 1200}, servings: 4);
      recipes = [r];
      final meal = await plan(r, today, batches: 2);
      await cubit.cookPlanned(meal, keepPortions: 8);
      final dish = repository.getItems().single;
      expect(dish.portionWeightG, 300); // 2400 g / 8
    });

    test('B1 stock insuffisant quand deux ingrédients puisent dans le même '
        'paquet', () async {
      final r = recipe('Crêpes', {
        food('Beurre'): 100,
        food('Beurre doux'): 100,
      });
      final m = match.matchRecipe(r, [stock('b', 'Beurre', 120)], today);
      expect(m.canCook, isFalse);
      expect(m.missing.fold<double>(0, (s, i) => s + i.missingG), 80);
    });

    test('C1 une purée ne vide pas les pommes', () async {
      await repository.saveItem(
        stock('pomme', 'Pomme', 600, expiresOn: DateTime(2026, 12, 24)),
      );
      await repository.saveItem(
        stock('pdt', 'Pomme de terre', 1000, expiresOn: DateTime(2027, 1, 10)),
      );
      final r = recipe('Purée', {food('Pommes de terre'): 500});
      await cubit.cook(match.matchRecipe(r, repository.getItems(), today));
      expect(repository.getItem('pomme')?.quantity, 600);
      expect(repository.getItem('pdt')?.quantity, 500);
    });

    test('C2 le lait de coco ne compte pas comme du lait', () {
      final r = recipe('Crêpes', {food('Lait'): 500});
      final m = match.matchRecipe(r, [stock('c', 'Lait de coco', 800)], today);
      expect(m.ingredients.single.availability, IngredientAvailability.missing);
    });

    test('D1 cuisiner en avance retire l’aliment qui périme avant le jour '
        'prévu', () async {
      await repository.saveItem(
        stock('p', 'Poulet', 500, expiresOn: DateTime(2026, 12, 23)),
      );
      final r = recipe('Poulet rôti', {food('Poulet'): 500});
      recipes = [r];
      final meal = await plan(r, DateTime(2026, 12, 26));
      await cubit.cookPlanned(meal);
      expect(repository.getItem('p'), isNull);
    });

    test(
      'D2 repas en retard : un aliment périmé depuis ne compte plus',
      () async {
        await repository.saveItem(
          stock('p', 'Poulet', 500, expiresOn: DateTime(2026, 12, 20)),
        );
        final r = recipe('Poulet rôti', {food('Poulet'): 500});
        recipes = [r];
        final meal = await plan(r, DateTime(2026, 12, 19));
        expect(cubit.state.planMatches[meal.id]!.canCook, isFalse);
      },
    );

    test('D3 « Selon ton stock » ne dit pas prêt avec un aliment périmé', () {
      final r = recipe('Poulet rôti', {food('Poulet'): 500});
      final m = match(
        [r],
        [stock('p', 'Poulet', 500, expiresOn: DateTime(2026, 12, 1))],
        today,
      ).single;
      expect(m.canCook, isFalse);
    });

    test(
      'E1 ajouter un repas au programme augmente la quantité à acheter',
      () async {
        final a = recipe('A', {food('Riz'): 200});
        final b = recipe('B', {food('Riz'): 300});
        recipes = [a, b];
        await plan(a, today);
        await cubit.shopForPlan();
        cubit.refresh();
        await plan(b, today);
        await cubit.shopForPlan();
        cubit.refresh();
        final total = cubit.state.shopping.fold<double>(
          0,
          (s, i) => s + (i.quantity ?? 0),
        );
        expect(total, 500);
      },
    );

    test('E2 manquants de deux recettes : quantités additionnées', () async {
      final a = recipe('A', {food('Riz'): 200});
      final b = recipe('B', {food('Riz'): 300});
      await cubit.addMissingToShopping(match.matchRecipe(a, [], today));
      cubit.refresh();
      await cubit.addMissingToShopping(match.matchRecipe(b, [], today));
      cubit.refresh();
      final total = cubit.state.shopping.fold<double>(
        0,
        (s, i) => s + (i.quantity ?? 0),
      );
      expect(total, 500);
    });

    test('E3 un article coché (dans le caddie) n’est pas rajouté', () async {
      final a = recipe('A', {food('Riz'): 200});
      recipes = [a];
      await plan(a, today);
      await cubit.shopForPlan();
      cubit.refresh();
      await cubit.toggleShopping(cubit.state.shopping.single);
      cubit.refresh();
      expect(await cubit.shopForPlan(), 0);
    });

    test('F1 ingrédient en pièces : cuisiner en retire', () async {
      final egg = food('Oeuf').copyWithServing(60);
      await repository.saveItem(
        stock('o', 'Oeuf', 6, unit: PantryUnit.piece, meal: egg),
      );
      final r = recipe('Omelette', {egg: 180});
      await cubit.cook(match.matchRecipe(r, repository.getItems(), today));
      expect(repository.getItem('o')!.quantity, 3);
    });

    test('F2 1 œuf en stock ne suffit pas pour une recette de 3', () {
      final egg = food('Oeuf').copyWithServing(60);
      final r = recipe('Omelette', {egg: 180});
      final m = match.matchRecipe(r, [
        stock('o', 'Oeuf', 1, unit: PantryUnit.piece, meal: egg),
      ], today);
      expect(m.canCook, isFalse);
    });
  });

  group('dates', () {
    test('J1 changement d’heure de mars : demain reste demain', () {
      final it = stock('a', 'A', 1, expiresOn: DateTime(2027, 3, 29));
      expect(it.daysUntilExpiry(DateTime(2027, 3, 28)), 1);
    });
    test('J2 changement d’heure de mars : périmé hier est périmé', () {
      final it = stock('a', 'A', 1, expiresOn: DateTime(2027, 3, 28));
      expect(it.daysUntilExpiry(DateTime(2027, 3, 29)), -1);
    });
    test('J3 en décembre, une date de juin compte juste', () {
      final it = stock('a', 'A', 1, expiresOn: DateTime(2027, 6, 22));
      expect(it.daysUntilExpiry(DateTime(2026, 12, 22)), 182);
    });
  });

  group('dialogues', () {
    Future<T?> run<T>(
      WidgetTester t,
      Future<T?> Function(BuildContext) open,
      Future<void> Function() act,
    ) async {
      T? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => result = await open(c),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      await act();
      await t.pumpAndSettle();
      return result;
    }

    testWidgets('K1 finir un reste de 33,36 g', (t) async {
      final r = await run<EatChoice>(
        t,
        (c) => showEatDialog(c, stock('a', 'Fromage', 33.36)),
        () => t.tap(find.text('Save')),
      );
      expect(r, isNotNull);
    });

    testWidgets('K2 finir une demi-portion', (t) async {
      final r = await run<EatChoice>(
        t,
        (c) =>
            showEatDialog(c, stock('a', 'Plat', 0.5, unit: PantryUnit.portion)),
        () => t.tap(find.text('Save')),
      );
      expect(r, isNotNull);
    });

    testWidgets('K3 modifier sans toucher la quantité ne l’arrondit pas', (
      t,
    ) async {
      final r = await run<PantryItemEntity>(
        t,
        (c) => showPantryItemDialog(
          c,
          stock('a', 'Plat', 1.25, unit: PantryUnit.portion),
          StorageLocationEntity.defaults,
        ),
        () => t.tap(find.text('Save')),
      );
      expect(r!.quantity, 1.25);
    });

    testWidgets('K4 changer la date d’un article périmé depuis plus d’un an', (
      t,
    ) async {
      await run<PantryItemEntity>(
        t,
        (c) => showPantryItemDialog(
          c,
          stock('a', 'Boîte', 1, expiresOn: DateTime(2024, 1, 1)),
          StorageLocationEntity.defaults,
        ),
        () => t.tap(find.byIcon(Icons.event_outlined)),
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('K5 effacer le poids d’une portion', (t) async {
      final r = await run<PantryItemEntity>(
        t,
        (c) => showPantryItemDialog(
          c,
          stock(
            'a',
            'Plat',
            2,
            unit: PantryUnit.portion,
            kind: PantryItemKind.prepared,
            portionWeightG: 300,
          ),
          StorageLocationEntity.defaults,
        ),
        () async {
          await t.enterText(find.widgetWithText(TextField, '300'), '');
          await t.tap(find.text('Save'));
        },
      );
      expect(r!.portionWeightG, isNull);
    });
  });
}

extension on MealEntity {
  MealEntity _with({double? serving}) => MealEntity(
    code: code,
    name: name,
    url: null,
    mealQuantity: null,
    mealUnit: mealUnit,
    servingQuantity: serving,
    servingUnit: serving == null ? null : 'g',
    servingSize: null,
    nutriments: nutriments,
    source: source,
  );
  MealEntity copyWithServing(double g) => _with(serving: g);
}
