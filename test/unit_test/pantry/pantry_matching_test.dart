import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';

import 'pantry_fixtures.dart';

void main() {
  final today = DateTime(2026, 12, 20);

  group('FoodNameMatcher', () {
    const matcher = FoodNameMatcher();

    test('ignores case, accents, punctuation and plurals', () {
      expect(matcher.sameFood(null, 'Œufs frais', food('oeuf')), isTrue);
      expect(
        matcher.sameFood(null, 'Lait demi-écrémé Lactel', food('lait')),
        isTrue,
      );
      expect(matcher.sameFood(null, 'Tomates', food('tomate')), isTrue);
    });

    test('matches on the same barcode whatever the names', () {
      expect(
        matcher.sameFood(
          food('Pâtes complètes', code: '123'),
          'Pâtes complètes',
          food('Wholewheat pasta', code: '123'),
        ),
        isTrue,
      );
    });

    test('does not match unrelated foods or stop words alone', () {
      expect(matcher.sameFood(null, 'Beurre doux', food('lait')), isFalse);
      expect(matcher.sameFood(null, 'de la', food('lait')), isFalse);
    });
  });

  group('MatchRecipesUseCase', () {
    const useCase = MatchRecipesUseCase();
    final pasta = food('Pâtes');
    final tomato = food('Tomate');
    final cheese = food('Parmesan');

    test('scores available, partial and missing ingredients', () {
      final r = recipe('Pâtes tomate', {pasta: 200, tomato: 300, cheese: 50});
      final result = useCase(
        [r],
        [stock('a', 'Pâtes', 500), stock('b', 'Tomates', 100)],
        today,
      );

      expect(result, hasLength(1));
      final match = result.single;
      expect(match.ingredients.map((i) => i.availability), [
        IngredientAvailability.available,
        IngredientAvailability.partial,
        IngredientAvailability.missing,
      ]);
      expect(match.ingredients[1].missingG, 200);
      expect(match.coverage, closeTo(0.5, 1e-9));
      expect(match.canCook, isFalse);
    });

    test('lists a recipe with nothing in stock, ignoring dishes', () {
      final r = recipe('Salade', {food('Salade verte'): 100});
      final result = useCase(
        [r],
        [
          stock(
            'p',
            'Salade verte',
            2,
            unit: PantryUnit.portion,
            kind: PantryItemKind.prepared,
          ),
        ],
        today,
      );
      expect(result.single.coverage, 0);
      expect(
        result.single.ingredients.single.availability,
        IngredientAvailability.missing,
      );
    });

    test('a row counted in pieces counts as enough', () {
      final r = recipe('Omelette', {food('Oeufs'): 120});
      final result = useCase(
        [r],
        [stock('e', 'Oeufs', 2, unit: PantryUnit.piece)],
        today,
      );
      expect(result.single.canCook, isTrue);
    });

    test('sorts by coverage, then by the soonest expiry it uses', () {
      final a = recipe('A', {food('Riz'): 100});
      final b = recipe('B', {food('Poulet'): 100});
      final c = recipe('C', {food('Riz'): 100, food('Curry'): 10});
      final result = useCase(
        [c, a, b],
        [
          stock('riz', 'Riz', 1000, expiresOn: DateTime(2027, 6, 1)),
          stock('poulet', 'Poulet', 300, expiresOn: DateTime(2026, 12, 21)),
        ],
        today,
      );
      expect(result.map((m) => m.recipe.name), ['B', 'A', 'C']);
      expect(result.first.soonestExpiryDays, 1);
    });
  });

  group('PlanStockConsumptionUseCase', () {
    const plan = PlanStockConsumptionUseCase();
    const match = MatchRecipesUseCase();

    test('uses the soonest-expiring pack first and empties it', () {
      final r = recipe('Riz', {food('Riz'): 300});
      final m = match.matchRecipe(r, [
        stock('new', 'Riz', 1000, expiresOn: DateTime(2027, 6, 1)),
        stock('old', 'Riz', 200, expiresOn: DateTime(2027, 1, 1)),
      ], today);
      final change = plan.forRecipe(m);
      expect(change.emptied, ['old']);
      expect(change.updated.single.id, 'new');
      expect(change.updated.single.quantity, 900);
    });

    test('a row shared by two ingredients is drawn down once', () {
      final r = recipe('Double', {
        food('Farine'): 300,
        food('Farine T55'): 300,
      });
      final m = match.matchRecipe(r, [stock('f', 'Farine', 1000)], today);
      final change = plan.forRecipe(m);
      expect(change.updated.single.quantity, 400);
    });

    test('rows in pieces are left for the user to adjust', () {
      final r = recipe('Omelette', {food('Oeufs'): 120});
      final m = match.matchRecipe(r, [
        stock('e', 'Oeufs', 6, unit: PantryUnit.piece),
      ], today);
      expect(plan.forRecipe(m).isEmpty, isTrue);
    });

    test('take empties a row when nothing is left', () {
      final row = stock('d', 'Lasagnes', 2, unit: PantryUnit.portion);
      expect(plan.take(row, 1).updated.single.quantity, 1);
      expect(plan.take(row, 2).emptied, ['d']);
    });
  });
}
