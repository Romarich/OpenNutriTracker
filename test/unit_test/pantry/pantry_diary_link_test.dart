import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

void main() {
  late TestPantryBoxes boxes;
  late PantryRepository repository;
  late PantryDiaryLink link;
  final now = DateTime(2026, 12, 24, 10);
  final milk = food('Lait', code: '123', unit: 'ml');

  setUpAll(registerHiveAdaptersOnce);
  setUp(() async {
    boxes = await TestPantryBoxes.open();
    repository = boxes.repository(now: () => now);
    link = PantryDiaryLink(openRepository: () async => repository);
  });
  tearDown(() => boxes.dispose());

  IntakeEntity entry(
    String id,
    MealEntity meal,
    double amount, {
    DateTime? on,
  }) => IntakeEntity(
    id: id,
    unit: 'ml',
    amount: amount,
    type: IntakeTypeEntity.breakfast,
    meal: meal,
    dateTime: on ?? now,
  );

  Future<void> stockMilk([double quantity = 1000]) => repository.saveItem(
    stock('m', 'Lait', quantity, unit: PantryUnit.ml, meal: milk),
  );

  double? left() => repository.getItem('m')?.quantity;

  test('logging a stocked food takes it off', () async {
    await stockMilk();
    await link.onAdded(entry('e', milk, 250));
    expect(left(), 750);
    final movement = repository.getMovements().single;
    expect(movement.reason, StockMovementReason.diary);
    expect(movement.amount, 250);
    expect(link.takeNews().single.quantity, 750);
    expect(link.takeNews(), isEmpty);
  });

  test('deleting the entry puts it back, even the last of it', () async {
    await stockMilk(200);
    await link.onAdded(entry('e', milk, 250));
    expect(left(), isNull);
    await link.onDeleted(entry('e', milk, 250));
    expect(left(), 200);
    expect(repository.getMovements(), isEmpty);
  });

  test('changing the amount takes or returns the difference', () async {
    await stockMilk();
    await link.onAdded(entry('e', milk, 250));
    await link.onAmountChanged(entry('e', milk, 400));
    expect(left(), 600);
    await link.onAmountChanged(entry('e', milk, 100));
    expect(left(), 900);
    expect(repository.getMovements(), hasLength(1));
  });

  test('moving an entry to another meal changes nothing', () async {
    await stockMilk(300);
    final before = entry('e', milk, 250);
    await link.onAdded(before);
    expect(left(), 50);
    await link.replacing(before, () async {
      await link.onAdded(entry('copy', milk, 250));
      await link.onDeleted(before);
    });
    expect(left(), 50);
    await link.onDeleted(entry('copy', milk, 250));
    expect(left(), 300);
  });

  test('only a sure match counts', () async {
    await stockMilk();
    await link.onAdded(entry('a', food('Lait demi-écrémé', code: '9'), 100));
    await link.onAdded(entry('b', food('Lait de coco', code: '8'), 100));
    expect(left(), 1000);
    await link.onAdded(entry('c', food('lait', code: '7'), 100));
    expect(left(), 900);
  });

  test('a meal from before the food came in takes nothing', () async {
    await repository.saveItem(
      PantryItemEntity(
        id: 'm',
        kind: PantryItemKind.ingredient,
        name: 'Lait',
        snapshotMeal: milk,
        quantity: 1000,
        unit: PantryUnit.ml,
        locationId: 'fridge',
        expiresOn: null,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await link.onAdded(
      entry('e', milk, 250, on: now.subtract(const Duration(days: 1))),
    );
    expect(left(), 1000);
  });

  test('the opened packet goes first, then the next', () async {
    await repository.saveItems([
      stock('new', 'Lait', 1000, unit: PantryUnit.ml, meal: milk),
      stock(
        'm',
        'Lait',
        100,
        unit: PantryUnit.ml,
        meal: milk,
      ).copyWith(openedOn: now),
    ]);
    await link.onAdded(entry('e', milk, 250));
    expect(left(), isNull);
    expect(repository.getItem('new')!.quantity, 850);
    await link.onDeleted(entry('e', milk, 250));
    expect(left(), 100);
    expect(repository.getItem('new')!.quantity, 1000);
  });

  test('a cooked dish goes down by portions', () async {
    final lasagna = recipe('Lasagnes', {
      food('Pâtes'): 1200,
    }, servings: 4).toMealEntity();
    await repository.saveItem(
      stock(
        'm',
        'Lasagnes',
        3,
        unit: PantryUnit.portion,
        kind: PantryItemKind.prepared,
        portionWeightG: 300,
        meal: lasagna,
      ),
    );
    await link.onAdded(entry('e', lasagna, 300));
    expect(left(), 2);
  });

  test('eating from the stock takes it once and follows the entry', () async {
    await stockMilk();
    await eatFromPantry(
      repository,
      (meal, grams, type, day) => link.onAdded(entry('e', meal, grams)),
      repository.getItem('m')!,
      200,
      IntakeTypeEntity.breakfast,
      now,
    );
    expect(left(), 800);
    await link.onDeleted(entry('e', milk, 200));
    expect(left(), 1000);
  });

  test('taking without logging leaves the diary out of it', () async {
    await stockMilk();
    var logged = 0;
    final cubit = PantryCubit(
      repository,
      loadRecipes: () => const [],
      logIntake: (_, _, _, _) async => logged++,
    );
    await cubit.takeWithoutLogging(repository.getItem('m')!, 500);
    await cubit.close();
    expect(left(), 500);
    expect(logged, 0);
    expect(repository.getMovements().single.reason, StockMovementReason.other);
  });

  test('deleting an old entry does not refill the stock', () async {
    await stockMilk();
    final old = entry(
      'e',
      milk,
      250,
      on: now.subtract(const Duration(days: 30)),
    );
    await link.onAdded(old);
    await link.onDeleted(old);
    expect(left(), 750);
  });

  test('a stock that fails never fails the diary', () async {
    final broken = PantryDiaryLink(
      openRepository: () async => throw StateError('no box'),
    );
    await broken.onAdded(entry('e', milk, 250));
    await broken.onDeleted(entry('e', milk, 250));
  });
}
