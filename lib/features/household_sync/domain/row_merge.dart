import 'dart:math';

/// A row as it travels: a JSON object, or null once deleted.
typedef RowData = Map<String, dynamic>;

/// How two versions of one kind of row are reconciled when both phones
/// changed it since they last agreed.
class MergePolicy {
  /// Fields that only make sense together: a conflict on one is a conflict
  /// on the whole group. Any other field is its own group.
  final List<Set<String>> groups;

  /// `quantity` is a stock level: what each phone took off (or added) is
  /// applied, instead of one phone's figure overwriting the other's.
  final bool addsUpQuantities;

  /// Whether a row edited on one phone survives being deleted on the other.
  final bool editBeatsDelete;

  const MergePolicy({
    this.groups = const [],
    this.addsUpQuantities = false,
    this.editBeatsDelete = false,
  });

  Set<String> _groupOf(String key) =>
      groups.firstWhere((g) => g.contains(key), orElse: () => {key});

  /// Three-way merge of [local] and [remote], both descending from [base].
  RowData? merge(RowData? base, RowData? local, RowData? remote) {
    if (sameRow(local, base)) return remote;
    if (sameRow(remote, base)) return local;
    if (base == null) return newest(local, remote);
    if (local == null || remote == null) {
      return _deletedVersusEdited(base, (local ?? remote)!);
    }

    final localIsNewer = _updatedAt(local).isAfter(_updatedAt(remote));
    final merged = <String, dynamic>{};
    final done = <String>{};
    for (final key in {...remote.keys, ...local.keys}) {
      if (!done.add(key)) continue;
      final group = _groupOf(key);
      done.addAll(group);
      bool changedIn(RowData row) =>
          group.any((k) => !sameJson(row[k], base[k]));
      final inLocal = changedIn(local);
      final inRemote = changedIn(remote);
      final winner = inLocal && inRemote
          ? (localIsNewer ? local : remote)
          : (inLocal ? local : remote);
      for (final k in group) {
        if (winner.containsKey(k)) merged[k] = winner[k];
      }
      if (addsUpQuantities &&
          group.contains('quantity') &&
          inLocal &&
          inRemote &&
          local['unit'] == base['unit'] &&
          remote['unit'] == base['unit']) {
        final before = _number(base['quantity']);
        final left =
            _number(local['quantity']) + _number(remote['quantity']) - before;
        if (left <= _nothingLeft) return null;
        merged['quantity'] = left;
      }
    }
    merged['updatedAt'] = (localIsNewer ? local : remote)['updatedAt'];
    return merged;
  }

  RowData? _deletedVersusEdited(RowData base, RowData edited) {
    if (editBeatsDelete) return edited;
    if (!addsUpQuantities || edited['unit'] != base['unit']) return null;
    // One phone finished the packet while the other topped it up: what was
    // added is still there.
    final added = _number(edited['quantity']) - _number(base['quantity']);
    return added > _nothingLeft ? {...edited, 'quantity': added} : null;
  }

  /// Picks the version saved last. Only for rows the phones never agreed on.
  static RowData? newest(RowData? local, RowData? remote) {
    if (local == null || remote == null) return local ?? remote;
    return _updatedAt(local).isAfter(_updatedAt(remote)) ? local : remote;
  }

  /// Below this a quantity is rounding noise, not food.
  static const _nothingLeft = 0.001;

  static double _number(Object? v) => v is num ? max(0, v.toDouble()) : 0;

  static DateTime _updatedAt(RowData row) =>
      DateTime.tryParse('${row['updatedAt']}') ??
      DateTime.fromMillisecondsSinceEpoch(0);
}

/// Same content, whenever it was saved: `updatedAt` alone is no change.
bool sameRow(RowData? a, RowData? b) {
  if (a == null || b == null) return a == null && b == null;
  return {
    ...a.keys,
    ...b.keys,
  }.every((k) => k == 'updatedAt' || sameJson(a[k], b[k]));
}

/// Deep equality of decoded JSON. A missing key equals an explicit null, so
/// a field added in a later app version is not a difference by itself.
bool sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return {...a.keys, ...b.keys}.every((k) => sameJson(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
