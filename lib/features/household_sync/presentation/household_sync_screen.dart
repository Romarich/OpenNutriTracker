import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/household_sync_controller.dart';
import 'package:opennutritracker/features/household_sync/household_sync_module.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_strings.dart';
import 'package:opennutritracker/features/household_sync/presentation/invite_scanner_screen.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Joins a household, or shows how the sharing is going.
class HouseholdSyncScreen extends StatefulWidget {
  const HouseholdSyncScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const HouseholdSyncScreen());

  @override
  State<HouseholdSyncScreen> createState() => _HouseholdSyncScreenState();
}

class _HouseholdSyncScreenState extends State<HouseholdSyncScreen> {
  final _controller = HouseholdSyncModule.controller();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(HouseholdStrings.of(context).title)),
    body: FutureBuilder<HouseholdSyncController>(
      future: _controller,
      builder: (context, snapshot) {
        final controller = snapshot.data;
        if (controller == null) {
          return Center(
            child: snapshot.hasError
                ? Padding(
                    padding: const EdgeInsets.all(Dimens.spacing24),
                    child: Text('${snapshot.error}'),
                  )
                : const CircularProgressIndicator(),
          );
        }
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.isConnected
              ? _Connected(controller: controller)
              : _JoinForm(controller: controller),
        );
      },
    ),
  );
}

void _tell(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));

// --- Joining ---------------------------------------------------------------

class _JoinForm extends StatefulWidget {
  final HouseholdSyncController controller;

  const _JoinForm({required this.controller});

  @override
  State<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends State<_JoinForm> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _code = TextEditingController();
  bool _joining = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  bool _hasName() {
    if (_name.text.trim().isNotEmpty) return true;
    _tell(context, HouseholdStrings.of(context).nameNeeded);
    return false;
  }

  Future<void> _scan() async {
    if (!_hasName()) return;
    final invite = await Navigator.of(
      context,
    ).push(InviteScannerScreen.route());
    if (invite != null && mounted) await _join(invite);
  }

  Future<void> _joinTyped() async {
    if (!_hasName()) return;
    final server = HouseholdInvite.parseServer(_address.text);
    if (server == null) {
      _tell(context, HouseholdStrings.of(context).badAddress);
      return;
    }
    await _join(HouseholdInvite(server: server, code: _code.text.trim()));
  }

