import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_open_dialog.dart';

/// Add or edit one stocked item. Returns the edited item, or null when
/// cancelled.
/// [locations] are the places to choose from, in list order.
Future<PantryItemEntity?> showPantryItemDialog(
  BuildContext context,
  PantryItemEntity item,
  List<StorageLocationEntity> locations,
) => showDialog<PantryItemEntity>(
  context: context,
  builder: (_) => _PantryItemDialog(item: item, locations: locations),
);

class _PantryItemDialog extends StatefulWidget {
  final PantryItemEntity item;
  final List<StorageLocationEntity> locations;

  const _PantryItemDialog({required this.item, required this.locations});

  @override
  State<_PantryItemDialog> createState() => _PantryItemDialogState();
}

class _PantryItemDialogState extends State<_PantryItemDialog> {
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _portionWeight;
  late PantryUnit _unit;
  late String _locationId;
  DateTime? _expiresOn;
  late bool _readyToEat;
  DateTime? _openedOn;
  late final TextEditingController _daysAfterOpening;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item.name);
    _quantity = TextEditingController(text: formatAmount(item.quantity));
    _portionWeight = TextEditingController(
      text: item.portionWeightG == null
          ? ''
          : formatAmount(item.portionWeightG!),
    );
    _unit = item.unit;
    _locationId = item.locationId;
    _expiresOn = item.expiresOn;
    _readyToEat = item.readyToEat;
    _openedOn = item.openedOn;
    _daysAfterOpening = TextEditingController(
      text: item.daysAfterOpening?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _portionWeight.dispose();
    _daysAfterOpening.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      (parseAmount(_quantity.text) ?? 0) > 0 &&
      (_daysAfterOpening.text.trim().isEmpty ||
          parseDays(_daysAfterOpening.text) != null);

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final localizations = MaterialLocalizations.of(context);
    final isPrepared = widget.item.isPrepared;
    return AlertDialog(
      title: Text(
        isPrepared ? s.preparedDish : widget.item.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              identifier: 'pantry-item-name',
              child: TextField(
                controller: _name,
                decoration: InputDecoration(labelText: s.name),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: Dimens.spacing12),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    identifier: 'pantry-item-quantity',
                    child: TextField(
                      controller: _quantity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(labelText: s.quantity),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                const SizedBox(width: Dimens.spacing12),
                Semantics(
                  identifier: 'pantry-item-unit',
                  child: DropdownButton<PantryUnit>(
                    value: _unit,
                    onChanged: (u) => setState(() => _unit = u ?? _unit),
                    items: [
                      for (final u in PantryUnit.values)
                        DropdownMenuItem(value: u, child: Text(s.unitLabel(u))),
                    ],
                  ),
                ),
              ],
            ),
            if (isPrepared) ...[
              const SizedBox(height: Dimens.spacing12),
              Semantics(
                identifier: 'pantry-item-portion-weight',
                child: TextField(
                  controller: _portionWeight,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: s.portionWeight),
                ),
              ),
            ],
            if (!isPrepared)
              Semantics(
                identifier: 'pantry-item-ready-to-eat',
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.readyToEat),
                  subtitle: Text(s.readyToEatHint),
                  value: _readyToEat,
                  onChanged: (v) => setState(() => _readyToEat = v),
                ),
              ),
            const SizedBox(height: Dimens.spacing16),
            Text(s.location, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Dimens.spacing8),
            Wrap(
              spacing: Dimens.spacing8,
              children: [
                for (final l in widget.locations)
                  Semantics(
                    identifier: 'pantry-item-location-${l.id}',
                    child: ChoiceChip(
                      avatar: Icon(locationIcon(l), size: 18),
                      label: Text(s.locationLabel(l)),
                      selected: _locationId == l.id,
                      onSelected: (_) => setState(() => _locationId = l.id),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Dimens.spacing16),
            Text(s.expiry, style: Theme.of(context).textTheme.labelLarge),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    identifier: 'pantry-item-expiry',
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                      ),
                      icon: const Icon(Icons.event_outlined),
                      label: Text(
                        _expiresOn == null
                            ? s.noExpiry
                            : localizations.formatMediumDate(_expiresOn!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: _pickDate,
                    ),
                  ),
                ),
                if (_expiresOn != null)
                  Semantics(
                    identifier: 'pantry-item-expiry-clear',
                    child: IconButton(
                      tooltip: s.noExpiry,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _expiresOn = null),
                    ),
                  ),
              ],
            ),
            if (!isPrepared) ...[
              const SizedBox(height: Dimens.spacing8),
              Semantics(
                identifier: 'pantry-item-days-after-opening',
                child: DaysAfterOpeningField(
                  controller: _daysAfterOpening,
                  onChanged: () => setState(() {}),
                ),
              ),
              const SizedBox(height: Dimens.spacing16),
              Text(
                s.openedOnLabel,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      identifier: 'pantry-item-opened',
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                        ),
                        icon: const Icon(Icons.lock_open_outlined),
                        label: Text(
                          _openedOn == null
                              ? s.notOpened
                              : localizations.formatMediumDate(_openedOn!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () async {
                          final picked = await pickOpenedDate(
                            context,
                            _openedOn ?? DateTime.now(),
                          );
                          if (picked != null) {
                            setState(() => _openedOn = picked);
                          }
                        },
                      ),
                    ),
                  ),
                  if (_openedOn != null)
                    Semantics(
                      identifier: 'pantry-item-opened-clear',
                      child: IconButton(
                        tooltip: s.notOpened,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _openedOn = null),
                      ),
                    ),
                ],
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
          identifier: 'pantry-item-save',
          child: FilledButton(
            onPressed: _valid ? _save : null,
            child: Text(s.save),
          ),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _expiresOn ?? now.add(const Duration(days: 3));
    final yearAgo = now.subtract(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(yearAgo) ? initial : yearAgo,
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _expiresOn = picked);
  }

  void _save() {
    final weight = parseAmount(_portionWeight.text);
    final item = widget.item;
    // Left as shown, the quantity keeps its exact value (the field rounds
    // to one decimal).
    final quantity = _quantity.text == formatAmount(item.quantity)
        ? item.quantity
        : parseAmount(_quantity.text);
    final keptWeight =
        item.portionWeightG != null &&
        _portionWeight.text == formatAmount(item.portionWeightG!);
    Navigator.of(context).pop(
      item.copyWith(
        name: _name.text.trim(),
        quantity: quantity,
        unit: _unit,
        locationId: _locationId,
        expiresOn: _expiresOn,
        clearExpiresOn: _expiresOn == null,
        portionWeightG: keptWeight
            ? item.portionWeightG
            : (weight != null && weight > 0 ? weight : null),
        clearPortionWeight: !keptWeight && (weight == null || weight <= 0),
        readyToEat: _readyToEat,
        openedOn: _openedOn,
        clearOpenedOn: _openedOn == null,
        daysAfterOpening: parseDays(_daysAfterOpening.text),
        clearDaysAfterOpening: _daysAfterOpening.text.trim().isEmpty,
      ),
    );
  }
}
