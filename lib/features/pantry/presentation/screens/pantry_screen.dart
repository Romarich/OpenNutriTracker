import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_all_recipes_usecase.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_sync_button.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/data/pantry_view_prefs.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/shopping_list_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_intake_logger.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_locations_screen.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_cook_tab.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_item_dialog.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_sheets.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/food_search_tab_view.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';

/// Household stock, "what can I cook?" and the shopping list.
class PantryScreen extends StatefulWidget {
  /// Overrides for tests; the app uses the defaults.
  final Future<PantryRepository> Function()? openRepository;
  final List<RecipeEntity> Function()? loadRecipes;
  final PantryIntakeLogger? logIntake;

  const PantryScreen({
    super.key,
    this.openRepository,
    this.loadRecipes,
    this.logIntake,
  });

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const PantryScreen());

  @override
  State<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends State<PantryScreen> {
  late final Future<(PantryRepository, PantryViewPrefs)> _open = () async {
    final repository =
        await (widget.openRepository ?? PantryModule.repository)();
    final prefs = widget.openRepository == null
        ? await PantryModule.viewPrefs()
        : PantryViewPrefs.inMemory();
    return (repository, prefs);
  }();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(PantryRepository, PantryViewPrefs)>(
      future: _open,
      builder: (context, snapshot) {
        final (repository, prefs) = snapshot.data ?? (null, null);
        if (repository == null) {
          return Scaffold(
            appBar: AppBar(title: Text(PantryStrings.of(context).title)),
            body: Center(
              child: snapshot.hasError
                  ? Padding(
                      padding: const EdgeInsets.all(Dimens.spacing24),
                      child: Text('${snapshot.error}'),
                    )
                  : const CircularProgressIndicator(),
            ),
          );
        }
        return BlocProvider(
          create: (ctx) => PantryCubit(
            repository,
            viewPrefs: prefs,
            recipeChanges: widget.loadRecipes == null
                ? locator<RecipeDataSource>().watch()
                : null,
            loadRecipes:
                widget.loadRecipes ??
                () => locator<GetAllRecipesUseCase>().getAll(),
            logIntake:
                widget.logIntake ??
                (meal, grams, type, day) =>
                    logPantryIntake(ctx, meal, grams, type, day),
          ),
          child: const _PantryView(),
        );
      },
    );
  }
}

