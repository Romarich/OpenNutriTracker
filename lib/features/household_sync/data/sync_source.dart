import 'dart:typed_data';

import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

/// One kind of shared row, as stored on this phone.
///
/// The sync engine only knows rows as JSON. A source reads and writes them
/// in the app's own boxes, so sharing something new means adding a source.
abstract class SyncSource {
  /// Names the kind on the server. Never change it once released.
  String get kind;

  MergePolicy get policy;

  /// Every row on this phone by id; null data for a row deleted here.
  Future<Map<String, RowData?>> readAll();

  /// One row; null when it is deleted here or was never here.
  Future<RowData?> read(String id);

  /// When the row was deleted here, if it was and the phone remembers it.
  DateTime? deletedAt(String id) => null;

  /// [data] as this app version would write it back: comparing against that
  /// keeps a field only a newer version knows from looking like an edit.
  /// Throws when this version can't read it.
  RowData normalize(RowData data);

  Future<void> write(String id, RowData data);

  Future<void> remove(String id);

  /// Fires after any write to the rows.
  Stream<void> watch();
}

/// Moves the photos that rows point at with a `photo` hash.
abstract class PhotoStore {
  /// Null when this phone doesn't have it.
  Future<Uint8List?> readPhoto(String hash);

  Future<void> savePhoto(String hash, Uint8List bytes);
}
