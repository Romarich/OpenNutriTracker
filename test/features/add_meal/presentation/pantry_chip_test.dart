import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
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
  late Box<PantryItemDBO> items;
  late Box<ShoppingListItemDBO> shopping;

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
    Hive.init('.');
    final suffix = DateTime.now().microsecondsSinceEpoch;
    items = await Hive.openBox<PantryItemDBO>(
      'add_meal_pantry_items_$suffix',
      bytes: Uint8List(0),
    );
    shopping = await Hive.openBox<ShoppingListItemDBO>(
      'add_meal_pantry_shop_$suffix',
      bytes: Uint8List(0),
    );
  });

  tearDown(() async {
    PantryModule.overrideForTest(null);
    await items.close();
    await shopping.close();
    await getIt.reset();
    await favourites.dispose();
  });

  testWidgets('the Fridge chip lists what in stock can be logged', (
    tester,
  ) async {
    await tester.runAsync(
      () => PantryRepository(items, shopping).saveItems([
        stock(
          'dish',
          'Lasagnes',
          3,
          unit: PantryUnit.portion,
          kind: PantryItemKind.prepared,
          portionWeightG: 350,
          meal: food('Lasagnes'),
        ),
        stock('pasta', 'Pâtes', 500, meal: food('Pâtes')),
        stock('free', 'Restes de soupe', 1, unit: PantryUnit.piece),
      ]),
    );
    // Set inside the test body so the future completes in the test's
    // fake-async zone.
    PantryModule.overrideForTest(PantryRepository(items, shopping));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fridge'));
    await tester.pumpAndSettle();

    expect(find.text('Lasagnes'), findsOneWidget);
    expect(find.text('Pâtes'), findsOneWidget);
    expect(find.text('Restes de soupe'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'pates');
    await tester.pumpAndSettle();
    expect(find.text('Pâtes'), findsOneWidget);
    expect(find.text('Lasagnes'), findsNothing, reason: 'stays on Fridge');
  });
}
