import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/food_name_matcher.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_intake_logger.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_screen.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_sheets.dart';

/// What in stock can be logged (prepared dishes first, then by use-by
/// date). Tapping one asks how much and for which meal, logs it on [day]
/// and takes it off the stock, then calls [onLogged].
///
/// Used by the add sheet's "From the fridge" screen and by the Fridge chip
/// of the add-meal screen.
class PantryEatList extends StatefulWidget {
  final DateTime day;
  final IntakeTypeEntity? suggestedType;

  /// Filters by name, like the add-meal search field does for Favourites.
  final String query;
  final VoidCallback? onLogged;

  /// Overrides for tests; the app uses the defaults.
  final Future<PantryRepository> Function()? openRepository;
  final PantryIntakeLogger? logIntake;

  const PantryEatList({
    super.key,
    required this.day,
    this.suggestedType,
    this.query = '',
    this.onLogged,
    this.openRepository,
    this.logIntake,
  });

  @override
  State<PantryEatList> createState() => _PantryEatListState();
}

class _PantryEatListState extends State<PantryEatList> {
  late final Future<PantryRepository> _repository =
      (widget.openRepository ?? PantryModule.repository)();
  bool _showToCook = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PantryRepository>(
      future: _repository,
      builder: (context, snapshot) {
        final repository = snapshot.data;
        if (repository == null) {
          return Center(
            child: snapshot.hasError
                ? Text('${snapshot.error}')
                : const CircularProgressIndicator(),
          );
        }
        return _list(context, repository);
      },
    );
  }

  List<PantryItemEntity> _eatable(PantryRepository repository) {
    const matcher = FoodNameMatcher();
    final query = matcher.normalize(widget.query);
    return repository
        .getItems()
        .where(
          (i) =>
              i.snapshotMeal != null &&
              i.quantity > 0 &&
              PantryCubit.gramsFor(i, 1) != null &&
              (query.isEmpty || matcher.normalize(i.name).contains(query)),
        )
        .toList()
      // Prepared dishes first, then what expires soonest.
      ..sort((a, b) {
        if (a.isPrepared != b.isPrepared) return a.isPrepared ? -1 : 1;
        return MatchRecipesUseCase.byExpiry(a, b);
      });
  }

  Widget _list(BuildContext context, PantryRepository repository) {
    final s = PantryStrings.of(context);
    final loggable = _eatable(repository);
    final places = {for (final l in repository.getLocations()) l.id: l};
    final ready = [
      for (final i in loggable)
        if (i.eatsAsIs) i,
    ];
    final toCook = [
      for (final i in loggable)
        if (!i.eatsAsIs) i,
    ];
    if (loggable.isEmpty) {
      return _empty(context, s.nothingToEat);
    }
    final toggle = toCook.isEmpty
        ? null
        : Semantics(
            identifier: 'pantry-eat-toggle-to-cook',
            child: TextButton.icon(
              icon: Icon(_showToCook ? Icons.expand_less : Icons.expand_more),
              label: Text(
                _showToCook ? s.hideToCook : s.showToCook(toCook.length),
              ),
              onPressed: () => setState(() => _showToCook = !_showToCook),
            ),
          );
    return Semantics(
      identifier: 'pantry-eat-list',
      child: ListView(
        children: [
          if (ready.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Dimens.spacing16),
              child: Text(
                s.nothingReady,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          for (final item in ready) _tile(context, repository, item, places),
          ?toggle,
          if (_showToCook) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing16),
              child: Text(
                s.toCookHeader,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            for (final item in toCook)
              _tile(context, repository, item, places, canMarkReady: true),
          ],
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, String message) {
    final s = PantryStrings.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(Dimens.spacing32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: Dimens.spacing16),
            Semantics(
              identifier: 'pantry-eat-open-pantry',
              child: FilledButton.icon(
                icon: const Icon(Icons.kitchen_outlined),
                label: Text(s.openPantry),
                onPressed: () async {
                  await Navigator.of(context).push(PantryScreen.route());
                  if (mounted) setState(() {});
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    PantryRepository repository,
    PantryItemEntity item,
    Map<String, StorageLocationEntity> places, {
    bool canMarkReady = false,
  }) {
    final s = PantryStrings.of(context);
    final days = item.daysUntilExpiry(DateTime.now());
    final expiry = days == null
        ? null
        : Text(
            s.expiresIn(days),
            style: TextStyle(
              color: expiryColor(context, days),
              fontWeight: FontWeight.w600,
            ),
          );
    return ListTile(
      leading: Icon(
        item.isPrepared
            ? Icons.soup_kitchen_outlined
            : locationIcon(places[item.locationId]),
      ),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        item.isPrepared
            ? '${s.preparedDish} · ${s.amount(item.quantity, item.unit)}'
            : s.amount(item.quantity, item.unit),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: canMarkReady
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?expiry,
                Semantics(
                  identifier: 'pantry-eat-mark-ready',
                  child: IconButton(
                    tooltip: s.markReady,
                    icon: const Icon(Icons.check_circle_outline),
                    onPressed: () => _markReady(repository, item),
                  ),
                ),
              ],
            )
          : expiry,
      onTap: () => _eat(context, repository, item),
    );
  }

  Future<void> _markReady(
    PantryRepository repository,
    PantryItemEntity item,
  ) async {
    await repository.saveItem(item.copyWith(readyToEat: true));
    if (mounted) setState(() {});
  }

  Future<void> _eat(
    BuildContext context,
    PantryRepository repository,
    PantryItemEntity item,
  ) async {
    final s = PantryStrings.of(context);
    final choice = await showEatDialog(
      context,
      item,
      initialType: widget.suggestedType,
    );
    if (choice == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await eatFromPantry(
      repository,
      widget.logIntake ??
          (meal, grams, type, day) =>
              logPantryIntake(context, meal, grams, type, day),
      item,
      choice.amount,
      choice.type,
      widget.day,
    );
    messenger.showSnackBar(SnackBar(content: Text(s.logged)));
    if (mounted) setState(() {});
    widget.onLogged?.call();
  }
}
