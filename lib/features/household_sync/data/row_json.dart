import 'dart:convert';

import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

/// Moments, sent in UTC. Every other date in a row (`expiresOn`, `openedOn`, `day`) is a
/// calendar day: it travels without a time zone so that it stays the same
/// day on a phone set to another one.
const _instants = {'createdAt', 'updatedAt', 'deletedAt', 'cookedAt'};
const _days = {'expiresOn', 'openedOn', 'day'};

/// A DBO's `toJson()` as plain JSON, in the form that travels.
///
/// Dates are cut to the millisecond, which is what Hive keeps: otherwise a
/// row would look edited after the app restarts.
RowData toTravelJson(Map<String, dynamic> dboJson) {
  final json = jsonDecode(jsonEncode(dboJson)) as RowData;
  for (final key in json.keys.toList()) {
    final value = json[key];
    if (value is! String) continue;
    if (_instants.contains(key)) {
      json[key] = _toMillis(DateTime.parse(value).toUtc()).toIso8601String();
    } else if (_days.contains(key)) {
      json[key] = _toMillis(DateTime.parse(value)).toIso8601String();
    }
  }
  return json;
}

/// The reverse of [toTravelJson], ready for a DBO's `fromJson`.
RowData fromTravelJson(RowData data) {
  final json = jsonDecode(jsonEncode(data)) as RowData;
  for (final key in _instants) {
    final value = json[key];
    if (value is String) {
      json[key] = DateTime.parse(value).toLocal().toIso8601String();
    }
  }
  return json;
}

DateTime _toMillis(DateTime d) => DateTime.fromMillisecondsSinceEpoch(
  d.millisecondsSinceEpoch,
  isUtc: d.isUtc,
);
