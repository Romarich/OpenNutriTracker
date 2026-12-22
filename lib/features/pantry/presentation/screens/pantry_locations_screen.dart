import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/pantry/domain/entity/storage_location_entity.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_labels.dart';

/// Add, rename, reorder and delete the places food is kept.
class PantryLocationsScreen extends StatelessWidget {
  const PantryLocationsScreen({super.key});

  static Route<void> route(PantryCubit cubit) => MaterialPageRoute(
    builder: (_) =>
        BlocProvider.value(value: cubit, child: const PantryLocationsScreen()),
  );

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.places)),
      floatingActionButton: Semantics(
        identifier: 'pantry-place-add',
        child: FloatingActionButton.extended(
          icon: const Icon(Icons.add),
          label: Text(s.addPlace),
          onPressed: () => _add(context),
        ),
      ),
      body: BlocBuilder<PantryCubit, PantryState>(
        builder: (context, state) {
          final locations = state.locations;
          final counts = <String, int>{};
          for (final item in state.items) {
            counts[item.locationId] = (counts[item.locationId] ?? 0) + 1;
          }
          return ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: locations.length,
            onReorderItem: (from, to) {
              final ordered = [...locations];
              ordered.insert(to, ordered.removeAt(from));
              context.read<PantryCubit>().reorderLocations(ordered);
            },
            itemBuilder: (context, i) {
              final l = locations[i];
              return Semantics(
                key: ValueKey(l.id),
                identifier: 'pantry-place-row-${l.id}',
                child: ListTile(
                  leading: Icon(locationIcon(l)),
                  title: Text(
                    s.locationLabel(l),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(s.itemCount(counts[l.id] ?? 0)),
                  onTap: () => _edit(context, l),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: s.deletePlace,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () =>
                            _delete(context, l, locations, counts[l.id] ?? 0),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(Dimens.spacing8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final cubit = context.read<PantryCubit>();
    final result = await _showPlaceDialog(context, null);
    if (result == null) return;
    await cubit.addLocation(result.$1, result.$2);
  }

  Future<void> _edit(BuildContext context, StorageLocationEntity l) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final result = await _showPlaceDialog(context, l);
    if (result == null) return;
    // A built-in place left with its translated name keeps following the
    // phone's language.
    final unchanged = l.name == null && result.$1 == s.locationLabel(l);
    await cubit.saveLocation(
      l.copyWith(name: unchanged ? null : result.$1, kind: result.$2),
    );
  }

  Future<void> _delete(
    BuildContext context,
    StorageLocationEntity l,
    List<StorageLocationEntity> all,
    int count,
  ) async {
    final s = PantryStrings.of(context);
    final cubit = context.read<PantryCubit>();
    final others = all.where((o) => o.id != l.id).toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.lastPlace)));
      return;
    }
    final moveTo = others.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.deletePlace} « ${s.locationLabel(l)} » ?'),
        content: Text(s.movePlaceItems(count, s.locationLabel(moveTo))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          Semantics(
            identifier: 'pantry-place-delete-confirm',
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(s.delete),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.deleteLocation(l.id, moveTo: moveTo.id);
  }
}

/// Asks for a place's name and icon. Returns null when cancelled.
Future<(String, StorageKind)?> _showPlaceDialog(
  BuildContext context,
  StorageLocationEntity? place,
) => showDialog<(String, StorageKind)>(
  context: context,
  builder: (_) => _PlaceDialog(place: place),
);

class _PlaceDialog extends StatefulWidget {
  final StorageLocationEntity? place;

  const _PlaceDialog({required this.place});

  @override
  State<_PlaceDialog> createState() => _PlaceDialogState();
}

class _PlaceDialogState extends State<_PlaceDialog> {
  late final TextEditingController _name = TextEditingController();
  late StorageKind _kind = widget.place?.kind ?? StorageKind.cupboard;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final place = widget.place;
    if (place != null) {
      _name.text = PantryStrings.of(context).locationLabel(place);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = PantryStrings.of(context);
    final valid = _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.place == null ? s.addPlace : s.renamePlace),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              identifier: 'pantry-place-name',
              child: TextField(
                controller: _name,
                autofocus: widget.place == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: s.placeName),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: Dimens.spacing16),
            Text(s.placeIcon, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Dimens.spacing8),
            Wrap(
              spacing: Dimens.spacing8,
              runSpacing: Dimens.spacing4,
              children: [
                for (final k in StorageKind.values)
                  Semantics(
                    identifier: 'pantry-place-kind-${k.name}',
                    child: ChoiceChip(
                      avatar: Icon(storageIcon(k), size: 18),
                      label: Text(s.kindLabel(k)),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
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
          identifier: 'pantry-place-save',
          child: FilledButton(
            onPressed: valid
                ? () => Navigator.of(context).pop((_name.text.trim(), _kind))
                : null,
            child: Text(s.save),
          ),
        ),
      ],
    );
  }
}