  Future<void> _join(HouseholdInvite invite) async {
    setState(() => _joining = true);
    try {
      await widget.controller.join(invite, _name.text.trim());
    } on HouseholdException catch (e) {
      if (mounted) {
        _tell(context, HouseholdStrings.of(context).joinFailure(e.failure));
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = HouseholdStrings.of(context);
    const gap = SizedBox(height: Dimens.spacing16);
    return ListView(
      padding: const EdgeInsets.all(Dimens.spacing16),
      children: [
        Text(s.intro, style: Theme.of(context).textTheme.bodyLarge),
        gap,
        _Note(icon: Icons.lock_outline, text: s.diaryStaysHere),
        _Note(icon: Icons.merge, text: s.joinMerges),
        gap,
        Semantics(
          identifier: 'household-join-name',
          child: TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: s.yourName,
              border: const OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ),
        gap,
        Semantics(
          identifier: 'household-join-scan',
          child: FilledButton.icon(
            icon: _joining
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.qr_code_scanner),
            label: Text(s.scanInvite),
            onPressed: _joining ? null : _scan,
          ),
        ),
        Semantics(
          identifier: 'household-join-manual',
          child: ExpansionTile(
            title: Text(s.typeInvite),
            shape: const Border(),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: Dimens.spacing8),
            children: [
              Semantics(
                identifier: 'household-join-address',
                child: TextField(
                  controller: _address,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: s.serverAddress,
                    hintText: '192.168.1.20',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              gap,
              Semantics(
                identifier: 'household-join-code',
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: s.code,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              gap,
              Semantics(
                identifier: 'household-join-submit',
                child: OutlinedButton(
                  onPressed: _joining ? null : _joinTyped,
                  child: Text(s.join),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Note({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Dimens.spacing8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: Dimens.spacing8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

// --- Connected -------------------------------------------------------------

class _Connected extends StatefulWidget {
  final HouseholdSyncController controller;

  const _Connected({required this.controller});

  @override
  State<_Connected> createState() => _ConnectedState();
}

class _ConnectedState extends State<_Connected> {
  late Future<List<HouseholdMember>> _members = _controller.members();

  HouseholdSyncController get _controller => widget.controller;

  void _reloadMembers() => setState(() {
    _members = _controller.members();
  });

  Future<void> _attempt(Future<void> Function() action) async {
    try {
      await action();
    } on HouseholdException catch (e) {
      if (mounted) {
        _tell(context, HouseholdStrings.of(context).failure(e.failure));
      }
    }
  }

  Future<bool> _confirm(String question, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(HouseholdStrings.of(ctx).cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _invite() => _attempt(() async {
    final invite = await _controller.invite();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _InviteDialog(invite: invite),
    );
    if (mounted) _reloadMembers();
  });

  Future<void> _remove(HouseholdMember member) async {
    final s = HouseholdStrings.of(context);
    if (!await _confirm(s.removeMemberQuestion(member.name), s.removeMember)) {
      return;
    }
    await _attempt(() => _controller.removeMember(member.id));
    if (mounted) _reloadMembers();
  }

  Future<void> _leave() async {
    final s = HouseholdStrings.of(context);
    if (await _confirm(s.leaveQuestion, s.leave)) await _controller.leave();
  }

  Future<void> _changeAddress() async {
    final s = HouseholdStrings.of(context);
    final typed = await showDialog<String>(
      context: context,
      builder: (_) => _AddressDialog(current: '${_controller.account!.server}'),
    );
    if (typed == null || !mounted) return;
    final server = HouseholdInvite.parseServer(typed);
    if (server == null) {
      _tell(context, s.badAddress);
      return;
    }
    await _attempt(() => _controller.changeServer(server));
    if (mounted) _reloadMembers();
  }

  @override
  Widget build(BuildContext context) {
    final s = HouseholdStrings.of(context);
    final deletion = _controller.massDeletion;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
      children: [
        _StatusTile(controller: _controller),
        if (deletion != null)
          Card(
            margin: const EdgeInsets.all(Dimens.spacing16),
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(Dimens.spacing16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.massDeletion(deletion.count)),
                  const SizedBox(height: Dimens.spacing8),
                  Wrap(
                    spacing: Dimens.spacing8,
                    children: [
                      Semantics(
                        identifier: 'household-mass-deletion-undo',
                        child: FilledButton(
                          onPressed: _controller.undoMassDeletion,
                          child: Text(s.restore),
                        ),
                      ),
                      Semantics(
                        identifier: 'household-mass-deletion-confirm',
                        child: TextButton(
                          onPressed: _controller.confirmMassDeletion,
                          child: Text(s.deleteForAll),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing8,
            Dimens.spacing16,
            0,
          ),
          child: Text(s.members, style: Theme.of(context).textTheme.titleSmall),
        ),
        FutureBuilder<List<HouseholdMember>>(
          future: _members,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ListTile(title: Text(s.membersOffline));
            }
            return Column(
              children: [
                for (final member in snapshot.data ?? const <HouseholdMember>[])
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: member.isMe ? Text(s.me) : null,
                    trailing: member.isMe
                        ? null
                        : IconButton(
                            tooltip: s.removeMember,
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () => _remove(member),
                          ),
                  ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Semantics(
            identifier: 'household-invite',
            child: FilledButton.icon(
              icon: const Icon(Icons.qr_code),
              label: Text(s.invite),
              onPressed: _invite,
            ),
          ),
        ),
        const Divider(),
        Semantics(
          identifier: 'household-change-address',
          child: ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(s.changeAddress),
            subtitle: Text('${_controller.account!.server}'),
            onTap: _changeAddress,
          ),
        ),
        Semantics(
          identifier: 'household-leave',
          child: ListTile(
            leading: const Icon(Icons.logout),
            title: Text(s.leave),
            onTap: _leave,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: _Note(icon: Icons.lock_outline, text: s.diaryStaysHere),
        ),
      ],
    );
  }
}

class _StatusTile extends StatelessWidget {
  final HouseholdSyncController controller;

  const _StatusTile({required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = HouseholdStrings.of(context);
    final failure = controller.failure;
    final last = controller.lastSync;
    final lastSync = last == null ? s.never : s.lastSync(last);
    final syncing = controller.isSyncing;
    return ListTile(
      leading: Icon(
        failure == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
        color: failure == null ? null : Theme.of(context).colorScheme.error,
      ),
      title: Text(
        failure != null
            ? s.failure(failure.failure)
            : (last == null ? s.syncing : s.upToDate),
      ),
      subtitle: Text(lastSync),
      trailing: Semantics(
        identifier: 'household-sync-now',
        child: IconButton(
          tooltip: s.syncNow,
          icon: const Icon(Icons.sync),
          onPressed: syncing ? null : controller.syncNow,
        ),
      ),
    );
  }
}

class _InviteDialog extends StatelessWidget {
  final HouseholdInvite invite;

  const _InviteDialog({required this.invite});

  @override
  Widget build(BuildContext context) {
    final s = HouseholdStrings.of(context);
    return AlertDialog(
      title: Text(s.invite),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Always black on white, or scanners struggle in dark mode.
            Container(
              color: Colors.white,
              width: 220,
              height: 220,
              child: QrImageView(data: '$invite'),
            ),
            const SizedBox(height: Dimens.spacing16),
            SelectableText(
              '${invite.server}\n${invite.code}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: Dimens.spacing16),
            Text(s.inviteHelp(PantryStrings.of(context).title)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.close),
        ),
      ],
    );
  }
}

class _AddressDialog extends StatefulWidget {
  final String current;

  const _AddressDialog({required this.current});

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final _address = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = HouseholdStrings.of(context);
    return AlertDialog(
      title: Text(s.changeAddress),
      content: Semantics(
        identifier: 'household-address-field',
        child: TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          autocorrect: false,
          autofocus: true,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_address.text),
          child: Text(s.save),
        ),
      ],
    );
  }
}