class _PantryView extends StatelessWidget {
  const _PantryView();

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return DefaultTabController(
      length: 3,
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(s.title),
            actions: [
              const HouseholdSyncButton(),
              Semantics(
                identifier: 'pantry-manage-places',
                child: IconButton(
                  tooltip: s.managePlaces,
                  icon: const Icon(Icons.shelves),
                  onPressed: () => Navigator.of(context).push(
                    PantryLocationsScreen.route(context.read<PantryCubit>()),
                  ),
                ),
              ),
            ],
            bottom: TabBar(
              tabs: [
                Semantics(
                  identifier: 'pantry-tab-stock',
                  child: Tab(text: s.tabStock),
                ),
                Semantics(
                  identifier: 'pantry-tab-cook',
                  child: Tab(text: s.tabCook),
                ),
                Semantics(
                  identifier: 'pantry-tab-shopping',
                  child: Tab(text: s.tabShopping),
                ),
              ],
            ),
          ),
          floatingActionButton: Semantics(
            identifier: 'pantry-add',
            child: FloatingActionButton(
              tooltip: s.add,
              onPressed: () => _onAdd(context),
              child: const Icon(Icons.add),
            ),
          ),
          body: BlocBuilder<PantryCubit, PantryState>(
            builder: (context, state) {
              if (state.loading) {
                return const Center(child: CircularProgressIndicator());
              }
              return TabBarView(
                children: [
                  _StockTab(state: state),
                  PantryCookTab(state: state),
                  _ShoppingTab(state: state),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _onAdd(BuildContext context) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              identifier: 'pantry-add-food',
              child: ListTile(
                leading: const Icon(Icons.search),
                title: Text(s.addFood),
                onTap: () => Navigator.of(ctx).pop(0),
              ),
            ),
            Semantics(
              identifier: 'pantry-add-prepared',
              child: ListTile(
                leading: const Icon(Icons.soup_kitchen_outlined),
                title: Text(s.addPrepared),
                onTap: () => Navigator.of(ctx).pop(1),
              ),
            ),
            Semantics(
              identifier: 'pantry-add-free',
              child: ListTile(
                leading: const Icon(Icons.edit_note),
                title: Text(s.addFreeItem),
                onTap: () => Navigator.of(ctx).pop(2),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    PantryItemEntity? draft;
    switch (choice) {
      case 0:
        final meal = await _pickFood(context);
        if (meal == null) return;
        draft = cubit.newItem(name: meal.name ?? '', meal: meal);
      case 1:
        final recipe = await showRecipePicker(context, cubit.state.recipes);
        if (recipe == null) return;
        draft = cubit.preparedFromRecipe(recipe);
      default:
        draft = cubit.newItem(name: '');
    }
    if (!context.mounted) return;
    final saved = await showPantryItemDialog(
      context,
      draft,
      cubit.state.locations,
    );
    if (saved != null) await cubit.saveItem(saved);
  }

  Future<MealEntity?> _pickFood(BuildContext context) {
    final s = PantryStrings.of(context);
    return Navigator.of(context).push<MealEntity>(
      MaterialPageRoute(
        builder: (searchContext) => Scaffold(
          appBar: AppBar(title: Text(s.addFood)),
          body: FoodSearchTabView(
            onMealSelected: (meal) => Navigator.of(searchContext).pop(meal),
            onBarcodePressed: () async {
              final scanned = await Navigator.of(searchContext).pushNamed(
                NavigationOptions.scannerRoute,
                arguments: ScannerScreenArguments.pick(),
              );
              if (scanned is MealEntity && searchContext.mounted) {
                Navigator.of(searchContext).pop(scanned);
              }
            },
          ),
        ),
      ),
    );
  }
}

// --- Stock -----------------------------------------------------------------

class _StockTab extends StatelessWidget {
  final PantryState state;

  const _StockTab({required this.state});

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    if (state.items.isEmpty) return _Empty(text: s.emptyStock);
    final today = DateTime.now();
    final known = {for (final l in state.locations) l.id};
    final byPlace = <String?, List<PantryItemEntity>>{
      for (final l in state.locations) l.id: [],
    };
    for (final item in state.items) {
      final key = known.contains(item.locationId) ? item.locationId : null;
      (byPlace[key] ??= []).add(item);
    }
    final rows = <Widget>[];
    for (final MapEntry(key: id, value: items) in byPlace.entries) {
      final location = id == null ? null : state.location(id);
      final folded = state.collapsed.contains(id ?? '');
      rows.add(
        _PlaceHeader(
          location: location,
          count: items.length,
          folded: folded,
          onTap: () => context.read<PantryCubit>().toggleCollapsed(id ?? ''),
        ),
      );
      if (!folded) {
        rows.addAll([
          for (final item in items) _StockTile(item: item, today: today),
        ]);
      }
    }
    return Semantics(
      identifier: 'pantry-stock-list',
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: rows,
      ),
    );
  }
}

/// A place's title in the stock list. Tapping it folds or unfolds the
/// place; the count stays visible either way.
class _PlaceHeader extends StatelessWidget {
  final StorageLocationEntity? location;
  final int count;
  final bool folded;
  final VoidCallback onTap;

  const _PlaceHeader({
    required this.location,
    required this.count,
    required this.folded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final theme = Theme.of(context);
    return Semantics(
      identifier: 'pantry-place-${location?.id ?? 'unknown'}',
      button: true,
      expanded: !folded,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing12,
            Dimens.spacing8,
            Dimens.spacing8,
          ),
          child: Row(
            children: [
              Icon(locationIcon(location), size: 20),
              const SizedBox(width: Dimens.spacing8),
              Expanded(
                child: Text(
                  s.locationLabel(location),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.spacing8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  s.itemCount(count),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
              Icon(folded ? Icons.expand_more : Icons.expand_less),
            ],
          ),
        ),
      ),
    );
  }
}

class _StockTile extends StatelessWidget {
  final PantryItemEntity item;
  final DateTime today;

  const _StockTile({required this.item, required this.today});

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final days = item.daysUntilExpiry(today);
    final color = expiryColor(context, days);
    final canEat =
        item.snapshotMeal != null && PantryCubit.gramsFor(item, 1) != null;
    return ListTile(
      leading: Icon(
        item.isPrepared
            ? Icons.soup_kitchen_outlined
            : Icons.shopping_basket_outlined,
      ),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        item.isPrepared
            ? '${s.preparedDish} · ${s.amount(item.quantity, item.unit)}'
            : s.amount(item.quantity, item.unit),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: days == null
          ? null
          : Text(
              s.expiresIn(days),
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
      onTap: () => _onTap(context, canEat),
    );
  }

  Future<void> _onTap(BuildContext context, bool canEat) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            if (canEat)
              Semantics(
                identifier: 'pantry-item-eat',
                child: ListTile(
                  leading: const Icon(Icons.restaurant),
                  title: Text(s.eat),
                  onTap: () => Navigator.of(ctx).pop('eat'),
                ),
              ),
            Semantics(
              identifier: 'pantry-item-edit',
              child: ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(s.edit),
                onTap: () => Navigator.of(ctx).pop('edit'),
              ),
            ),
            Semantics(
              identifier: 'pantry-item-delete',
              child: ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(s.delete),
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'eat':
        final choice = await showEatDialog(context, item);
        if (choice == null || !context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        await cubit.eat(item, choice.amount, choice.type);
        messenger.showSnackBar(SnackBar(content: Text(s.logged)));
      case 'edit':
        final saved = await showPantryItemDialog(
          context,
          item,
          cubit.state.locations,
        );
        if (saved != null) await cubit.saveItem(saved);
      case 'delete':
        await cubit.deleteItem(item.id);
    }
  }
}

// --- Shopping --------------------------------------------------------------

class _ShoppingTab extends StatefulWidget {
  final PantryState state;

