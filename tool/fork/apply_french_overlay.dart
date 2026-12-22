// Applies the fork's own French texts on top of upstream's intl_fr.arb.
//
// intl_fr.arb belongs to Weblate and is replaced by upstream's version at
// every sync. The fork's additions and corrections therefore live in
// french_overlay.json and are written back by this script. An entry gives way
// to upstream on its own: it is skipped, and reported, when upstream has
// translated the key itself, changed the translation the fork corrects, or
// reworded the English source.
//
// Run from the repository root:
//        dart run tool/fork/apply_french_overlay.dart           apply
//        dart run tool/fork/apply_french_overlay.dart --check   report only,
//                                                exit 1 if anything is pending
import 'dart:convert';
import 'dart:io';

const overlayPath = 'tool/fork/french_overlay.json';
const _templatePath = 'lib/l10n/intl_en.arb';
const _frenchPath = 'lib/l10n/intl_fr.arb';

void main(List<String> args) {
  if (!File(_templatePath).existsSync()) {
    stderr.writeln('Run from the repository root.');
    exit(2);
  }
  Map<String, dynamic> read(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  final result = applyFrenchOverlay(
    english: read(_templatePath),
    french: read(_frenchPath),
    overlay: read(overlayPath),
  );
  final check = args.contains('--check');

  stdout.writeln(
    '${check ? 'Pending' : 'Applied'}: ${result.applied.length}, '
    'already in place: ${result.inPlace}',
  );
  for (final MapEntry(:key, :value) in result.skipped.entries) {
    stdout.writeln('Skipped $key: $value');
  }
  if (check) exit(result.applied.isEmpty ? 0 : 1);
  if (result.applied.isNotEmpty) {
    File(_frenchPath).writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(result.french)}\n',
    );
  }
}

class OverlayResult {
  final Map<String, dynamic> french;
  final List<String> applied = [];
  final Map<String, String> skipped = {};
  int inPlace = 0;

  OverlayResult(this.french);
}

/// Each overlay entry holds `en` (the source it translates), `replaces` (the
/// upstream translation it corrects, or null for a missing one) and `fr`.
OverlayResult applyFrenchOverlay({
  required Map<String, dynamic> english,
  required Map<String, dynamic> french,
  required Map<String, dynamic> overlay,
}) {
  final result = OverlayResult(Map.of(french));
  for (final MapEntry(:key, :value) in overlay.entries) {
    final entry = value as Map<String, dynamic>;
    final source = english[key];
    final current = french[key];
    if (source == null) {
      result.skipped[key] = 'not in this version of the app';
    } else if (source != entry['en']) {
      result.skipped[key] = 'the English source changed, review the entry';
    } else if (current == entry['fr']) {
      result.inPlace++;
    } else if (current == entry['replaces'] || current == source) {
      result.french[key] = entry['fr'];
      result.applied.add(key);
    } else {
      result.skipped[key] = 'upstream has its own translation, keeping it';
    }
  }
  return result;
}
