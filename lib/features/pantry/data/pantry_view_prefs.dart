import 'package:hive_ce_flutter/hive_flutter.dart';

/// How this phone shows the stock: which places are folded. Kept apart from
/// the household data because it is a matter of taste for each phone and
/// must not travel with a sync.
class PantryViewPrefs {
  static const _collapsedKey = 'collapsedLocations';

  final Box<dynamic>? _box;
  final Set<String> _collapsed;

  PantryViewPrefs(Box<dynamic> box)
    : _box = box,
      _collapsed = {...?(box.get(_collapsedKey) as List?)?.cast<String>()};

  /// Not saved anywhere: for tests, and when the box can't be opened.
  PantryViewPrefs.inMemory() : _box = null, _collapsed = {};

  Set<String> get collapsed => Set.unmodifiable(_collapsed);

  Future<void> setCollapsed(String locationId, bool collapsed) async {
    if (collapsed) {
      _collapsed.add(locationId);
    } else {
      _collapsed.remove(locationId);
    }
    await _box?.put(_collapsedKey, _collapsed.toList());
  }
}
