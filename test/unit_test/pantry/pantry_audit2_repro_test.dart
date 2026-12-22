// Deuxième relecture (dd198b3) : effets de bord des corrections.
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  late TestPantryBoxes boxes;
  late PantryRepository repository;
  late PantryCubit cubit;
  final clock = DateTime(2026, 12, 22, 12);
  const match = MatchRecipesUseCase();
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });
  setUp(() async {
    boxes = await TestPantryBoxes.open();
    repository = boxes.repository(now: () => clock);
    cubit = PantryCubit(
      repository,
      loadRecipes: () => [],
      logIntake: (m, g, t, d) async {},
    );
  });
  tearDown(() async {
    await cubit.close();
    await boxes.dispose();
  });

  for (final (stocked, ingredient) in [
    ('Farine de blé', 'Farine'),
    ('Œufs de poules élevées en plein air', 'Oeufs'),
    ('Sucre de canne', 'Sucre'),
    ('Beurre de baratte', 'Beurre'),
  ]) {
    test('N1 « $stocked » compte pour « $ingredient »', () {
      expect(
        const FoodNameMatcher().sameFood(null, stocked, food(ingredient)),
        isTrue,
      );
    });
  }

  test(
    'N2 cuisiner avec des pâtes dont la date est passée les retire',
    () async {
      await repository.saveItem(
        stock('p', 'Pâtes', 500, expiresOn: DateTime(2026, 12, 20)),
      );
      final r = recipe('Pâtes au beurre', {food('Pâtes'): 200});
      await cubit.cook(match.matchRecipe(r, repository.getItems(), clock));
      expect(repository.getItem('p')!.quantity, 300);
    },
  );

  test(
    'N3 un ingrédient présent deux fois complète la ligne deux fois',
    () async {
      await cubit.addMissingToShopping(
        match.matchRecipe(recipe('A', {food('Beurre'): 10}), [], clock),
      );
      cubit.refresh();
      await cubit.addMissingToShopping(
        match.matchRecipe(
          recipe('B', {food('Beurre'): 100, food('beurre'): 50}),
          [],
          clock,
        ),
      );
      cubit.refresh();
      expect(
        cubit.state.shopping.fold<double>(0, (s, l) => s + (l.quantity ?? 0)),
        160,
      );
    },
  );
}
