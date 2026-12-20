import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/planned_meal_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/recipe_match.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_sheets.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/plan_dialog.dart';

/// The Cook tab: the meal plan by day, then every recipe ranked by what is
/// in stock.
class PantryCookTab extends StatelessWidget {
  final PantryState state;

  const PantryCookTab({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final today = PlannedMealEntity.dateOnly(DateTime.now());
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing8,
          Dimens.spacing8,
          Dimens.spacing8,
          0,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                s.planHeader,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ),
            Semantics(
              identifier: 'pantry-plan-add',
              child: TextButton.icon(
                icon: const Icon(Icons.event_available_outlined),
                label: Text(s.plan),
                onPressed: state.recipes.isEmpty
                    ? null
                    : () => _planPicked(context),
              ),
            ),
          ],
        ),
      ),
    ];

    if (state.plan.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Text(s.planEmpty, style: theme.textTheme.bodyMedium),
        ),
      );
    } else {
      DateTime? currentDay;
      for (final meal in state.plan) {
        if (meal.day != currentDay) {
          currentDay = meal.day;
          final diff = currentDay.difference(today).inDays;
          final label = diff < 0
              ? '${s.late} · ${localizations.formatMediumDate(currentDay)}'
              : diff == 0
              ? s.today
              : diff == 1
              ? s.tomorrow
              : localizations.formatFullDate(currentDay);
          children.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Dimens.spacing16,
                Dimens.spacing12,
                Dimens.spacing16,
                Dimens.spacing4,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: diff < 0 ? theme.colorScheme.error : null,
                ),
              ),
            ),
          );
        }
        children.add(
          _PlannedCard(
            meal: meal,
            match: state.planMatches[meal.id],
            stale: state.planWarnings[meal.id] ?? const [],
          ),
        );
      }
      children.add(
        Padding(
          padding: const EdgeInsets.all(Dimens.spacing8),
          child: Semantics(
            identifier: 'pantry-plan-shop',
            child: FilledButton.tonalIcon(
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(s.shopForPlan),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final n = await context.read<PantryCubit>().shopForPlan();
                messenger.showSnackBar(
                  SnackBar(content: Text(s.addedToList(n))),
                );
              },
            ),
          ),
        ),
      );
    }

    children.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing8,
          Dimens.spacing16,
          Dimens.spacing8,
          Dimens.spacing4,
        ),
        child: Text(s.suggestionsHeader, style: theme.textTheme.titleMedium),
      ),
    );
    if (state.matches.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Text(s.emptyCook, style: theme.textTheme.bodyMedium),
        ),
      );
    } else {
      for (final match in state.matches) {
        children.add(_MatchCard(match: match));
      }
    }

    return Semantics(
      identifier: 'pantry-cook-list',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing8,
          0,
          Dimens.spacing8,
          96,
        ),
        children: children,
      ),
    );
  }

  Future<void> _planPicked(BuildContext context) async {
    final cubit = context.read<PantryCubit>();
    final recipe = await showRecipePicker(context, cubit.state.recipes);
    if (recipe == null || !context.mounted) return;
    final choice = await showPlanDialog(
      context,
      recipe.name,
      staleOn: staleStockFor(recipe, cubit.state.items),
    );
    if (choice == null) return;
    await cubit.planRecipe(
      recipe,
      choice.day,
      mealType: choice.mealType,
      batches: choice.batches,
    );
  }
}

List<Widget> _ingredientTiles(BuildContext context, RecipeMatch match) {
  final s = PantryStrings.of(context);
  return [
    for (final ingredient in match.ingredients)
      ListTile(
        dense: true,
        leading: Icon(switch (ingredient.availability) {
          IngredientAvailability.available => Icons.check,
          IngredientAvailability.partial => Icons.timelapse,
          IngredientAvailability.missing => Icons.close,
        }, size: 18),
        title: Text(
          ingredient.ingredient.snapshotMeal.name ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(switch (ingredient.availability) {
          IngredientAvailability.available => s.inStock,
          IngredientAvailability.partial => s.missingAmount(
            s.amount(ingredient.missingG.ceilToDouble(), PantryUnit.g),
          ),
          IngredientAvailability.missing => s.missing,
        }),
        trailing: Text(
          s.amount(ingredient.ingredient.convertedAmountG, PantryUnit.g),
        ),
      ),
  ];
}

Widget _coverage(BuildContext context, RecipeMatch match, {String? prefix}) {
  final s = PantryStrings.of(context);
  final soon = match.soonestExpiryDays != null && match.soonestExpiryDays! <= 2;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        [
          ?prefix,
          s.ingredientsInStock(match.availableCount, match.total),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      if (soon)
        Text(
          s.useSoon,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Colors.orange.shade700),
        ),
      const SizedBox(height: Dimens.spacing4),
      LinearProgressIndicator(value: match.coverage),
    ],
  );
}

