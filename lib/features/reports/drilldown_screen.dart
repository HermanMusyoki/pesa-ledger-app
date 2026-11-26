import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../ui/common.dart';
import '../transactions/txn_presenter.dart';
import '../transactions/txn_tile.dart';

/// The transactions behind a report total. Recomputed live, so edits and
/// deletes made from here are reflected immediately.
class DrilldownScreen extends ConsumerWidget {
  const DrilldownScreen({
    super.key,
    required this.title,
    required this.items,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<FlowItem> Function(Ledger) items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ledgerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            if (subtitle != null)
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (l) {
          final list = items(l)
            ..sort((a, b) => Ledger.compareNewestFirst(a.txn, b.txn));
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.search_off,
              title: 'No transactions',
            );
          }
          final inTotal = list
              .where((i) => i.direction == FlowDirection.moneyIn)
              .fold(0, (s, i) => s + i.amountMinor);
          final outTotal = list
              .where((i) => i.direction == FlowDirection.moneyOut)
              .fold(0, (s, i) => s + i.amountMinor);
          final sales = list.where((i) => i.txn.type == TxnType.sale).toList();
          final p = TxnPresenter(l);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${list.length} ${list.length == 1 ? 'entry' : 'entries'}',
                      ),
                      if (inTotal > 0)
                        AmountText(inTotal, tone: AmountTone.moneyIn),
                      if (outTotal > 0)
                        AmountText(outTotal, tone: AmountTone.moneyOut),
                      if (sales.length == list.length && sales.isNotEmpty)
                        Text(
                          'Gross profit: ${formatKsh(sales.fold(0, (s, i) => s + (p.saleProfit(i.txn) ?? 0)))}',
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final i in list)
                      TxnTile(
                        txn: i.txn,
                        ledger: l,
                        amountOverride: i.txn.type == TxnType.transfer
                            ? i.amountMinor
                            : null,
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
