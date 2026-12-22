import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/domain/row_merge.dart';

void main() {
  const stock = MergePolicy(
    groups: [
      {'quantity', 'unit'},
    ],
    addsUpQuantities: true,
  );
  const recipe = MergePolicy(
    groups: [
      {'ingredients', 'totalWeightG'},
    ],
    editBeatsDelete: true,
  );

  RowData row(double quantity, {int at = 0, String name = 'Riz'}) => {
    'name': name,
    'quantity': quantity,
    'unit': 'g',
    'updatedAt': DateTime.utc(2026, 1, 1, at).toIso8601String(),
  };

  group('stock', () {
    test('what both phones took off is added up', () {
      final merged = stock.merge(row(500), row(400, at: 1), row(300, at: 2));
      expect(merged!['quantity'], 200);
    });

    test('the same amount taken on both phones counts twice', () {
      final merged = stock.merge(row(500), row(400, at: 1), row(400, at: 2));
      expect(merged!['quantity'], 300);
    });

    test('nothing left means the row is gone', () {
      expect(stock.merge(row(500), row(200), row(300)), isNull);
      expect(stock.merge(row(500), row(100), row(100)), isNull);
    });

    test('edits to different fields are both kept', () {
      final merged = stock.merge(
        row(500),
        row(500, at: 1, name: 'Riz basmati'),
        row(300, at: 2),
      );
      expect(merged!['name'], 'Riz basmati');
      expect(merged['quantity'], 300);
    });

    test('on the same field the last edit wins', () {
      final merged = stock.merge(
        row(500),
        row(500, at: 3, name: 'A'),
        row(500, at: 2, name: 'B'),
      );
      expect(merged!['name'], 'A');
    });

    test('a changed unit is not added up', () {
      final merged = stock.merge(row(500), row(400, at: 1), {
        ...row(2, at: 2),
        'unit': 'piece',
      });
      expect(merged!['quantity'], 2);
      expect(merged['unit'], 'piece');
    });

    test('finished on one phone, used on the other: gone', () {
      expect(stock.merge(row(500), null, row(400)), isNull);
      expect(stock.merge(row(500), row(400), null), isNull);
    });

    test('finished on one phone, topped up on the other: the top-up stays', () {
      expect(stock.merge(row(100), null, row(1100))!['quantity'], 1000);
    });
  });

  test('a recipe edited on one phone survives a deletion on the other', () {
    final base = {'name': 'Soupe', 'totalWeightG': 1, 'ingredients': []};
    final edited = {...base, 'name': 'Soupe de Noël'};
    expect(recipe.merge(base, null, edited), edited);
    expect(recipe.merge(base, null, base), isNull);
  });

  test('grouped fields come from the same phone', () {
    final base = {
      'ingredients': ['a'],
      'totalWeightG': 1,
      'updatedAt': '2026-01-01',
    };
    final merged = recipe.merge(
      base,
      {...base, 'totalWeightG': 5, 'updatedAt': '2026-01-02'},
      {
        ...base,
        'ingredients': ['b'],
        'updatedAt': '2026-01-03',
      },
    );
    expect(merged!['ingredients'], ['b']);
    expect(merged['totalWeightG'], 1);
  });

  test('a missing field equals null, and updatedAt alone is no change', () {
    expect(sameRow({'a': 1, 'b': null}, {'a': 1.0, 'updatedAt': 'x'}), isTrue);
    expect(sameRow({'a': 1}, {'a': 2}), isFalse);
  });

  group('invite', () {
    test('survives the QR code', () {
      final invite = HouseholdInvite(
        server: Uri.parse('http://192.168.1.20:8090'),
        code: 'ABCDEFGH23',
      );
      expect(HouseholdInvite.tryParse('$invite'), invite);
    });

    test('other QR codes are not invitations', () {
      expect(HouseholdInvite.tryParse('5410041040807'), isNull);
      expect(HouseholdInvite.tryParse('https://example.org/?c=A'), isNull);
      expect(HouseholdInvite.tryParse('H4sIAAAA%%'), isNull);
    });

    test('an address can be typed short', () {
      String? parse(String s) => HouseholdInvite.parseServer(s)?.toString();
      expect(parse(' 192.168.1.20 '), 'http://192.168.1.20:8090');
      expect(parse('192.168.1.20:80'), 'http://192.168.1.20');
      expect(parse('https://pi.example.ts.net/'), 'https://pi.example.ts.net');
      expect(parse(''), isNull);
      expect(parse('ftp://pi'), isNull);
    });
  });
}
