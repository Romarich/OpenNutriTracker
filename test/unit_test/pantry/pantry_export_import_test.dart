import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/pantry/data/pantry_backup.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../helpers/hive_test_setup.dart';
import 'pantry_fixtures.dart';

// Every dataset but the pantry is empty; [_Activities.writes] shows whether
// an import got as far as writing.
class _Activities extends Fake implements UserActivityRepository {
  int writes = 0;

  @override
  Future<List<UserActivityDBO>> getAllUserActivityDBO() async => [];

  @override
  Future<void> upsertAllUserActivityDBOs(List<UserActivityDBO> dbos) async =>
      writes++;
}

class _Intakes extends Fake implements IntakeRepository {
  @override
  Future<List<IntakeDBO>> getAllIntakesDBO() async => [];

  @override
  Future<void> upsertAllIntakeDBOs(List<IntakeDBO> intakeDBOs) async {}
}

class _TrackedDays extends Fake implements TrackedDayRepository {
  @override
  Future<List<TrackedDayDBO>> getAllTrackedDaysDBO() async => [];

  @override
  Future<void> addAllTrackedDays(List<TrackedDayDBO> trackedDaysDBO) async {}
}

class _Recipes extends Fake implements RecipeRepository {
  @override
  List<RecipeDBO> getAllRecipesDBO() => [];

  @override
  Future<void> addAllRecipeDBOs(List<RecipeDBO> recipes) async {}
}

class _CustomMeals extends Fake implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => [];
}

class _Weights extends Fake implements WeightLogRepository {
  @override
  Future<List<WeightLogDBO>> getAllEntriesDBO() async => [];

  @override
  Future<void> addAllEntries(List<WeightLogDBO> entries) async {}
}

class _Templates extends Fake implements CustomActivityTemplateRepository {
  @override
  Future<List<CustomActivityTemplateDBO>> allTemplateDBOs() async => [];

  @override
  Future<void> upsertAllTemplateDBOs(
    List<CustomActivityTemplateDBO> templates,
  ) async {}
}

class _Favourites extends Fake implements FavouriteMealRepository {
  @override
  Future<List<FavouriteMealDBO>> getAllFavouritesDBO() async => [];

  @override
  Future<void> addAllFavouriteDBOs(List<FavouriteMealDBO> dbos) async {}
}

class _Config extends Fake implements ConfigRepository {
  @override
  Future<ConfigDBO> getConfigDBO() async => ConfigDBO.empty();

  @override
  Future<void> setConfigGoalSettings({
    required double? kcalAdjustment,
    required double? carbGoalPct,
    required double? proteinGoalPct,
    required double? fatGoalPct,
    required Map<String, int>? mealKcalSharesPct,
    required int? dailyWaterGoalMl,
  }) async {}
}

/// Same shape as `favourite_export_import_test.dart`.
final class _PickedFile extends PlatformFile {
  _PickedFile(this.uri);

  @override
  final Uri uri;

  @override
  String get name => 'backup.zip';

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => null;

  @override
  Future<int> length() => File(path!).length();

  @override
  Future<Uint8List> readAsBytes() => File(path!).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path!).openRead().cast();
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

/// The pantry travels through the app's own export and import.
void main() {
  late Directory root;
  late PathProviderPlatform originalPaths;
  late TestPantryBoxes sourceBoxes;
  late TestPantryBoxes targetBoxes;
  late PantryRepository source;
  late PantryRepository target;
  late _Activities activities;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ont_pantry_');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(root.path);
    sourceBoxes = await TestPantryBoxes.open();
    targetBoxes = await TestPantryBoxes.open();
    source = sourceBoxes.repository();
    target = targetBoxes.repository();
    activities = _Activities();
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPaths;
    await sourceBoxes.dispose();
    await targetBoxes.dispose();
    await root.delete(recursive: true);
  });

  Future<Archive> export({ExportFormat format = ExportFormat.json}) =>
      ExportDataUsecase(
        activities,
        _Intakes(),
        _TrackedDays(),
        _Recipes(),
        _CustomMeals(),
        _Weights(),
        _Templates(),
        _Config(),
        _Favourites(),
        pantryBackup: PantryBackup(openRepository: () async => source),
      ).assembleArchive(
        format: format,
        userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
        userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
        trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
        recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
        weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
        customActivityTemplateJsonFileName:
            ExportImportBloc.customActivityTemplateJsonFileName,
      );

  Future<bool> import(Archive archive) async {
    final zip = File('${root.path}/backup.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive));
    return ImportDataUsecase(
      activities,
      _Intakes(),
      _TrackedDays(),
      _Recipes(),
      _Weights(),
      _Templates(),
      _Config(),
      _Favourites(),
      pickFile: () async => _PickedFile(zip.uri),
      pantryBackup: PantryBackup(openRepository: () async => target),
    ).importData(
      ExportImportBloc.userActivityJsonFileName,
      ExportImportBloc.userIntakeJsonFileName,
      ExportImportBloc.trackedDayJsonFileName,
      ExportImportBloc.recipeJsonFileName,
      ExportImportBloc.weightLogJsonFileName,
      ExportImportBloc.customActivityTemplateJsonFileName,
    );
  }

  test('a JSON backup restores the stock', () async {
    await source.saveItem(stock('rice', 'Riz', 500, meal: food('Riz')));
    expect(await import(await export()), isTrue);
    expect(target.getItems(), source.getItems());
    expect(target.getItems(), hasLength(1));
  });

  test('a CSV export leaves the pantry out', () async {
    final archive = await export(format: ExportFormat.csv);
    expect(archive.findFile(PantryBackup.fileName), isNull);
  });

  test('a zip without the pantry file imports and keeps the stock', () async {
    await target.saveItem(stock('rice', 'Riz', 500));
    final full = await export();
    final upstream = Archive();
    for (final file in full.files) {
      if (file.name != PantryBackup.fileName) upstream.addFile(file);
    }
    expect(await import(upstream), isTrue);
    expect(activities.writes, 1);
    expect(target.getItems(), hasLength(1));
  });

  test('a malformed pantry file rejects the zip before any write', () async {
    final archive = await export();
    final bad = utf8.encode('{"version":1,"items":[{"id":3}]}');
    archive.addFile(ArchiveFile(PantryBackup.fileName, bad.length, bad));
    await expectLater(
      import(archive),
      throwsA(
        isA<ExportImportFailure>().having(
          (f) => f.reason,
          'reason',
          ExportImportFailureReason.unreadableOrWrongFormat,
        ),
      ),
    );
    expect(activities.writes, 0);
  });
}
