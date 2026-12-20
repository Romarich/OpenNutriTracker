import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/plan_dialog.dart';

import '../../unit_test/pantry/pantry_fixtures.dart';

void main() {
  testWidgets('plan dialog warns about stock past its date by the day', (
    tester,
  ) async {
    final curry = recipe('Curry', {food('Lait de coco'): 400}, id: 'curry');
    final rows = [
      stock(
        'coco',
        'Lait de coco',
        400,
        expiresOn: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPlanDialog(
              context,
              curry.name,
              staleOn: staleStockFor(curry, rows),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Lait de coco ('), findsOneWidget);
  });

  testWidgets('no warning when the stock is still good', (tester) async {
    final curry = recipe('Curry', {food('Lait de coco'): 400}, id: 'curry');
    final rows = [
      stock(
        'coco',
        'Lait de coco',
        400,
        expiresOn: DateTime.now().add(const Duration(days: 3)),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPlanDialog(
              context,
              curry.name,
              staleOn: staleStockFor(curry, rows),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Lait de coco ('), findsNothing);
  });
}
