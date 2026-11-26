import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/ledger_repository.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../ui/common.dart';
import '../../ui/money_field.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _accounts = const [
    ('M-Pesa', AccountKind.mpesa),
    ('Bank', AccountKind.bank),
    ('Cash', AccountKind.cash),
  ];
  late final _controllers = [
    for (final _ in _accounts) TextEditingController(),
  ];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({required bool zero}) async {
    if (_saving) return;
    if (!zero && !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).createOpeningAccounts([
        for (var i = 0; i < _accounts.length; i++)
          OpeningAccountInput(
            _accounts[i].$1,
            _accounts[i].$2,
            zero
                ? 0
                : (parseKshToMinor(
                        _controllers[i].text.isEmpty
                            ? '0'
                            : _controllers[i].text,
                      ) ??
                      0),
          ),
      ]);
    } on LedgerException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 24),
              Icon(
                Icons.account_balance_wallet,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Welcome to Pesa Ledger',
                style: t.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'How much do you have in each account today? '
                'These opening balances are not counted as income.',
                style: t.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              for (var i = 0; i < _accounts.length; i++) ...[
                MoneyField(
                  controller: _controllers[i],
                  label: '${_accounts[i].$1} balance',
                  icon: accountIcon(_accounts[i].$2),
                  allowZero: true,
                  required: false,
                  helperText: i == 0 ? 'Leave blank for zero' : null,
                ),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : () => _save(zero: false),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: const Text('Save opening balances'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : () => _save(zero: true),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('Start at zero'),
              ),
              const SizedBox(height: 8),
              Text(
                'You can rename accounts, add more (e.g. a second bank) and '
                'adjust opening balances later in Settings.',
                style: t.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