class _PlannedCard extends StatelessWidget {
  final PlannedMealEntity meal;
  final RecipeMatch? match;
  final List<PantryItemEntity> stale;

  const _PlannedCard({
    required this.meal,
    required this.match,
    this.stale = const [],
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final match = this.match;
    final prefix = [
      if (meal.mealType != null) s.intakeLabel(meal.mealType!),
      if (meal.batches != 1) s.batchesLabel(meal.batches),
    ].join(' · ');
    return Card(
      child: ExpansionTile(
        leading: stale.isNotEmpty
            ? Icon(
                Icons.warning_amber_rounded,
                color: Theme.of(context).colorScheme.error,
              )
            : Icon(
                match?.canCook == true
                    ? Icons.check_circle
                    : Icons.event_note_outlined,
                color: match?.canCook == true
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
        title: Text(
          meal.recipeName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: match == null
            ? Text(s.recipeDeleted)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _coverage(
                    context,
                    match,
                    prefix: prefix.isEmpty ? null : prefix,
                  ),
                  if (stale.isNotEmpty)
                    Semantics(
                      identifier: 'pantry-plan-card-stale',
                      child: Text(
                        s.staleSnack(staleNames(stale)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
        children: [
          if (match != null) ..._ingredientTiles(context, match),
          Padding(
            padding: const EdgeInsets.all(Dimens.spacing8),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: Dimens.spacing8,
              children: [
                Semantics(
                  identifier: 'pantry-plan-remove',
                  child: TextButton(
                    onPressed: () =>
                        context.read<PantryCubit>().deletePlanned(meal.id),
                    child: Text(s.unplan),
                  ),
                ),
                Semantics(
                  identifier: 'pantry-plan-move',
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(s.move),
                    onPressed: () => _move(context),
                  ),
                ),
                if (match != null)
                  Semantics(
                    identifier: 'pantry-plan-cook',
                    child: FilledButton.icon(
                      icon: const Icon(Icons.soup_kitchen_outlined),
                      label: Text(s.cook),
                      onPressed: () => _cook(context, match),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _move(BuildContext context) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: meal.day.isBefore(now) ? now : meal.day,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    await cubit.movePlanned(meal, picked);
    final stale = cubit.state.recipes
        .where((r) => r.id == meal.recipeId)
        .map((r) => staleStockFor(r, cubit.state.items)(picked))
        .firstOrNull;
    showStaleSnack(messenger, s, stale ?? const []);
  }

  Future<void> _cook(BuildContext context, RecipeMatch match) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showCookDialog(context, match);
    if (choice == null) return;
    await cubit.cookPlanned(meal, keepPortions: choice.keepPortions);
    messenger.showSnackBar(SnackBar(content: Text(s.cooked)));
  }
}

class _MatchCard extends StatelessWidget {
  final RecipeMatch match;

  const _MatchCard({required this.match});

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return Card(
      child: ExpansionTile(
        leading: Icon(
          match.canCook ? Icons.check_circle : Icons.menu_book_outlined,
          color: match.canCook ? Theme.of(context).colorScheme.primary : null,
        ),
        title: Text(
          match.recipe.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: _coverage(context, match),
        children: [
          ..._ingredientTiles(context, match),
          Padding(
            padding: const EdgeInsets.all(Dimens.spacing8),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: Dimens.spacing8,
              runSpacing: Dimens.spacing4,
              children: [
                if (match.missing.isNotEmpty)
                  Semantics(
                    identifier: 'pantry-cook-add-missing',
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add_shopping_cart),
                      label: Text(s.addMissingToList),
                      onPressed: () => _addMissing(context),
                    ),
                  ),
                Semantics(
                  identifier: 'pantry-cook-plan',
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(s.plan),
                    onPressed: () => _plan(context),
                  ),
                ),
                Semantics(
                  identifier: 'pantry-cook-start',
                  child: FilledButton.icon(
                    icon: const Icon(Icons.soup_kitchen_outlined),
                    label: Text(s.cook),
                    onPressed: () => _cook(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _plan(BuildContext context) async {
    final cubit = context.read<PantryCubit>();
    final choice = await showPlanDialog(
      context,
      match.recipe.name,
      staleOn: staleStockFor(match.recipe, cubit.state.items),
    );
    if (choice == null) return;
    await cubit.planRecipe(
      match.recipe,
      choice.day,
      mealType: choice.mealType,
      batches: choice.batches,
    );
  }

  Future<void> _addMissing(BuildContext context) async {
    final s = PantryStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final n = await context.read<PantryCubit>().addMissingToShopping(match);
    messenger.showSnackBar(SnackBar(content: Text(s.addedToList(n))));
  }

  Future<void> _cook(BuildContext context) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showCookDialog(context, match);
    if (choice == null) return;
    await cubit.cook(match, keepPortions: choice.keepPortions);
    messenger.showSnackBar(SnackBar(content: Text(s.cooked)));
  }
}
