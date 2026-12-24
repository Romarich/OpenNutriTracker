import 'dart:async';

import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_stock_consumption_usecase.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:synchronized/synchronized.dart';

/// Keeps the household stock in step with the diary: logging a food that is
/// in stock takes it off, deleting the entry puts it back, and changing its
/// amount takes the difference.
///
/// Only a sure match counts (same barcode or recipe, or the same name): a
/// recipe can settle for "some milk", but taking the wrong food off the
/// stock behind the user's back is worse than taking nothing.
///
/// The diary comes first: whatever goes wrong here is logged, never thrown.
class PantryDiaryLink {
  static final instance = PantryDiaryLink();

  static final _log = Logger('PantryDiaryLink');
  static const _handlerKey = #pantryDiaryLinkHandler;

  final Future<PantryRepository> Function() _openRepository;
  final FoodNameMatcher _matcher;
  final PlanStockConsumptionUseCase _plan;

  /// One change at a time, so two foods logged together can't both count the
  /// same quantity.
  final _lock = Lock();

  final _news = <(DateTime, PantryItemEntity)>[];

  PantryDiaryLink({
    Future<PantryRepository> Function() openRepository =
        PantryModule.repository,
    FoodNameMatcher matcher = const FoodNameMatcher(),
    PlanStockConsumptionUseCase plan = const PlanStockConsumptionUseCase(),
  }) : _openRepository = openRepository,
       _matcher = matcher,
       _plan = plan;

  // --- Exceptions to the rule ------------------------------------------------

  /// Runs [action], during which logging takes nothing from the stock.
  /// Returns the ids of the entries it logged.
  static Future<List<String>> withoutTaking(
    Future<void> Function() action,
  ) async {
    final logged = <String>[];
    await _handling((entry) async => logged.add(entry.id), action);
    return logged;
  }

  /// Runs [action], which logs a copy of [entry] and deletes the original:
  /// the copy inherits what the original took.
  Future<T> replacing<T>(IntakeEntity entry, Future<T> Function() action) =>
      _handling(
        (copy) => _safely((r) => r.moveIntake(entry.id, copy.id)),
        action,
      );

  static Future<T> _handling<T>(
    Future<void> Function(IntakeEntity) handler,
    Future<T> Function() action,
  ) => runZoned(action, zoneValues: {_handlerKey: handler});

  // --- What the diary reports ------------------------------------------------

  Future<void> onAdded(IntakeEntity entry) async {
    final handler = Zone.current[_handlerKey];
    if (handler is Future<void> Function(IntakeEntity)) return handler(entry);
    await _safely((repository) => _take(repository, entry));
  }

  /// Entries older than this no longer touch the stock when deleted: the
  /// shelves have moved on, and clearing out an old diary must not refill
  /// the fridge.
  static const _correctable = Duration(days: 7);

  Future<void> onDeleted(IntakeEntity entry) => _safely((repository) async {
    if (entry.dateTime.isBefore(repository.now().subtract(_correctable))) {
      return;
    }
    for (final m in repository.movementsOfIntake(entry.id)) {
      await repository.undoMovement(m);
    }
  });

  /// An entry that took nothing when it was logged still takes nothing.
  Future<void> onAmountChanged(IntakeEntity entry) =>
      _safely((repository) async {
        final before = repository.movementsOfIntake(entry.id);
        if (before.isEmpty) return;
        for (final m in before) {
          await repository.undoMovement(m);
        }
        await _take(
          repository,
          entry,
          from: {for (final m in before) m.itemId},
          at: before.first.createdAt,
        );
      });

  Future<void> _safely(
    Future<void> Function(PantryRepository repository) change,
  ) async {
    try {
      final repository = await _openRepository();
      await _lock.synchronized(() => change(repository));
    } catch (e, st) {
      _log.warning('Could not bring the stock in step with the diary', e, st);
    }
  }

  /// Takes [entry] off the stock, starting with the rows in [from].
  Future<void> _take(
    PantryRepository repository,
    IntakeEntity entry, {
    Set<String> from = const {},
    DateTime? at,
  }) async {
    var needG = entry.amount;
    for (final row in _rowsFor(repository, entry, from)) {
      if (needG <= 0) break;
      final perUnit = row.gramsPerUnit!;
      final haveG = row.quantity * perUnit;
      final takeG = haveG < needG ? haveG : needG;
      final change = _plan.take(row, takeG / perUnit);
      await repository.applyChange(
        change,
        StockMovementReason.diary,
        intakeId: entry.id,
        at: at,
      );
      needG -= takeG;
      _news.add((
        DateTime.now(),
        change.updated.firstOrNull ?? row.copyWith(quantity: 0),
      ));
    }
  }

  List<PantryItemEntity> _rowsFor(
    PantryRepository repository,
    IntakeEntity entry,
    Set<String> from,
  ) {
    final day = _date(entry.dateTime);
    final rows = <(PantryItemEntity, int)>[];
    for (final row in repository.getItems()) {
      if (row.quantity <= 0 || (row.gramsPerUnit ?? 0) <= 0) continue;
      if (from.contains(row.id)) {
        rows.add((row, 4));
        continue;
      }
      // A meal from before the food came in can't have used it.
      if (day.isBefore(_date(row.createdAt))) continue;
      final quality = _matcher.quality(row.snapshotMeal, row.name, entry.meal);
      if (quality >= 2) rows.add((row, quality));
    }
    rows.sort((a, b) {
      final byQuality = b.$2.compareTo(a.$2);
      if (byQuality != 0) return byQuality;
      if (a.$1.isOpened != b.$1.isOpened) return a.$1.isOpened ? -1 : 1;
      return MatchRecipesUseCase.byExpiry(a.$1, b.$1);
    });
    return [for (final (row, _) in rows) row];
  }

  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The rows logging just took from, as they were left, for the message
  /// shown after logging. Each is given out once.
  List<PantryItemEntity> takeNews() {
    final since = DateTime.now().subtract(const Duration(seconds: 10));
    final fresh = {
      for (final (at, row) in _news)
        if (at.isAfter(since)) row.id: row,
    };
    _news.clear();
    return fresh.values.toList();
  }
}
