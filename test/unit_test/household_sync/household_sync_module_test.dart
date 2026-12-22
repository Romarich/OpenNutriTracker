import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/domain/usecase/delete_recipe_usecase.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// The real wiring on the real database, as the app starts it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('opens on the app database, next to the pantry', () async {
    final directory = await Directory.systemTemp.createTemp('module');
    PathProviderPlatform.instance = _Paths(directory.path);
    final db = HiveDBProvider();
    await db.initHiveDB(
      Uint8List.fromList(HiveDBProvider.generateNewHiveEncryptionKey()),
    );
    locator
      ..registerSingleton<HiveDBProvider>(db)
      ..registerSingleton(RecipeDataSource(db))
      ..registerSingleton<DeleteRecipeUseCase>(_NoDelete());

    // Not shared yet: starting does nothing, and does not fail.
    await HouseholdSyncModule.start();
    final controller = await HouseholdSyncModule.controller();
    expect(controller.isConnected, isFalse);
    expect((await PantryModule.repository()).getLocations(), hasLength(3));

    controller.dispose();
    HouseholdSyncModule.overrideForTest(null);
    PantryModule.overrideForTest(null);
    await Hive.close();
    await locator.reset();
    await directory.delete(recursive: true);
  });
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  final String path;

  _Paths(this.path);

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _NoDelete implements DeleteRecipeUseCase {
  @override
  Future<void> delete(String id) async {}
}
