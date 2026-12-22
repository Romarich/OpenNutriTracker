import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_sync_screen.dart';
import 'package:opennutritracker/hive_registrar.g.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../unit_test/household_sync/test_phone.dart';
import '../../unit_test/household_sync/test_server.dart';
import '../../unit_test/pantry/pantry_fixtures.dart';

void main() {
  late FakeServer server;
  late TestPhone phone;

  setUpAll(() {
    if (!Hive.isAdapterRegistered(150)) Hive.registerAdapters();
  });
  setUp(() async {
    server = FakeServer();
    phone = await TestPhone.create(server.newClient(), inMemory: true);
  });
  tearDown(() async {
    HouseholdSyncModule.overrideForTest(null);
    await phone.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    // Here, not in setUp: a future made outside the test's fake clock never
    // completes inside it.
    HouseholdSyncModule.overrideForTest(phone.controller);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('fr'),
        supportedLocales: [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HouseholdSyncScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(find.widgetWithText(TextField, label), text);
    await tester.pump();
  }

  Future<void> joinByHand(WidgetTester tester, String code) async {
    await type(tester, 'Ton prénom', 'Alex');
    await tester.tap(find.text('Saisir l’invitation à la main'));
    await tester.pumpAndSettle();
    await type(tester, 'Adresse du serveur', '127.0.0.1');
    await type(tester, 'Code d’invitation', code);
    await tester.ensureVisible(find.text('Rejoindre'));
    await tester.tap(find.text('Rejoindre'));
    await tester.pumpAndSettle();
  }

  testWidgets('joins with a typed invitation, then invites', (tester) async {
    final invite = await server.firstInvite();
    await open(tester);
    await joinByHand(tester, invite.code);

    expect(find.text('À jour'), findsOneWidget);
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('ce téléphone'), findsOneWidget);

    await tester.tap(find.text('Inviter quelqu’un'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Arrêter le partage'));
    await tester.tap(find.text('Arrêter le partage'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Arrêter le partage'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner l’invitation'), findsOneWidget);
  });

  testWidgets('says why an invitation is refused', (tester) async {
    await open(tester);
    await tester.tap(find.text('Scanner l’invitation'));
    await tester.pump();
    expect(find.text('Indique d’abord ton prénom.'), findsOneWidget);

    await joinByHand(tester, 'WRONG');
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.textContaining('n’est plus valable'), findsOneWidget);
    expect(phone.controller.isConnected, isFalse);
  });

  testWidgets('shows a cut network and asks about mass deletions', (
    tester,
  ) async {
    for (var i = 0; i < 6; i++) {
      await phone.saveRecipe(recipe('R$i', {food('Riz'): 100}));
    }
    await phone.join(await server.firstInvite());
    await open(tester);

    phone.network.online = false;
    await tester.tap(find.byTooltip('Synchroniser'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Serveur injoignable'), findsOneWidget);

    phone.network.online = true;
    for (var i = 0; i < 6; i++) {
      await phone.recipes.deleteRecipe('r-R$i');
    }
    await tester.tap(find.byTooltip('Synchroniser'));
    await tester.pumpAndSettle();
    expect(find.textContaining('6 éléments partagés'), findsOneWidget);
    await tester.tap(find.text('Les récupérer'));
    await tester.pumpAndSettle();
    expect(phone.recipes.getAllRecipes(), hasLength(6));
    expect(find.text('À jour'), findsOneWidget);
    // Stops the polling timer before the test ends.
    phone.controller.setForeground(false);
    await tester.pumpAndSettle();
  });
}
