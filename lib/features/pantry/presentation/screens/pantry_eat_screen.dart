import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/entity/pantry_item_entity.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_intake_logger.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/screens/pantry_screen.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_sheets.dart';

/// Reached from the add sheet's "From the fridge": pick something in stock,
/// say how much and for which meal, and it is logged on [day] and taken off
/// the stock.
class PantryEatScreen extends StatefulWidget {
  final DateTime day;
  final IntakeTypeEntity? suggestedType;

  /// Overrides for tests; the app uses the defaults.
  final Future<PantryRepository> Function()? openRepository;
  final PantryIntakeLogger? logIntake;

  const PantryEatScreen({
    super.key,
    required this.day,
    this.suggestedType,
    this.openRepository,
    this.logIntake,
  });

  static Route<void> route(DateTime day, {IntakeTypeEntity? suggestedType}) =>
      MaterialPageRoute(
        builder: (_) => PantryEatScreen(day: day, suggestedType: suggestedType),
      );

  @override
  State<PantryEatScreen> createState() => _PantryEatScreenState();
}

class _PantryEatScreenState extends State<PantryEatScreen> {
  late final Future<PantryRepository> _repository =
      (widget.openRepository ?? PantryModule.repository)();

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.fromFridge)),
      body: FutureBuilder<PantryRepository>(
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
      ),
    );
  }

  Widget _list(BuildContext context, PantryRepository repository) {
    final s = PantryStrings.of(context);
    final today = DateTime.now();
    final items =
        repository
            .getItems()
            .where(
              (i) =>
                  i.snapshotMeal != null &&
                  i.quantity > 0 &&
                  PantryCubit.gramsFor(i, 1) != null,
            )
            .toList()
          // Prepared dishes first, then what expires soonest.
          ..sort((a, b) {
            if (a.isPrepared != b.isPrepared) return a.isPrepared ? -1 : 1;
            return MatchRecipesUseCase.byExpiry(a, b);
          });
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Dimens.spacing32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.nothingToEat,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: Dimens.spacing16),
              Semantics(
                identifier: 'pantry-eat-open-pantry',
                child: FilledButton.icon(
                  icon: const Icon(Icons.kitchen_outlined),
                  label: Text(s.openPantry),
                  onPressed: () => Navigator.of(
                    context,
                  ).pushReplacement(PantryScreen.route()),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      identifier: 'pantry-eat-list',
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          final days = item.daysUntilExpiry(today);
          return ListTile(
            leading: Icon(
              item.isPrepared
                  ? Icons.soup_kitchen_outlined
                  : locationIcon(item.location),
            ),
            title: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              s.amount(item.quantity, item.unit),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: days == null
                ? null
                : Text(
                    s.expiresIn(days),
                    style: TextStyle(
                      color: expiryColor(context, days),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
            onTap: () => _eat(context, repository, item),
          );
        },
      ),
    );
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
    final navigator = Navigator.of(context);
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
    navigator.pop();
  }
}
