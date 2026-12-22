import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/fork/apply_french_overlay.dart';

void main() {
  const english = {'greeting': 'Hello', 'farewell': 'Bye'};
  const overlay = {
    'greeting': {'en': 'Hello', 'replaces': null, 'fr': 'Bonjour'},
    'farewell': {'en': 'Bye', 'replaces': 'Aurevoir', 'fr': 'Au revoir'},
  };

  OverlayResult apply(
    Map<String, dynamic> french, {
    Map<String, dynamic> source = english,
  }) => applyFrenchOverlay(english: source, french: french, overlay: overlay);

  test('fills a missing text and corrects a faulty one', () {
    final result = apply({'farewell': 'Aurevoir'});

    expect(result.french, {'farewell': 'Au revoir', 'greeting': 'Bonjour'});
    expect(result.skipped, isEmpty);
  });

  test('changes nothing the second time', () {
    final result = apply(apply({'farewell': 'Aurevoir'}).french);

    expect(result.applied, isEmpty);
    expect(result.inPlace, 2);
  });

  test('keeps a translation upstream has written since', () {
    final result = apply({'greeting': 'Salut', 'farewell': 'À bientôt'});

    expect(result.french, {'greeting': 'Salut', 'farewell': 'À bientôt'});
    expect(result.skipped.keys, ['greeting', 'farewell']);
  });

  test('skips an entry whose English source changed or is gone', () {
    final result = apply({}, source: {'greeting': 'Hello there'});

    expect(result.french, isEmpty);
    expect(result.skipped.keys, ['greeting', 'farewell']);
  });

  test('the shipped overlay keeps every placeholder of its source', () {
    final shipped =
        jsonDecode(File(overlayPath).readAsStringSync())
            as Map<String, dynamic>;
    Set<String?> placeholders(String text) => RegExp(
      r'\{(\w+)[,}]',
    ).allMatches(text).map((match) => match.group(1)).toSet();

    expect(shipped, isNotEmpty);
    for (final MapEntry(:key, :value) in shipped.entries) {
      expect(
        placeholders(value['fr'] as String),
        placeholders(value['en'] as String),
        reason: key,
      );
    }
  });
}
