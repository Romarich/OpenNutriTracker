import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/stock_movement_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

/// What left the stock and why, day by day, latest first. Of one item when
/// [itemId] is given, else of the whole stock, used-up food included.
class PantryHistoryScreen extends StatelessWidget {
  final String? itemId;
  final String? itemName;

  const PantryHistoryScreen({super.key, this.itemId, this.itemName});

  static Route<void> route(
    PantryCubit cubit, {
    String? itemId,
    String? itemName,
  }) => MaterialPageRoute(
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: PantryHistoryScreen(itemId: itemId, itemName: itemName),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(itemName ?? s.historyTitle)),
      body: BlocBuilder<PantryCubit, PantryState>(
        builder: (context, state) {
          final movements = [
            for (final m in state.movements)
              if (itemId == null || m.itemId == itemId) m,
          ];
          if (movements.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Dimens.spacing32),
                child: Text(s.emptyHistory, textAlign: TextAlign.center),
              ),
            );
          }
          return Semantics(
            identifier: 'pantry-history-list',
            child: ListView.builder(
              itemCount: movements.length,
              itemBuilder: (context, i) => _MovementTile(
                movement: movements[i],
                startsDay:
                    i == 0 ||
                    !DateUtils.isSameDay(
                      movements[i - 1].createdAt,
                      movements[i].createdAt,
                    ),
                showsName: itemId == null,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MovementTile extends StatelessWidget {
  final StockMovementEntity movement;
  final bool startsDay;
  final bool showsName;

  const _MovementTile({
    required this.movement,
    required this.startsDay,
    required this.showsName,
  });

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final localizations = MaterialLocalizations.of(context);
    final reason = s.reasonLabel(movement.reason);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(movement.createdAt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final sign = movement.amount < 0 ? '+' : '−';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (startsDay)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Dimens.spacing16,
              Dimens.spacing16,
              Dimens.spacing16,
              Dimens.spacing4,
            ),
            child: Text(
              localizations.formatFullDate(movement.createdAt),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ListTile(
          title: Text(
            showsName ? movement.itemName : reason,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            showsName ? '$reason · $time' : time,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$sign${s.amount(movement.amount.abs(), movement.unit)}',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              // For a diary entry too: the food may have come from
              // elsewhere (the same milk, at work). The diary stays as is.
              IconButton(
                tooltip: s.undoMovement,
                icon: const Icon(Icons.undo),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await context.read<PantryCubit>().undoMovement(movement);
                  messenger.showSnackBar(SnackBar(content: Text(s.undone)));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
