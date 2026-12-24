import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:timezone/timezone.dart' as tz;

/// One notification: the opened food to finish as seen on the morning of
/// [when], with the days each has left then (0 or 1).
class OpenedReminder {
  final DateTime when;
  final List<(PantryItemEntity, int)> items;

  const OpenedReminder(this.when, this.items);
}

/// Warns about opened food the morning before its last good day and on that
/// day. Follows the stock, changes received from another phone included.
class PantryReminders {
  static const _hour = 9;

  /// Notifications are planned for the next mornings that need one, this
  /// many at most; the plan is renewed at every start and stock change.
  static const _slots = 8;

  /// Upstream uses 0 and 1.
  static const _firstId = 15400;
  static const _channelId = 'fork_opened_food';

  static final _log = Logger('PantryReminders');
  static StreamSubscription<void>? _sub;
  static Timer? _pending;

  /// Called once at start-up. Never throws: the app must open regardless.
  static Future<void> start() async {
    try {
      final repository = await PantryModule.repository();
      await _sub?.cancel();
      _sub = repository.watch().listen((_) {
        // One stock change is often several writes.
        _pending?.cancel();
        _pending = Timer(
          const Duration(seconds: 2),
          () => unawaited(_refresh(repository)),
        );
      });
      await _refresh(repository);
    } catch (e, st) {
      _log.warning('Could not start the opened-food reminders', e, st);
    }
  }

  /// Asks the system for the right to notify, the first time it is useful.
  static Future<void> askPermission() async {
    try {
      final service = locator<NotificationService>();
      await service.initialize();
      await service.requestPermission();
    } catch (e, st) {
      _log.warning('Could not ask to notify', e, st);
    }
  }

  /// The notifications [items] call for after [now], soonest first.
  static List<OpenedReminder> plan(
    Iterable<PantryItemEntity> items,
    DateTime now,
  ) {
    final byMorning = <DateTime, List<(PantryItemEntity, int)>>{};
    for (final item in items) {
      final last = item.goodUntil;
      if (item.openedUntil == null || last == null || item.quantity <= 0) {
        continue;
      }
      for (final daysLeft in const [1, 0]) {
        final morning = DateTime(
          last.year,
          last.month,
          last.day - daysLeft,
          _hour,
        );
        if (morning.isAfter(now)) {
          (byMorning[morning] ??= []).add((item, daysLeft));
        }
      }
    }
    final mornings = byMorning.keys.toList()..sort();
    return [
      for (final morning in mornings.take(_slots))
        OpenedReminder(
          morning,
          byMorning[morning]!..sort((a, b) => a.$2.compareTo(b.$2)),
        ),
    ];
  }

  static Future<void> _refresh(PantryRepository repository) async {
    try {
      await locator<NotificationService>().initialize();
      final plugin = FlutterLocalNotificationsPlugin();
      final s = PantryStrings.forLanguage(
        await locator<ConfigRepository>().getSelectedLocale() ??
            PlatformDispatcher.instance.locale.languageCode,
      );
      final reminders = plan(repository.getItems(), repository.now());
      for (var i = 0; i < _slots; i++) {
        final id = _firstId + i;
        if (i >= reminders.length) {
          await plugin.cancel(id: id);
          continue;
        }
        await plugin.zonedSchedule(
          id: id,
          title: s.eatSoonHeader,
          body: [
            for (final (item, days) in reminders[i].items)
              s.openedWarning(item.name, days),
          ].join('\n'),
          scheduledDate: tz.TZDateTime.from(reminders[i].when, tz.local),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              s.reminderChannel,
              channelDescription: s.reminderChannelDescription,
              styleInformation: const BigTextStyleInformation(''),
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e, st) {
      _log.warning('Could not plan the opened-food reminders', e, st);
    }
  }
}
