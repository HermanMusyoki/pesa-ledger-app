import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/ledger_repository.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../ui/common.dart';
import '../../ui/money_field.dart';
import '../backup/backup_actions.dart';
import 'demo_data.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ledgerProvider);
    final demo = ref.watch(demoModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (l) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            const SectionHeader(
              'Accounts',
              subtitle: 'Tap to rename or change the opening balance',
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final a in l.accounts)
                    ListTile(
                      leading: Icon(accountIcon(a.kind)),
                      title: Text(a.archived ? '${a.name} (hidden)' : a.name),
                      subtitle: Text(
                        'Opening ${formatKsh(a.openingBalanceMinor)}',
                      ),
                      trailing: Text(formatKsh(l.balanceOf(a.id))),
                      onTap: () => _editAccount(context, ref, a),
                    ),
                  ListTile(
                    leading: const Icon(Icons.add),
                    title: const Text('Add account'),
                    subtitle: const Text('e.g. a second bank or Airtel Money'),
                    onTap: () => _editAccount(context, ref, null),
                  ),
                ],
              ),
            ),
            const SectionHeader('Activities and categories'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.work_outline),
                    title: const Text('Activities'),
                    subtitle: Text(l.activities.map((a) => a.name).join(', ')),
                    trailing: const Icon(Icons.add),
                    onTap: () => _addActivity(context, ref),
                  ),
                  ListTile(
                    leading: const Icon(Icons.label_outline),
                    title: const Text('Categories'),
                    subtitle: Text('${l.categories.length} categories'),
                    trailing: const Icon(Icons.add),
                    onTap: () => _addCategory(context, ref),
                  ),
                ],
              ),
            ),
            const SectionHeader(
              'Backup',
              subtitle: 'Everything: accounts, opening balances, projects, stock and transactions',
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.save_alt),
                    title: const Text('Save backup to device'),
                    subtitle: const Text('Choose a folder or Google Drive'),
                    onTap: () => saveBackupToDevice(context, ref),
                  ),
                  ListTile(
                    leading: const Icon(Icons.share_outlined),
                    title: const Text('Share backup'),
                    subtitle: const Text(
                      'Send the file to email or another app',
                    ),
                    onTap: () => shareBackup(context, ref),
                  ),
                  ListTile(
                    leading: const Icon(Icons.restore),
                    title: const Text('Restore from backup'),
                    subtitle: const Text(
                      'Checks the file and asks before replacing anything',
                    ),
                    onTap: () => restoreBackup(context, ref),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Backups are plain JSON and not encrypted. Keep them somewhere private.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SectionHeader(
              'Demo mode',
              subtitle: 'For portfolio screenshots',
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.science_outlined),
                    title: const Text('Use demo data'),
                    subtitle: const Text(
                      'Opens a separate set of sample books. Your real data is not touched.',
                    ),
                    value: demo,
                    onChanged: (on) => _setDemo(context, ref, on),
                  ),
                  if (demo)
                    ListTile(
                      leading: const Icon(Icons.refresh),
                      title: const Text('Reset demo data'),
                      onTap: () async {
                        final repo = ref.read(repositoryProvider);
                        await repo.resetToEmpty();
                        await seedDemoData(repo);
                        if (context.mounted) {
                          showMessage(context, 'Demo data reset');
                        }
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'Pesa Ledger · offline, data stays on this phone',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setDemo(BuildContext context, WidgetRef ref, bool on) async {
    await ref.read(demoModeProvider.notifier).set(on);
    if (!on) return;
    final repo = ref.read(repositoryProvider);
    final ledger = await repo.loadLedger();
    if (ledger.accounts.isEmpty) await seedDemoData(repo);
  }

  Future<void> _editAccount(
    BuildContext context,
    WidgetRef ref,
    Account? account,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AccountDialog(account: account),
    );
  }

  Future<void> _addActivity(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    var business = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('New activity'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Business activity'),
                value: business,
                onChanged: (v) => set(() => business = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await _run(
        context,
        () => ref
            .read(repositoryProvider)
            .addActivity(name.text, isBusiness: business),
      );
    }
  }

  Future<void> _addCategory(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    var direction = CategoryDirection.moneyOut;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('New category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<CategoryDirection>(
                segments: const [
                  ButtonSegment(
                    value: CategoryDirection.moneyIn,
                    label: Text('Money in'),
                  ),
                  ButtonSegment(
                    value: CategoryDirection.moneyOut,
                    label: Text('Money out'),
                  ),
                ],
                selected: {direction},
                onSelectionChanged: (s) => set(() => direction = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await _run(
        context,
        () => ref.read(repositoryProvider).addCategory(name.text, direction),
      );
    }
  }

  Future<void> _run(
    BuildContext context,
    Future<Object?> Function() action,
  ) async {
    try {
      await action();
    } on LedgerException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }
}

class _AccountDialog extends ConsumerStatefulWidget {
  const _AccountDialog({this.account});

  final Account? account;

  @override
  ConsumerState<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<_AccountDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account?.name ?? '');
  late final _opening = TextEditingController(
    text: widget.account == null
        ? ''
        : formatMinorForInput(widget.account!.openingBalanceMinor),
  );
  late AccountKind _kind = widget.account?.kind ?? AccountKind.bank;
  late bool _archived = widget.account?.archived ?? false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    final opening = _opening.text.trim().isEmpty
        ? 0
        : parseKshToMinor(_opening.text)!;
    try {
      if (widget.account == null) {
        await repo.addAccount(OpeningAccountInput(_name.text, _kind, opening));
      } else {
        await repo.updateAccount(
          widget.account!.id,
          name: _name.text,
          openingBalanceMinor: opening,
          archived: _archived,
        );
      }
      if (mounted) Navigator.pop(context);
    } on LedgerException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.account == null;
    final Ledger? ledger = ref.watch(ledgerProvider).value;
    final used =
        !isNew &&
        (ledger?.txns.any(
              (t) =>
                  t.accountId == widget.account!.id ||
                  t.toAccountId == widget.account!.id,
            ) ??
            false);
    return AlertDialog(
      title: Text(isNew ? 'Add account' : 'Edit account'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => validateRequiredText(v, 'a name'),
              ),
              const SizedBox(height: 12),
              if (isNew) ...[
                DropdownButtonFormField<AccountKind>(
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                      value: AccountKind.mpesa,
                      child: Text('Mobile money'),
                    ),
                    DropdownMenuItem(
                      value: AccountKind.bank,
                      child: Text('Bank'),
                    ),
                    DropdownMenuItem(
                      value: AccountKind.cash,
                      child: Text('Cash'),
                    ),
                    DropdownMenuItem(
                      value: AccountKind.other,
                      child: Text('Other'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _kind = v ?? _kind),
                ),
                const SizedBox(height: 12),
              ],
              MoneyField(
                controller: _opening,
                label: 'Opening balance',
                allowZero: true,
                required: false,
                helperText: used
                    ? 'Changing this shifts the current balance by the same amount'
                    : null,
              ),
              if (!isNew)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hide from pickers'),
                  subtitle: const Text('History and balance are kept'),
                  value: _archived,
                  onChanged: (v) => setState(() => _archived = v),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
