import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../domain/ledger.dart';
import '../../ui/common.dart';
import '../settings/settings_screen.dart';
import '../transactions/add_transaction_screen.dart';
import '../transactions/txn_presenter.dart';
import '../transactions/txn_tile.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ledgerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pesa Ledger'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (ledger) => _HomeBody(ledger: ledger),
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.ledger});

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final month = Month.of(DateTime.now());
    final summary = ledger.summarize(month);
    final recent = ledger.recent(20);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final visibleAccounts = ledger.accounts
        .where((a) => !a.archived || ledger.balanceOf(a.id) != 0)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        const SectionHeader(
          'Current balances',
          subtitle: 'What you have right now',
        ),
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total balance',
                  style: t.labelLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
                AmountText(
                  ledger.totalBalance,
                  style: t.headlineMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                for (final a in visibleAccounts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          accountIcon(a.kind),
                          size: 20,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            a.name,
                            style: t.bodyLarge?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        AmountText(
                          ledger.balanceOf(a.id),
                          style: t.titleMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (ledger.stockOnHandAtCostMinor > 0) ...[
                  const Divider(height: 20),
                  Row(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 20,
                        color: scheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Unsold stock (at cost, not in total)',
                          style: t.bodyMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      AmountText(
                        ledger.stockOnHandAtCostMinor,
                        style: t.bodyLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        SectionHeader(
          'This month',
          subtitle: '${monthLabel(month)} · flows, not balances',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              children: [
                _Figure(
                  label: 'Money in',
                  minor: summary.moneyInMinor,
                  tone: AmountTone.moneyIn,
                ),
                _Figure(
                  label: 'Money out',
                  minor: summary.moneyOutMinor,
                  tone: AmountTone.moneyOut,
                ),
                _Figure(
                  label: 'Net cash flow',
                  minor: summary.netCashFlowMinor,
                  tone: AmountTone.neutral,
                ),
              ],
            ),
          ),
        ),
        const SectionHeader('Recent transactions'),
        if (recent.isEmpty)
          Card(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions yet',
              message: 'Record money in, money out or a transfer between your accounts.',
              action: FilledButton.tonalIcon(
                onPressed: () => openAddTransaction(context),
                icon: const Icon(Icons.add),
                label: const Text('Add your first transaction'),
              ),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final txn in recent) TxnTile(txn: txn, ledger: ledger),
              ],
            ),
          ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.minor, required this.tone});

  final String label;
  final int minor;
  final AmountTone tone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(label, style: t.labelMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(minor, tone: tone, style: t.titleMedium),
          ),
        ],
      ),
    );
  }
}
