import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/add_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../helpers/fake_favourites.dart';
import '../../../helpers/hive_test_setup.dart';
import '../../../unit_test/pantry/pantry_fixtures.dart';

class _FakeGetConfigUsecase implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

/// Nothing logged yet — the case #1307 is about.
class _NoRecentIntake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

/// The Fridge source never reaches the remote search.
class _UnusedSearch implements SearchProductsUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

Widget _app() => ChangeNotifierProvider<EnergyUnitProvider>(
  create: (_) => EnergyUnitProvider(usesKilojoules: false),
  child: MaterialApp(
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: RouteSettings(
        name: settings.name,
        arguments: AddMealScreenArguments(
          AddMealType.lunchType,
          DateTime(2026, 10, 4),
        ),
      ),
      builder: (_) => const AddMealScreen(),
    ),
  ),
);

void main() {
  final getIt = GetIt.instance;
  late FakeFavourites favourites;
  late TestPantryBoxes boxes;

  setUpAll(registerHiveAdaptersOnce);

  setUp(() async {
    favourites = FakeFavourites();
    final config = _FakeGetConfigUsecase();
    getIt
      ..registerFactory<AddMealBloc>(() => AddMealBloc(config))
      ..registerFactory<ProductsBloc>(
        () => ProductsBloc(_UnusedSearch(), config),
      )
      ..registerFactory<FoodBloc>(() => FoodBloc(_UnusedSearch(), config))
      ..registerFactory<RecentMealBloc>(
        () => RecentMealBloc(_NoRecentIntake(), config),
      )
      ..registerFactory<FavouriteMealBloc>(
        () => FavouriteMealBloc(favourites.get, config),
      )
      ..registerFactory<FavouriteToggleBloc>(
        () => FavouriteToggleBloc(favourites.get, favourites.toggle),
      );
    boxes = await TestPantryBoxes.open(inMemory: true);
  });

  tearDown(() async {
    PantryModule.overrideForTest(null);
    await boxes.dispose();
    await getIt.reset();
    await favourites.dispose();
  });

  testWidgets('the Fridge chip lists what in stock can be logged', (
    tester,
  ) async {
    await tester.runAsync(
      () => boxes.repository().saveItems([
        stock(
          'dish',
          'Lasagnes',
          3,
          unit: PantryUnit.portion,
          kind: PantryItemKind.prepared,
          portionWeightG: 350,
          meal: food('Lasagnes'),
        ),
        // Needs cooking: only behind the "also show" toggle.
        stock('pasta', 'Pâtes', 500, meal: food('Pâtes')),
        stock(
          'yog',
          'Yaourt',
          500,
          meal: food('Yaourt'),
        ).copyWith(readyToEat: true),
        stock('free', 'Restes de soupe', 1, unit: PantryUnit.piece),
      ]),
    );
    // Set inside the test body so the future completes in the test's
    // fake-async zone.
    PantryModule.overrideForTest(boxes.repository());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fridge'));
    await tester.pumpAndSettle();

    expect(find.text('Lasagnes'), findsOneWidget);
    expect(find.text('Yaourt'), findsOneWidget);
    expect(find.text('Pâtes'), findsNothing);
    expect(find.text('Restes de soupe'), findsNothing);

    await tester.tap(find.text('Also show the food that needs cooking'));
    await tester.pumpAndSettle();
    expect(find.text('Pâtes'), findsOneWidget);

    // Marking it ready keeps it in the list once the toggle is closed.
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Mark as ready to eat'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.byTooltip('Mark as ready to eat'), findsNothing);
    expect(find.text('Pâtes'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'pates');
    await tester.pumpAndSettle();
    expect(find.text('Pâtes'), findsOneWidget);
    expect(find.text('Lasagnes'), findsNothing, reason: 'stays on Fridge');
  });
}
