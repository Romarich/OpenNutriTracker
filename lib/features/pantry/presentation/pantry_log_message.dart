import 'package:flutter/widgets.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

/// [message], shown after logging food, plus what that took off the stock.
String withStockChange(BuildContext context, String message) {
  final rows = PantryDiaryLink.instance.takeNews();
  if (rows.isEmpty) return message;
  final s = PantryStrings.of(context);
  return [
    message,
    for (final row in rows.take(3))
      row.quantity > 0
          ? s.takenLeft(row.name, s.amount(row.quantity, row.unit))
          : s.takenEmpty(row.name),
    if (rows.length > 3) s.takenMore(rows.length - 3),
  ].join('\n');
}
