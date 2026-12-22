import 'package:flutter/material.dart';
import 'package:opennutritracker/features/household_sync/household_sync_controller.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_strings.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_sync_screen.dart';

/// Opens the sharing screen. Its icon tells whether the stock is shared and
/// whether the last sync worked.
class HouseholdSyncButton extends StatefulWidget {
  const HouseholdSyncButton({super.key});

  @override
  State<HouseholdSyncButton> createState() => _HouseholdSyncButtonState();
}

class _HouseholdSyncButtonState extends State<HouseholdSyncButton> {
  HouseholdSyncController? _controller;

  @override
  void initState() {
    super.initState();
    HouseholdSyncModule.controller().then(
      (controller) {
        if (mounted) setState(() => _controller = controller);
      },
      // The screen itself shows the error.
      onError: (Object _) {},
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'household-sync-open',
    child: IconButton(
      tooltip: HouseholdStrings.of(context).title,
      icon: _controller == null
          ? const Icon(Icons.group_add_outlined)
          : ListenableBuilder(
              listenable: _controller!,
              builder: (context, _) => Icon(_iconFor(_controller!)),
            ),
      onPressed: () => Navigator.of(context).push(HouseholdSyncScreen.route()),
    ),
  );

  static IconData _iconFor(HouseholdSyncController controller) {
    if (!controller.isConnected) return Icons.group_add_outlined;
    if (controller.massDeletion != null) return Icons.sync_problem;
    return controller.failure == null
        ? Icons.cloud_done_outlined
        : Icons.cloud_off_outlined;
  }
}
