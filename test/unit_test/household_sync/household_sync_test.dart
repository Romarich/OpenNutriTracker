import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/pantry/data/pantry_backup.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/hive_registrar.g.dart';

import '../pantry/pantry_fixtures.dart';
import 'test_phone.dart';
import 'test_server.dart';

/// Two phones and a server. Runs against an in-memory server, and against
/// the real one too when `HOUSEHOLD_SERVER_BIN` names a PocketBase binary:
///
///     HOUSEHOLD_SERVER_BIN=/path/to/pocketbase \
///       flutter test test/unit_test/household_sync
void main() {
  setUpAll(() {
    if (!Hive.isAdapterRegistered(150)) Hive.registerAdapters();
  });

  _scenarios('in-memory server', () async => FakeServer());
  _scenarios(
    'real server',
    RealServer.start,
    skip: RealServer.binary == null ? 'HOUSEHOLD_SERVER_BIN is not set' : null,
  );
}

void _scenarios(
  String name,
  Future<TestServer> Function() start, {
  String? skip,
}) {
  group(name, skip: skip, () {
    late TestServer server;
    late TestPhone a;
    late TestPhone b;

    setUpAll(() async => server = await start());
    tearDownAll(() => server.stop());

    setUp(() async {
      a = await TestPhone.create(server.newClient());
      b = await TestPhone.create(server.newClient());
    });
    tearDown(() async {
      await a.dispose();
      await b.dispose();
    });

    Future<void> pair() async {
      await a.join(await server.firstInvite());
      await b.join(await a.controller.invite());
      await a.sync();
      expect(b.contents, a.contents);
    }

    /// Syncs until nothing moves, then checks both phones agree.
    Future<void> settle() async {
      await a.sync();
      await b.sync();
      await a.sync();
      expect(b.contents, a.contents);
      expect(await a.engine.hasLocalChanges(), isFalse);
      expect(await b.engine.hasLocalChanges(), isFalse);
    }

    test('joining brings both stocks and recipes together', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await a.saveRecipe(recipe('Curry', {food('Riz'): 200}));
      await b.pantry.saveItem(stock('milk', 'Lait', 1000));
      await pair();
      expect(a.pantry.getItems().map((i) => i.id), {'rice', 'milk'});
      expect(b.recipe('r-Curry')!.ingredients.single.convertedAmountG, 200);
    });

    test('an invitation works once', () async {
      final invite = await server.firstInvite();
      await a.join(invite);
      await expectLater(
        b.join(invite),
        throwsA(
          isA<HouseholdException>().having(
            (e) => e.failure,
            'failure',
            HouseholdFailure.invalidInvite,
          ),
        ),
      );
      expect(b.controller.isConnected, isFalse);
    });

    test('two households never see each other', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await a.join(await server.firstInvite());
      await b.join(await server.firstInvite());
      await b.sync();
      expect(b.pantry.getItems(), isEmpty);
      expect(await b.controller.members(), hasLength(1));
    });

    test('an opened packet and the history travel', () async {
      await pair();
      await a.pantry.saveItem(stock('milk', 'Lait', 1000));
      await settle();
      await a.pantry.openItem(
        a.pantry.getItem('milk')!,
        on: DateTime(2026, 12, 24),
        daysAfterOpening: 3,
      );
      await b.pantry.setRemaining(b.pantry.getItem('milk')!, 600);
      await settle();
      for (final phone in [a, b]) {
        final milk = phone.pantry.getItem('milk')!;
        expect(milk.openedOn, DateTime(2026, 12, 24));
        expect(milk.goodUntil, DateTime(2026, 12, 27));
        expect(milk.quantity, 600);
        expect(phone.pantry.getMovements().single.amount, 400);
      }
    });

    test('adding, editing and deleting travel', () async {
      await pair();
      await a.pantry.saveItem(
        stock('rice', 'Riz', 500, expiresOn: DateTime(2027, 3, 1)),
      );
      await a.pantry.saveShoppingItems([_line('eggs')]);
      await a.pantry.savePlanned(_planned('p1', 'r1'));
      await settle();
      expect(b.pantry.getItem('rice')!.expiresOn, DateTime(2027, 3, 1));
      expect(b.pantry.getPlan().single.day, DateTime(2026, 12, 25));

      await b.pantry.saveShoppingItems([
        b.pantry.getShoppingList().single.copyWith(checked: true),
      ]);
      await b.pantry.deleteItem('rice');
      await settle();
      expect(a.pantry.getItems(), isEmpty);
      expect(a.pantry.getShoppingList().single.checked, isTrue);
    });

    test('storage places are shared, with the stock they hold', () async {
      await pair();
      await a.pantry.saveLocation(
        StorageLocationEntity.fromDBO(
          a.pantry.getLocations().first.toDBO(),
        ).copyWith(name: 'Grand frigo'),
      );
      await settle();
      expect(b.pantry.getLocations().first.name, 'Grand frigo');
    });

    test('both phones take from the same packet while offline', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await pair();
      await a.pantry.saveItem(
        a.pantry.getItem('rice')!.copyWith(quantity: 400),
      );
      await b.pantry.saveItem(
        b.pantry.getItem('rice')!.copyWith(quantity: 400),
      );
      await settle();
      expect(a.pantry.getItem('rice')!.quantity, 300);
    });

    test('a wrong clock does not lose a change', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await pair();
      b.clockOffset = const Duration(days: -400);
      await b.pantry.saveItem(
        b.pantry.getItem('rice')!.copyWith(name: 'Riz complet'),
      );
      await settle();
      expect(a.pantry.getItem('rice')!.name, 'Riz complet');
    });

    test('a lost answer does not count a meal twice', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await pair();
      await a.pantry.saveItem(
        a.pantry.getItem('rice')!.copyWith(quantity: 400),
      );
      a.network.loseNextSyncAnswer = true;
      await a.controller.syncNow();
      expect(a.controller.failure!.failure, HouseholdFailure.offline);

      // The other phone builds on it before the first one hears back.
      await b.sync();
      expect(b.pantry.getItem('rice')!.quantity, 400);
      await b.pantry.saveItem(
        b.pantry.getItem('rice')!.copyWith(quantity: 350),
      );
      await b.sync();
      await a.pantry.saveItem(
        a.pantry.getItem('rice')!.copyWith(quantity: 300),
      );
      await settle();
      expect(a.pantry.getItem('rice')!.quantity, 250);
    });

    test('a change made during the request is kept', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await pair();
      await a.pantry.saveItem(
        a.pantry.getItem('rice')!.copyWith(quantity: 400),
      );
      a.network.beforeSync = () =>
          a.pantry.saveItem(a.pantry.getItem('rice')!.copyWith(quantity: 100));
      await settle();
      expect(b.pantry.getItem('rice')!.quantity, 100);
    });

    test('offline work is sent when the network is back', () async {
      await pair();
      a.network.online = false;
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await a.controller.syncNow();
      expect(a.controller.failure!.failure, HouseholdFailure.offline);
      a.network.online = true;
      await settle();
      expect(b.pantry.getItem('rice'), isNotNull);
    });

    test('a recipe and its photo are shared, edited and deleted', () async {
      await pair();
      Future<void> takePhoto(TestPhone phone, int seed) => File(
        '${phone.directory.path}/r-Tarte.webp',
      ).writeAsBytes(photoBytes(seed));
      List<int> photoOf(TestPhone phone) => File(
        '${phone.directory.path}/'
        '${phone.recipe('r-Tarte')!.imagePath!.split('/').last}',
      ).readAsBytesSync();

      await takePhoto(a, 3);
      final tart = recipe('Tarte', {food('Pommes'): 600}).copyWith(
        imagePath: UserImageStorage.relativePathFor(
          UserImageKind.recipe,
          'r-Tarte',
        ),
      );
      await a.saveRecipe(tart);
      await settle();
      expect(photoOf(b), photoBytes(3));

      await takePhoto(a, 7);
      await a.saveRecipe(tart.copyWith(name: 'Tarte fine'));
      await settle();
      expect(b.recipe('r-Tarte')!.name, 'Tarte fine');
      expect(photoOf(b), photoBytes(7));
      expect(photoOf(a), photoBytes(7));

      await b.recipes.deleteRecipe('r-Tarte');
      await settle();
      expect(a.recipe('r-Tarte'), isNull);
    });

    test('the same recipe on both phones is not doubled', () async {
      final ingredients = {food('Riz'): 200.0};
      await a.saveRecipe(recipe('Curry', ingredients, id: 'on-a'));
      await b.saveRecipe(recipe('Curry', ingredients, id: 'on-b'));
      await b.pantry.savePlanned(_planned('p1', 'on-b'));
      await b.pantry.saveShoppingItems([_line('eggs', recipeId: 'x,on-b')]);
      await pair();
      expect(a.pantry.getShoppingList().single.recipeId, 'x,on-a');
      expect(b.recipes.getAllRecipes().single.id, 'on-a');
      expect(a.pantry.getPlan().single.recipeId, 'on-a');
    });

    test('many rows vanishing at once ask before spreading', () async {
      await pair();
      for (var i = 0; i < 6; i++) {
        await a.saveRecipe(recipe('R$i', {food('Riz'): 100}));
      }
      await settle();
      for (var i = 0; i < 6; i++) {
        await b.recipes.deleteRecipe('r-R$i');
      }
      await b.controller.syncNow();
      expect(b.controller.massDeletion!.count, 6);
      await a.sync();
      expect(a.recipes.getAllRecipes(), hasLength(6));

      await b.controller.undoMassDeletion();
      expect(b.recipes.getAllRecipes(), hasLength(6));

      for (var i = 0; i < 6; i++) {
        await b.recipes.deleteRecipe('r-R$i');
      }
      await b.controller.syncNow();
      await b.controller.confirmMassDeletion();
      await settle();
      expect(a.recipes.getAllRecipes(), isEmpty);
    });

    test('more rows than one page', () async {
      await a.pantry.saveItems([
        for (var i = 0; i < 450; i++) stock('i$i', 'Article $i', i + 1),
      ]);
      await pair();
      expect(b.pantry.getItems(), hasLength(450));
    });

    test('fields from a newer app version survive an edit', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await a.join(await server.firstInvite());
      // What a newer version would have sent.
      final account = a.state.account!;
      final api = HouseholdApi(client: server.newClient());
      final row = a.state.row('pantry_item', 'rice')!;
      await api.sync(
        account,
        since: 0,
        changes: [
          OutgoingChange(
            kind: 'pantry_item',
            id: 'rice',
            data: {...row.data!, 'colour': 'blue'},
            baseRev: row.rev,
            write: 'w-newer',
          ),
          const OutgoingChange(
            kind: 'pantry_item',
            id: 'odd',
            data: {'shape': 'unknown'},
            baseRev: 0,
            write: 'w-odd',
          ),
          const OutgoingChange(
            kind: 'wine_cellar',
            id: 'x',
            data: {'a': 1},
            baseRev: 0,
            write: 'w-kind',
          ),
        ],
      );
      await a.sync();
      expect(await a.engine.hasLocalChanges(), isFalse);
      await a.pantry.saveItem(
        a.pantry.getItem('rice')!.copyWith(quantity: 100),
      );
      await a.sync();
      final all = await api.sync(account, since: 0, changes: const []);
      final rice = all.rows.singleWhere((r) => r.id == 'rice').data!;
      expect(rice['colour'], 'blue');
      expect(rice['quantity'], 100);
      expect(all.rows.singleWhere((r) => r.id == 'odd').data, isNotNull);
    });

    test('leaving keeps the data, removing an account stops it', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await pair();
      final other = (await a.controller.members()).firstWhere((m) => !m.isMe);
      await a.controller.removeMember(other.id);
      await b.controller.syncNow();
      expect(b.controller.failure!.failure, HouseholdFailure.revoked);
      expect(b.pantry.getItem('rice'), isNotNull);

      await a.controller.leave();
      expect(a.controller.isConnected, isFalse);
      expect(a.pantry.getItem('rice'), isNotNull);
    });

    group('importing a backup while sharing', () {
      Future<PantryBackupData> backup(TestPhone phone) async {
        final archive = Archive();
        await PantryBackup(
          openRepository: () async => phone.pantry,
        ).addTo(archive);
        final file = archive.findFile(PantryBackup.fileName)!;
        return PantryBackup.parse(utf8.decode(file.content as List<int>))!;
      }

      Future<void> import(
        TestPhone phone,
        PantryBackupData data, [
        Future<void> Function()? recipes,
      ]) => HouseholdSyncModule.importInto(
        phone.controller,
        phone.recipeSource,
        () async {
          await recipes?.call();
          await PantryBackup(
            openRepository: () async => phone.pantry,
          ).restore(data);
        },
      );

      test('an old one brings nothing eaten back', () async {
        await a.pantry.saveItem(stock('rice', 'Riz', 500));
        await a.pantry.saveItem(stock('milk', 'Lait', 1000));
        final old = await backup(a);
        await a.join(await server.firstInvite());
        await a.pantry.deleteItem('rice');
        await a.pantry.saveItem(
          a.pantry.getItem('milk')!.copyWith(quantity: 200),
        );
        await a.sync();

        // On the phone it came from, and on a new phone that never had
        // the deleted row.
        await b.join(await a.controller.invite());
        for (final phone in [a, b]) {
          await import(phone, old);
          await settle();
          expect(a.pantry.getItem('rice'), isNull);
          expect(a.pantry.getItem('milk')!.quantity, 200);
        }
      });

      test('food only the backup knows is shared', () async {
        await b.pantry.saveItem(stock('jam', 'Confiture', 1));
        final other = await backup(b);
        await b.pantry.deleteItem('jam');
        await pair();
        await import(a, other);
        await settle();
        expect(b.pantry.getItem('jam'), isNull, reason: 'deleted here since');
        await import(
          a,
          PantryBackupData(
            const [],
            [stock('honey', 'Miel', 1).toDBO()],
            const [],
            const [],
          ),
        );
        await settle();
        expect(b.pantry.getItem('honey'), isNotNull);
      });

      test('recipes edited since stay, deleted ones come back', () async {
        final photo = File('${a.directory.path}/r-Tarte.webp');
        await photo.writeAsBytes(photoBytes(3));
        final old = recipe('Tarte', {food('Pommes'): 600}).copyWith(
          imagePath: UserImageStorage.relativePathFor(
            UserImageKind.recipe,
            'r-Tarte',
          ),
        );
        final gone = recipe('Soupe', {food('Eau'): 600});
        await a.saveRecipe(old);
        await a.saveRecipe(gone);
        await pair();
        final empty = await backup(a);
        await photo.writeAsBytes(photoBytes(7));
        await a.saveRecipe(
          old.copyWith(name: 'Tarte fine', updatedAt: DateTime(2026, 6, 1)),
        );
        await b.recipes.deleteRecipe('r-Soupe');
        await settle();
        await settle();

        await import(a, empty, () async {
          await a.saveRecipe(old);
          await a.saveRecipe(gone);
          await photo.writeAsBytes(photoBytes(3));
        });
        await settle();
        expect(b.recipe('r-Tarte')!.name, 'Tarte fine');
        expect(
          File(
            '${b.directory.path}/'
            '${b.recipe('r-Tarte')!.imagePath!.split('/').last}',
          ).readAsBytesSync(),
          photoBytes(7),
        );
        expect(b.recipe('r-Soupe'), isNotNull);
      });

      test('nothing is sent halfway through', () async {
        await pair();
        await HouseholdSyncModule.importInto(
          a.controller,
          a.recipeSource,
          () async {
            await a.pantry.saveItem(stock('rice', 'Riz', 500));
            await a.controller.syncNow();
            await b.sync();
            expect(b.pantry.getItem('rice'), isNull);
          },
        );
        await settle();
        expect(b.pantry.getItem('rice'), isNotNull);
      });
    });

    test('restarting the app changes nothing', () async {
      await a.pantry.saveItem(stock('rice', 'Riz', 500));
      await a.saveRecipe(recipe('Curry', {food('Riz'): 200}));
      await pair();
      // What Hive reads back from disk is cut to the millisecond.
      final saved = jsonEncode(a.itemBox.get('rice')!.toJson());
      await a.itemBox.put(
        'rice',
        PantryItemEntity.fromDBO(a.itemBox.get('rice')!).toDBO(),
      );
      expect(jsonEncode(a.itemBox.get('rice')!.toJson()), saved);
      expect(await a.engine.hasLocalChanges(), isFalse);
    });

    test('random edits on a bad network always end up equal', () async {
      final random = Random(42);
      for (var i = 0; i < 8; i++) {
        await a.pantry.saveItem(stock('i$i', 'Article $i', 1000));
      }
      await pair();
      final eaten = {for (var i = 0; i < 8; i++) 'i$i': 0};
      for (var step = 0; step < 120; step++) {
        final phone = random.nextBool() ? a : b;
        final id = 'i${random.nextInt(8)}';
        switch (random.nextInt(4)) {
          case 0 || 1:
            final item = phone.pantry.getItem(id)!;
            eaten[id] = eaten[id]! + 5;
            await phone.pantry.saveItem(
              item.copyWith(quantity: item.quantity - 5),
            );
          case 2:
            await phone.pantry.saveItem(
              phone.pantry.getItem(id)!.copyWith(name: 'Nom $step'),
            );
          case 3:
            phone.network.loseNextSyncAnswer = random.nextInt(3) == 0;
            await phone.controller.syncNow();
            phone.network.loseNextSyncAnswer = false;
        }
      }
      await settle();
      for (final MapEntry(key: id, value: amount) in eaten.entries) {
        expect(a.pantry.getItem(id)!.quantity, 1000 - amount, reason: id);
      }
    });
  });
}

ShoppingListItemEntity _line(String id, {String? recipeId}) =>
    ShoppingListItemEntity(
      id: id,
      recipeId: recipeId,
      name: id,
      snapshotMeal: null,
      quantity: null,
      unit: PantryUnit.piece,
      checked: false,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

PlannedMealEntity _planned(String id, String recipeId) => PlannedMealEntity(
  id: id,
  recipeId: recipeId,
  recipeName: 'Curry',
  day: DateTime(2026, 12, 25),
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);
