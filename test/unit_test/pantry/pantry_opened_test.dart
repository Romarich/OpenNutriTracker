import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_reminders.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

/// A scanned food that states its pack size.
MealEntity packed(String name, String pack, {String? code}) => MealEntity(
  code: code ?? name,
  name: name,
  url: null,
  mealQuantity: pack,
  mealUnit: 'ml',
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);

void main() {
  final today = DateTime(2026, 12, 24, 10);

  group('how long opened food is good', () {
    final milk = stock(
      'm',
      'Lait',
      1000,
      expiresOn: DateTime(2027, 2, 1),
    ).copyWith(daysAfterOpening: 3);

    test('a closed packet keeps its use-by date', () {
      expect(milk.goodUntil, DateTime(2027, 2, 1));
    });

    test('opening shortens it', () {
      final opened = milk.copyWith(openedOn: today);
      expect(opened.goodUntil, DateTime(2026, 12, 27));
      expect(opened.daysUntilExpiry(today), 3);
    });

    test('opening never extends it', () {
      final opened = milk.copyWith(
        openedOn: today,
        expiresOn: DateTime(2026, 12, 25),
      );
      expect(opened.goodUntil, DateTime(2026, 12, 25));
    });

    test('opened with no known limit keeps the use-by date', () {
      final opened = milk.copyWith(
        openedOn: today,
        clearDaysAfterOpening: true,
      );
      expect(opened.goodUntil, DateTime(2027, 2, 1));
    });

    test('a planned meal does not count on it past that day', () {
      final opened = milk.copyWith(openedOn: today);
      const freshness = PlanFreshness();
      expect(freshness.expiredBy(opened, DateTime(2026, 12, 27)), isFalse);
      expect(freshness.expiredBy(opened, DateTime(2026, 12, 28)), isTrue);
    });
  });

  group('reminders', () {
    test('the morning before the last good day, and on that day', () {
      final opened = stock(
        'm',
        'Lait',
        1000,
      ).copyWith(openedOn: today, daysAfterOpening: 3);
      final plan = PantryReminders.plan([opened], today);
      expect(plan.map((r) => r.when), [
        DateTime(2026, 12, 26, 9),
        DateTime(2026, 12, 27, 9),
      ]);
      expect(plan.map((r) => r.items.single.$2), [1, 0]);
    });

    test('one notification for several foods, none for the past', () {
      final a = stock(
        'a',
        'Lait',
        1,
      ).copyWith(openedOn: today, daysAfterOpening: 1);
      final b = stock(
        'b',
        'Crème',
        1,
      ).copyWith(openedOn: today, daysAfterOpening: 2);
      final plan = PantryReminders.plan([a, b], today);
      // Lait's first morning, today at 9, has gone by.
      expect(plan.map((r) => r.when), [
        DateTime(2026, 12, 25, 9),
        DateTime(2026, 12, 26, 9),
      ]);
      expect(plan.first.items.map((i) => i.$1.name), ['Lait', 'Crème']);
    });

    test('closed food gives none', () {
      final closed = stock(
        'm',
        'Lait',
        1000,
        expiresOn: DateTime(2026, 12, 27),
      ).copyWith(daysAfterOpening: 3);
      expect(PantryReminders.plan([closed], today), isEmpty);
    });
  });

  group('in the stock', () {
    late TestPantryBoxes boxes;
    late PantryRepository repository;
    late DateTime clock;

    setUpAll(registerHiveAdaptersOnce);
    setUp(() async {
      clock = today;
      boxes = await TestPantryBoxes.open();
      repository = boxes.repository(now: () => clock);
    });
    tearDown(() => boxes.dispose());

    StockChange take(PantryItemEntity item, double amount) =>
        const PlanStockConsumptionUseCase().take(item, amount);

    test('opening one bottle of three leaves two closed', () async {
      await repository.saveItem(stock('m', 'Lait', 3000, unit: PantryUnit.ml));
      await repository.openItem(
        repository.getItem('m')!,
        on: today,
        daysAfterOpening: 3,
        quantity: 1000,
      );
      final opened = repository.getItem('m')!;
      final closed = repository.getItems().singleWhere((i) => i.id != 'm');
      expect((opened.quantity, opened.isOpened), (1000, true));
      expect((closed.quantity, closed.isOpened), (2000, false));
      expect(closed.daysAfterOpening, 3);
      expect(opened.fullness, 1);
      expect(closed.fullness, 1);
    });

    test('taking from a closed pack opens one packet of it', () async {
      await repository.saveItem(
        stock(
          'm',
          'Lait',
          2000,
          unit: PantryUnit.ml,
          meal: packed('Lait', '1000'),
        ).copyWith(daysAfterOpening: 3),
      );
      await repository.applyChange(
        take(repository.getItem('m')!, 200),
        StockMovementReason.other,
      );
      final opened = repository.getItem('m')!;
      expect((opened.quantity, opened.isOpened), (800, true));
      expect(opened.fullness, 0.8);
      final closed = repository.getItems().singleWhere((i) => i.id != 'm');
      expect((closed.quantity, closed.isOpened), (1000, false));
    });

    test('finishing whole packets opens nothing', () async {
      await repository.saveItem(
        stock(
          'm',
          'Lait',
          2000,
          unit: PantryUnit.ml,
          meal: packed('Lait', '1000'),
        ).copyWith(daysAfterOpening: 3),
      );
      await repository.applyChange(
        take(repository.getItem('m')!, 1000),
        StockMovementReason.other,
      );
      expect(repository.getItems().single.isOpened, isFalse);
    });

    test('without a known limit, taking does not mark it opened', () async {
      await repository.saveItem(stock('r', 'Riz', 1000));
      await repository.applyChange(
        take(repository.getItem('r')!, 200),
        StockMovementReason.other,
      );
      expect(repository.getItem('r')!.isOpened, isFalse);
      expect(repository.getItem('r')!.fullness, 0.8);
    });

    test('remembers how long a food keeps, once used up too', () async {
      await repository.saveItem(
        stock('m', 'Lait', 1000).copyWith(daysAfterOpening: 4),
      );
      await repository.deleteItem('m');
      expect(repository.knownDaysAfterOpening(null, 'lait'), 4);
      expect(repository.knownDaysAfterOpening(null, 'Lait de coco'), isNull);
    });

    test(
      'setting what is left goes to the history and can be undone',
      () async {
        await repository.saveItem(stock('m', 'Lait', 1000));
        await repository.setRemaining(repository.getItem('m')!, 250);
        expect(repository.getItem('m')!.fullness, 0.25);

        final movement = repository.getMovements().single;
        expect(movement.reason, StockMovementReason.corrected);
        expect(movement.amount, 750);

        await repository.undoMovement(movement);
        expect(repository.getItem('m')!.quantity, 1000);
        expect(repository.getMovements(), isEmpty);
      },
    );

    test(
      'setting it to nothing removes it, and undoing brings it back',
      () async {
        await repository.saveItem(stock('m', 'Lait', 1000));
        await repository.setRemaining(repository.getItem('m')!, 0);
        expect(repository.getItems(), isEmpty);
        await repository.undoMovement(repository.getMovements().single);
        expect(repository.getItem('m')!.quantity, 1000);
      },
    );

    test('undoing does not bring back what was thrown away', () async {
      await repository.saveItem(stock('m', 'Lait', 1000));
      await repository.applyChange(
        take(repository.getItem('m')!, 200),
        StockMovementReason.other,
      );
      await repository.deleteItem('m');
      await repository.undoMovement(repository.getMovements().single);
      expect(repository.getItems(), isEmpty);
    });

    test('a new size on an untouched packet is no consumption', () async {
      await repository.saveItem(stock('m', 'Lait', 1000));
      await repository.editItem(
        repository.getItem('m')!.copyWith(quantity: 100),
      );
      expect(repository.getItem('m')!.fullness, 1);
      expect(repository.getMovements(), isEmpty);

      await repository.applyChange(
        take(repository.getItem('m')!, 40),
        StockMovementReason.other,
      );
      await repository.editItem(
        repository.getItem('m')!.copyWith(quantity: 50),
      );
      expect(repository.getItem('m')!.fullness, 0.5);
      expect(repository.getMovements(), hasLength(2));
    });
  });
}
