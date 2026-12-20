import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/plan_freshness.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

class PlanChoice {
  final DateTime day;
  final IntakeTypeEntity? mealType;
  final double batches;

  const PlanChoice(this.day, this.mealType, this.batches);
}

/// Asks which day (and optionally which meal) to cook [recipeName], and how
/// many batches. With [staleOn], the dialog warns, as the day changes,
/// about stock the recipe needs that will be past its date by then.
Future<PlanChoice?> showPlanDialog(
  BuildContext context,
  String recipeName, {
  DateTime? initialDay,
  List<PantryItemEntity> Function(DateTime day)? staleOn,
}) => showDialog<PlanChoice>(
  context: context,
  builder: (_) => _PlanDialog(
    recipeName: recipeName,
    initialDay: initialDay,
    staleOn: staleOn,
  ),
);

/// The stock [recipe] would use that will be past its date by a day.
List<PantryItemEntity> Function(DateTime day) staleStockFor(
  RecipeEntity recipe,
  Iterable<PantryItemEntity> stock,
) =>
    (day) => const PlanFreshness().expiringFor(recipe, stock, day);

/// Names of [stale] rows, for a warning line.
String staleNames(List<PantryItemEntity> stale) =>
    stale.map((r) => r.name).toSet().join(', ');

/// Warns in a snackbar about [stale] stock, if any.
void showStaleSnack(
  ScaffoldMessengerState messenger,
  PantryStrings s,
  List<PantryItemEntity> stale,
) {
  if (stale.isEmpty) return;
  messenger.showSnackBar(
    SnackBar(content: Text(s.staleSnack(staleNames(stale)))),
  );
}

/// Plans [recipe] from outside the pantry screens (the recipe page): asks
/// for the day, saves it, and confirms with a snackbar.
Future<void> planRecipeFlow(BuildContext context, RecipeEntity recipe) async {
  final s = PantryStrings.of(context);
  final localizations = MaterialLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repository = await PantryModule.repository();
  if (!context.mounted) return;
  final choice = await showPlanDialog(
    context,
    recipe.name,
    staleOn: staleStockFor(recipe, repository.getItems()),
  );
  if (choice == null) return;
  final now = repository.now();
  await repository.savePlanned(
    PlannedMealEntity(
      id: IdGenerator.getUniqueID(),
      recipeId: recipe.id,
      recipeName: recipe.name,
      day: PlannedMealEntity.dateOnly(choice.day),
      mealType: choice.mealType,
      batches: choice.batches,
      createdAt: now,
      updatedAt: now,
    ),
  );
  messenger.showSnackBar(
    SnackBar(
      content: Text(s.planned(localizations.formatMediumDate(choice.day))),
    ),
  );
}

class _PlanDialog extends StatefulWidget {
  final String recipeName;
  final DateTime? initialDay;
  final List<PantryItemEntity> Function(DateTime day)? staleOn;

  const _PlanDialog({required this.recipeName, this.initialDay, this.staleOn});

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  late DateTime _day = PlannedMealEntity.dateOnly(
    widget.initialDay ?? DateTime.now(),
  );
  IntakeTypeEntity? _mealType;
  double _batches = 1;

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final localizations = MaterialLocalizations.of(context);
    final stale = widget.staleOn?.call(_day) ?? const <PantryItemEntity>[];
    return AlertDialog(
      title: Text(s.planTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.recipeName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: Dimens.spacing12),
            Text(s.day, style: Theme.of(context).textTheme.labelLarge),
            Semantics(
              identifier: 'pantry-plan-day',
              child: TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  localizations.formatFullDate(_day),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _pickDay,
              ),
            ),
            if (stale.isNotEmpty) _StaleWarning(stale),
            const SizedBox(height: Dimens.spacing8),
            Text(s.mealType, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Dimens.spacing8),
            Wrap(
              spacing: Dimens.spacing8,
              runSpacing: Dimens.spacing4,
              children: [
                Semantics(
                  identifier: 'pantry-plan-type-any',
                  child: ChoiceChip(
                    label: Text(s.anyMeal),
                    selected: _mealType == null,
                    onSelected: (_) => setState(() => _mealType = null),
                  ),
                ),
                for (final t in IntakeTypeEntity.values)
                  Semantics(
                    identifier: 'pantry-plan-type-${t.name}',
                    child: ChoiceChip(
                      label: Text(s.intakeLabel(t)),
                      selected: _mealType == t,
                      onSelected: (_) => setState(() => _mealType = t),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Dimens.spacing16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.batchesLabel(_batches),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Semantics(
                  identifier: 'pantry-plan-batches-minus',
                  child: IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: _batches > 0.5
                        ? () => setState(() => _batches -= 0.5)
                        : null,
                  ),
                ),
                Semantics(
                  identifier: 'pantry-plan-batches-plus',
                  child: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => setState(() => _batches += 0.5),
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
          identifier: 'pantry-plan-confirm',
          child: FilledButton(
            onPressed: () => Navigator.of(
              context,
            ).pop(PlanChoice(_day, _mealType, _batches)),
            child: Text(s.plan),
          ),
        ),
      ],
    );
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _day = picked);
  }
}

/// Lists stock that will be past its date on the chosen day.
class _StaleWarning extends StatelessWidget {
  final List<PantryItemEntity> stale;

  const _StaleWarning(this.stale);

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final localizations = MaterialLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(color: scheme.onErrorContainer);
    return Semantics(
      identifier: 'pantry-plan-stale',
      child: Container(
        margin: const EdgeInsets.only(bottom: Dimens.spacing8),
        padding: const EdgeInsets.all(Dimens.spacing8),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(Dimens.spacing8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
            const SizedBox(width: Dimens.spacing8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.staleHeader,
                    style: style.copyWith(fontWeight: FontWeight.w600),
                  ),
                  for (final row in stale)
                    Text(
                      s.staleRow(
                        row.name,
                        localizations.formatShortDate(row.expiresOn!),
                      ),
                      style: style,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