  const _ShoppingTab({required this.state});

  @override
  State<_ShoppingTab> createState() => _ShoppingTabState();
}

class _ShoppingTabState extends State<_ShoppingTab> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final shopping = widget.state.shopping;
    final anyChecked = shopping.any((i) => i.checked);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing8,
            Dimens.spacing16,
            0,
          ),
          child: Semantics(
            identifier: 'pantry-shopping-new',
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: s.newShoppingItem,
                prefixIcon: const Icon(Icons.add),
              ),
              onSubmitted: (text) async {
                await cubit.addShoppingText(text);
                _controller.clear();
              },
            ),
          ),
        ),
        Expanded(
          child: shopping.isEmpty
              ? _Empty(text: s.emptyShopping)
              : Semantics(
                  identifier: 'pantry-shopping-list',
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: shopping.length,
                    itemBuilder: (context, i) =>
                        _ShoppingTile(item: shopping[i]),
                  ),
                ),
        ),
        if (anyChecked)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Dimens.spacing16,
                0,
                88,
                Dimens.spacing8,
              ),
              child: Wrap(
                spacing: Dimens.spacing8,
                children: [
                  Semantics(
                    identifier: 'pantry-shopping-store',
                    child: FilledButton.icon(
                      icon: const Icon(Icons.kitchen_outlined),
                      label: Text(s.storeChecked),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final n = await cubit.storeChecked();
                        messenger.showSnackBar(
                          SnackBar(content: Text(s.stored(n))),
                        );
                      },
                    ),
                  ),
                  Semantics(
                    identifier: 'pantry-shopping-clear',
                    child: TextButton(
                      onPressed: cubit.clearChecked,
                      child: Text(s.clearChecked),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ShoppingTile extends StatelessWidget {
  final ShoppingListItemEntity item;

  const _ShoppingTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Dimens.spacing24),
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => cubit.deleteShoppingItem(item.id),
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: item.checked,
        onChanged: (_) => cubit.toggleShopping(item),
        title: Text(
          item.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: item.checked
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: item.quantity == null
            ? null
            : Text(s.amount(item.quantity!, item.unit)),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;

  const _Empty({required this.text});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Dimens.spacing32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
