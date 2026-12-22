import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/domain/usecase/match_recipes_usecase.dart';
import 'package:opennutritracker/features/pantry/pantry_module.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/ingredient_status_tile.dart';

/// On a recipe's page: each ingredient against the household stock (and
/// where it is kept) and the shopping list. Hidden until the stock opens,
/// and when it can't.
///
/// The recipe page only gains this one widget, to keep the fork's changes
/// to upstream files small.
class PantryRecipeStock extends StatefulWidget {
  final RecipeEntity recipe;

  /// Overrides for tests; the app uses the default.
  final Future<PantryRepository> Function()? openRepository;

  const PantryRecipeStock({
    super.key,
    required this.recipe,
    this.openRepository,
  });

  @override
  State<PantryRecipeStock> createState() => _PantryRecipeStockState();
}

class _PantryRecipeStockState extends State<PantryRecipeStock> {
  late final Future<PantryRepository> _repository =
      (widget.openRepository ?? PantryModule.repository)();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PantryRepository>(
      future: _repository,
      builder: (context, snapshot) {
        final repository = snapshot.data;
        if (repository == null) return const SizedBox.shrink();
        return StreamBuilder<void>(
          stream: repository.watch(),
          builder: (context, _) => _content(context, repository),
        );
      },
    );
  }

  Widget _content(BuildContext context, PantryRepository repository) {
    final s = PantryStrings.of(context);
    final stock = repository.getItems().where(
      (i) => !i.isPrepared && i.quantity > 0,
    );
    final match = const MatchRecipesUseCase().matchRecipe(
      widget.recipe,
      stock,
      repository.now(),
    );
    final shopping = repository.getShoppingList();
    final locations = repository.getLocations();
    return Semantics(
      identifier: 'recipe-pantry-stock',
      child: Card(
        margin: const EdgeInsets.only(top: Dimens.spacing16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.spacing16,
                  vertical: Dimens.spacing4,
                ),
                child: Text(
                  s.inYourStock,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final ingredient in match.ingredients)
                IngredientStatusTile(
                  ingredient: ingredient,
                  shopping: shopping,
                  locations: locations,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
