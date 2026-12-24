import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

/// The meal type the clock suggests, as the add-food sheet does.
IntakeTypeEntity suggestedIntakeType(DateTime now) {
  final h = now.hour;
  if (h < 10) return IntakeTypeEntity.breakfast;
  if (h < 15) return IntakeTypeEntity.lunch;
  if (h < 18) return IntakeTypeEntity.snack;
  return IntakeTypeEntity.dinner;
}

class EatChoice {
  final double amount;
  final IntakeTypeEntity type;

  const EatChoice(this.amount, this.type);
}

/// Asks how much of [item] was eaten and for which meal.
Future<EatChoice?> showEatDialog(
  BuildContext context,
  PantryItemEntity item, {
  IntakeTypeEntity? initialType,
}) => showDialog<EatChoice>(
  context: context,
  builder: (_) => _EatDialog(item: item, initialType: initialType),
);

/// Asks how much of [item] to take out without logging it.
Future<double?> showTakeOutDialog(
  BuildContext context,
  PantryItemEntity item,
) async {
  final choice = await showDialog<EatChoice>(
    context: context,
    builder: (_) => _EatDialog(item: item, logs: false),
  );
  return choice?.amount;
}

class _EatDialog extends StatefulWidget {
  final PantryItemEntity item;

  final IntakeTypeEntity? initialType;

  /// Whether what is taken goes to the diary, which needs a meal.
  final bool logs;

  const _EatDialog({required this.item, this.initialType, this.logs = true});

  @override
  State<_EatDialog> createState() => _EatDialogState();
}

class _EatDialogState extends State<_EatDialog> {
  late final TextEditingController _amount;
  late final double _initial;
  late IntakeTypeEntity _type =
      widget.initialType ?? suggestedIntakeType(DateTime.now());

  @override
  void initState() {
    super.initState();
    final unit = widget.item.unit;
    final quantity = widget.item.quantity;
    final initial = unit.isMass
        ? (quantity < 100 ? quantity : 100.0)
        : (quantity < 1 ? quantity : 1.0);
    _initial = initial;
    _amount = TextEditingController(text: _format(initial));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  static String _format(double v) =>
      v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);

  /// The amount typed, read as the exact proposed amount when left as
  /// shown (the field rounds to one decimal), and capped at the stock when
  /// it is over by no more than that rounding.
  double? get _value {
    final quantity = widget.item.quantity;
    if (_amount.text == _format(_initial)) return _initial;
    final v = parseAmount(_amount.text);
    if (v == null || v <= 0 || v > quantity + 0.05) return null;
    return v > quantity ? quantity : v;
  }

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return AlertDialog(
      title: Text(widget.logs ? s.eatTitle : s.takeOut),
      content: Column(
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
            identifier: 'pantry-eat-amount',
            child: TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.quantity,
                suffixText: s.unitLabel(widget.item.unit),
                helperText: s.amount(widget.item.quantity, widget.item.unit),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (widget.logs) ...[
            const SizedBox(height: Dimens.spacing16),
            Text(s.mealType, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Dimens.spacing8),
            Wrap(
              spacing: Dimens.spacing8,
              runSpacing: Dimens.spacing4,
              children: [
                for (final t in IntakeTypeEntity.values)
                  Semantics(
                    identifier: 'pantry-eat-type-${t.name}',
                    child: ChoiceChip(
                      label: Text(s.intakeLabel(t)),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: Dimens.spacing12),
            Text(s.takeOutHint, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        Semantics(
          identifier: 'pantry-eat-confirm',
          child: FilledButton(
            onPressed: _value == null
                ? null
                : () => Navigator.of(context).pop(EatChoice(_value!, _type)),
            child: Text(s.save),
          ),
        ),
      ],
    );
  }
}

class CookChoice {
  /// Portions to put away as a prepared dish, or null for none.
  final int? keepPortions;

  const CookChoice(this.keepPortions);
}

/// Confirms cooking a recipe, and whether to keep the dish for later.
Future<CookChoice?> showCookDialog(BuildContext context, RecipeMatch match) =>
    showDialog<CookChoice>(
      context: context,
      builder: (_) => _CookDialog(match: match),
    );

class _CookDialog extends StatefulWidget {
  final RecipeMatch match;

  const _CookDialog({required this.match});

  @override
  State<_CookDialog> createState() => _CookDialogState();
}

class _CookDialogState extends State<_CookDialog> {
  bool _keep = true;
  late int _portions = widget.match.recipe.servingsCount ?? 2;

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return AlertDialog(
      title: Text(s.cookTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.cookExplain),
          const SizedBox(height: Dimens.spacing12),
          Semantics(
            identifier: 'pantry-cook-keep',
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.keepLeftovers),
              value: _keep,
              onChanged: (v) => setState(() => _keep = v),
            ),
          ),
          if (_keep)
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.portions,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Semantics(
                  identifier: 'pantry-cook-portions-minus',
                  child: IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: _portions > 1
                        ? () => setState(() => _portions--)
                        : null,
                  ),
                ),
                Text('$_portions'),
                Semantics(
                  identifier: 'pantry-cook-portions-plus',
                  child: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => setState(() => _portions++),
                  ),
                ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        Semantics(
          identifier: 'pantry-cook-confirm',
          child: FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(CookChoice(_keep ? _portions : null)),
            child: Text(s.cook),
          ),
        ),
      ],
    );
  }
}

/// Lists the saved recipes to pick one.
Future<RecipeEntity?> showRecipePicker(
  BuildContext context,
  List<RecipeEntity> recipes,
) {
  final s = PantryStrings.of(context);
  final sorted = [...recipes]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return showModalBottomSheet<RecipeEntity>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                s.pickRecipe,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            if (sorted.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Dimens.spacing24),
                child: Text(s.noRecipes),
              )
            else
              Flexible(
                child: Semantics(
                  identifier: 'pantry-recipe-picker-list',
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: sorted.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(
                        sorted[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(ctx).pop(sorted[i]),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
