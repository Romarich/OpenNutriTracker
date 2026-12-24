import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

class OpenChoice {
  final DateTime on;

  /// Null when the user doesn't know: it is then opened with no limit.
  final int? daysAfterOpening;

  /// How much of the row was opened, null for all of it.
  final double? quantity;

  const OpenChoice(this.on, this.daysAfterOpening, this.quantity);
}

/// Asks when [item] was opened and how long it keeps from then on.
Future<OpenChoice?> showOpenDialog(
  BuildContext context,
  PantryItemEntity item,
) => showDialog<OpenChoice>(
  context: context,
  builder: (_) => _OpenDialog(item: item),
);

/// The part of [item] that opening one packet concerns, or null when it is
/// a single packet as far as the app can tell.
double? openedPart(PantryItemEntity item) {
  final part = item.unit == PantryUnit.piece ? 1.0 : item.packQuantity;
  return part != null && part < item.quantity ? part : null;
}

/// Whole days, from 0 to a year; null for anything else.
int? parseDays(String text) {
  final days = int.tryParse(text.trim());
  return days != null && days >= 0 && days <= 365 ? days : null;
}

class _OpenDialog extends StatefulWidget {
  final PantryItemEntity item;

  const _OpenDialog({required this.item});

  @override
  State<_OpenDialog> createState() => _OpenDialogState();
}

class _OpenDialogState extends State<_OpenDialog> {
  late DateTime _on = widget.item.openedOn ?? DateTime.now();
  late final _part = openedPart(widget.item);
  late final _days = TextEditingController(
    text: widget.item.daysAfterOpening?.toString() ?? '',
  );
  late final _quantity = TextEditingController(
    text: _part == null ? '' : formatAmount(_part),
  );

  @override
  void dispose() {
    _days.dispose();
    _quantity.dispose();
    super.dispose();
  }

  bool get _daysValid =>
      _days.text.trim().isEmpty || parseDays(_days.text) != null;

  /// The opened quantity, null when the field isn't shown or not usable.
  double? get _opened {
    final v = parseAmount(_quantity.text);
    return v != null && v > 0 && v <= widget.item.quantity + 0.05 ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final valid = _daysValid && (_part == null || _opened != null);
    return AlertDialog(
      title: Text(
        widget.item.name.isEmpty ? s.openTitle : widget.item.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.openedOnLabel,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Semantics(
              identifier: 'pantry-open-date',
              child: TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  MaterialLocalizations.of(context).formatMediumDate(_on),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: () async {
                  final picked = await pickOpenedDate(context, _on);
                  if (picked != null) setState(() => _on = picked);
                },
              ),
            ),
            const SizedBox(height: Dimens.spacing12),
            Semantics(
              identifier: 'pantry-open-days',
              child: DaysAfterOpeningField(
                controller: _days,
                onChanged: () => setState(() {}),
              ),
            ),
            if (_part != null) ...[
              const SizedBox(height: Dimens.spacing12),
              Semantics(
                identifier: 'pantry-open-quantity',
                child: TextField(
                  controller: _quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: s.openedQuantity,
                    suffixText: s.unitLabel(widget.item.unit),
                    helperText: s.openedQuantityHint,
                    helperMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        Semantics(
          identifier: 'pantry-open-confirm',
          child: FilledButton(
            onPressed: valid
                ? () => Navigator.of(
                    context,
                  ).pop(OpenChoice(_on, parseDays(_days.text), _opened))
                : null,
            child: Text(s.save),
          ),
        ),
      ],
    );
  }
}

/// The days a food keeps once opened; empty when not known.
class DaysAfterOpeningField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onChanged;

  const DaysAfterOpeningField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: s.daysAfterOpening,
        helperText: s.daysAfterOpeningHint,
        helperMaxLines: 3,
      ),
      onChanged: (_) => onChanged(),
    );
  }
}

Future<DateTime?> pickOpenedDate(BuildContext context, DateTime initial) {
  final now = DateTime.now();
  final yearAgo = DateTime(now.year - 1, now.month, now.day);
  return showDatePicker(
    context: context,
    initialDate: initial.isAfter(now) ? now : initial,
    firstDate: initial.isBefore(yearAgo) ? initial : yearAgo,
    lastDate: now,
  );
}

/// Asks what is really left of [item]. Returns the quantity, 0 for none.
Future<double?> showRemainingDialog(
  BuildContext context,
  PantryItemEntity item,
) => showDialog<double>(
  context: context,
  builder: (_) => _RemainingDialog(item: item),
);

class _RemainingDialog extends StatefulWidget {
  final PantryItemEntity item;

  const _RemainingDialog({required this.item});

  @override
  State<_RemainingDialog> createState() => _RemainingDialogState();
}

class _RemainingDialogState extends State<_RemainingDialog> {
  late double _value = widget.item.quantity;
  late final _text = TextEditingController(text: formatAmount(_value));

  double get _full => widget.item.fullQuantity ?? widget.item.quantity;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(double value) => setState(() {
    _value = value;
    _text.text = formatAmount(value);
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final typed = parseAmount(_text.text);
    return AlertDialog(
      title: Text(s.fixRemaining),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: Dimens.spacing12),
            Semantics(
              identifier: 'pantry-remaining-amount',
              child: TextField(
                controller: _text,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.quantity,
                  suffixText: s.unitLabel(widget.item.unit),
                ),
                onChanged: (text) =>
                    setState(() => _value = parseAmount(text) ?? _value),
              ),
            ),
            const SizedBox(height: Dimens.spacing12),
            Wrap(
              spacing: Dimens.spacing8,
              runSpacing: Dimens.spacing4,
              children: [
                for (final (label, part) in [
                  (s.empty, 0.0),
                  ('¼', 0.25),
                  ('½', 0.5),
                  ('¾', 0.75),
                  (s.full, 1.0),
                ])
                  Semantics(
                    identifier: 'pantry-remaining-${(part * 100).round()}',
                    child: ActionChip(
                      label: Text(label),
                      onPressed: () => _set(_full * part),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        Semantics(
          identifier: 'pantry-remaining-confirm',
          child: FilledButton(
            onPressed: typed == null || typed < 0
                ? null
                : () => Navigator.of(context).pop(_value),
            child: Text(s.save),
          ),
        ),
      ],
    );
  }
}
