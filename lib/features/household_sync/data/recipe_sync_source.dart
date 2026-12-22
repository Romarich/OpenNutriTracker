import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/household_sync/data/row_json.dart';
import 'package:opennutritracker/features/household_sync/data/sync_source.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

/// Shares the recipe library.
///
/// `RecipeBox` belongs to upstream: a deleted recipe just disappears from
/// it, with no tombstone. The engine sees the deletion by comparing with
/// what it last agreed with the server.
///
/// A photo travels as the hash of its file (`photo`), the path being this
/// phone's business.
class RecipeSyncSource extends SyncSource implements PhotoStore {
  static const maxPhotoBytes = 8 * 1024 * 1024;

  final RecipeDataSource _recipes;
  final Future<void> Function(String id) _delete;
  final Future<Directory> Function() _photoDirectory;

  final Expando<RowData> _converted = Expando();
  final Map<String, ({DateTime modified, int size, String? hash})> _hashes = {};

  RecipeSyncSource(
    this._recipes, {

    /// Deletes a recipe the way the app does.
    required Future<void> Function(String id) delete,
    Future<Directory> Function()? photoDirectory,
  }) : _delete = delete,
       _photoDirectory =
           photoDirectory ??
           (() => UserImageStorage.ensureDirectory(UserImageKind.recipe));

  @override
  String get kind => 'recipe';

  @override
  MergePolicy get policy => const MergePolicy(
    groups: [
      {'ingredients', 'totalWeightG', 'aggregatedNutrimentsPer100'},
    ],
    // Writing a recipe takes longer than deleting it again.
    editBeatsDelete: true,
  );

  @override
  Future<Map<String, RowData?>> readAll() async => {
    for (final recipe in _recipes.getAllRecipes())
      recipe.id: await _data(recipe),
  };

  @override
  Future<RowData?> read(String id) async {
    final recipe = _recipes.getRecipeById(id);
    return recipe == null ? null : _data(recipe);
  }

  Future<RowData> _data(RecipeDBO recipe) async {
    final data = _converted[recipe] ??= _travel(recipe);
    return {...data, 'photo': await _photoHash(recipe.imagePath)};
  }

  RowData _travel(RecipeDBO recipe) {
    final json = toTravelJson(recipe.toJson())..remove('imagePath');
    for (final ingredient in json['ingredients'] as List) {
      (ingredient['snapshotMeal'] as Map).remove('localImagePath');
    }
    return json;
  }

  @override
  RowData normalize(RowData data) => {
    ..._travel(RecipeDBO.fromJson(fromTravelJson(data))),
    'photo': data['photo'],
  };

  @override
  Future<void> write(String id, RowData data) async {
    final json = fromTravelJson(data);
    final before = _recipes.getRecipeById(id);
    final hash = data['photo'] as String?;
    final hashBefore = await _photoHash(before?.imagePath);
    json['imagePath'] = hash == null
        ? null
        : hash == hashBefore
        ? before!.imagePath
        : _relativePath(hash);

    final localPhotos = {
      for (final i in before?.ingredients ?? const [])
        if (i.snapshotMeal.code != null)
          i.snapshotMeal.code: i.snapshotMeal.localImagePath,
    };
    for (final ingredient in json['ingredients'] as List) {
      final meal = ingredient['snapshotMeal'] as Map;
      meal['localImagePath'] = localPhotos[meal['code']];
    }
    await _recipes.saveRecipe(RecipeDBO.fromJson(json));
  }

  @override
  Future<void> remove(String id) => _delete(id);

  @override
  Stream<void> watch() => _recipes.watch();

  /// A recipe already on this phone with the same name and ingredients as
  /// [data], e.g. the same QR code imported on both phones before sharing.
  String? findTwin(RowData data) {
    final wanted = _fingerprint(data);
    for (final recipe in _recipes.getAllRecipes()) {
      if (recipe.id != data['id'] &&
          _fingerprint(_converted[recipe] ??= _travel(recipe)) == wanted) {
        return recipe.id;
      }
    }
    return null;
  }

  static String _fingerprint(RowData data) => [
    '${data['name']}'.trim().toLowerCase(),
    data['servingsCount'],
    for (final i in data['ingredients'] as List)
      '${i['snapshotMeal']['name']}|${i['amount']}|${i['unit']}',
  ].join('\n');

  /// Remembers the recipes as they are, and returns what puts back those
  /// that an older version replaced in the meantime. The app's import
  /// overwrites recipes whatever their age, which would undo the other
  /// phones' edits too.
  Future<Future<void> Function()> guardAgainstOlderVersions() async {
    final before = [
      for (final recipe in _recipes.getAllRecipes())
        (
          recipe: recipe,
          photo: recipe.imagePath == null
              ? null
              : await _readIfPresent(await _file(recipe.imagePath!)),
        ),
    ];
    return () async {
      for (final (:recipe, :photo) in before) {
        final now = _recipes.getRecipeById(recipe.id);
        if (now == null || !now.updatedAt.isBefore(recipe.updatedAt)) continue;
        if (photo != null) {
          await (await _file(
            recipe.imagePath!,
          )).writeAsBytes(photo, flush: true);
        }
        // A copy: Hive won't take back an object it has replaced.
        await _recipes.saveRecipe(
          RecipeDBO.fromJson(
            jsonDecode(jsonEncode(recipe.toJson())) as Map<String, dynamic>,
          ),
        );
      }
    };
  }

  static Future<Uint8List?> _readIfPresent(File file) async =>
      await file.exists() ? file.readAsBytes() : null;

  // --- Photos --------------------------------------------------------------

  static String _relativePath(String hash) =>
      UserImageStorage.relativePathFor(UserImageKind.recipe, 'shared-$hash');

  Future<File> _file(String relativePath) async =>
      File('${(await _photoDirectory()).path}/${relativePath.split('/').last}');

  /// Null when there is no photo, or none that can be sent.
  Future<String?> _photoHash(String? relativePath) async {
    if (relativePath == null) return null;
    final file = await _file(relativePath);
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) return null;
    final known = _hashes[relativePath];
    if (known != null &&
        known.modified == stat.modified &&
        known.size == stat.size) {
      return known.hash;
    }
    final hash = stat.size == 0 || stat.size > maxPhotoBytes
        ? null
        : sha1.convert(await file.readAsBytes()).toString();
    _hashes[relativePath] = (
      modified: stat.modified,
      size: stat.size,
      hash: hash,
    );
    return hash;
  }

  @override
  Future<Uint8List?> readPhoto(String hash) async {
    for (final recipe in _recipes.getAllRecipes()) {
      if (await _photoHash(recipe.imagePath) == hash) {
        return (await _file(recipe.imagePath!)).readAsBytes();
      }
    }
    final received = await _file(_relativePath(hash));
    return await received.exists() ? received.readAsBytes() : null;
  }

  @override
  Future<void> savePhoto(String hash, Uint8List bytes) async =>
      (await _file(_relativePath(hash))).writeAsBytes(bytes, flush: true);
}
