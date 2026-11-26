import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../ui/common.dart';
import 'add_transaction_screen.dart';
import 'txn_presenter.dart';

class TxnTile extends StatelessWidget {
  const TxnTile({
    super.key,
    required this.txn,
    required this.ledger,
    this.amountOverride,
  });

  final Txn txn;
  final Ledger ledger;

  /// Show this amount instead of the transaction amount (e.g. only a fee).
  final int? amountOverride;

  @override
  Widget build(BuildContext context) {
    final p = TxnPresenter(ledger);
    final scheme = Theme.of(context).colorScheme;
    final tone = amountOverride != null && txn.type == TxnType.transfer
        ? AmountTone.moneyOut
        : toneFor(txn.type);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: Icon(p.icon(txn), size: 20),
      ),
      title: Text(p.title(txn), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        p.subtitle(txn),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: AmountText(
        amountOverride ?? txn.amountMinor,
        tone: tone,
        showIcon: false,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: () => showTxnDetails(context, txn.id),
    );
  }
}

Future<void> showTxnDetails(BuildContext context, int txnId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TxnDetailsSheet(txnId: txnId),
  );
}

class _TxnDetailsSheet extends ConsumerWidget {
  const _TxnDetailsSheet({required this.txnId});

  final int txnId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider).value;
    final txn = ledger?.txnById[txnId];
    if (ledger == null || txn == null) {
      return const SizedBox(
        height: 120,
        child: Center(child: Text('This entry was deleted.')),
      );
    }
    final p = TxnPresenter(ledger);
    final t = Theme.of(context).textTheme;
    final rows = <(String, String)>[
      ('Type', p.typeLabel(txn.type)),
      ('Date', longDate(txn.date)),
      if (txn.type == TxnType.transfer) ...[
        ('From', p.accountName(txn.accountId)),
        ('To', p.accountName(txn.toAccountId)),
        if (txn.feeMinor > 0)
          (
            'Fee',
            '${formatKsh(txn.feeMinor)} (from ${p.accountName(txn.accountId)})',
          ),
      ] else
        ('Account', p.accountName(txn.accountId)),
      if (p.activityName(txn.activityId) case final a?) ('Activity', a),
      if (txn.type != TxnType.transfer)
        if (p.categoryName(txn.categoryId) case final c?) ('Category', c),
      ..._stockRows(ledger, txn),
      if (txn.project != null) ('Project', txn.project!),
      if (txn.note != null) ('Note', txn.note!),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.title(txn), style: t.titleLarge),
            const SizedBox(height: 4),
            AmountText(
              txn.amountMinor,
              tone: toneFor(txn.type),
              style: t.headlineSmall,
            ),
            const SizedBox(height: 16),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(
                        label,
                        style: t.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(child: Text(value, style: t.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _confirmDelete(context, ref, ledger, txn),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      openAddTransaction(context, editTxnId: txn.id);
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<(String, String)> _stockRows(Ledger ledger, Txn txn) {
    if (txn.type == TxnType.stockPurchase) {
      final b = ledger.batchForPurchase(txn.id);
      if (b == null) return const [];
      return [
        ('Item', b.itemName),
        ('Quantity', '${b.quantity} @ ${formatKsh(b.unitCostMinor)}'),
        ('In stock', '${ledger.remainingQuantity(b.id)} of ${b.quantity}'),
      ];
    }
    if (txn.type == TxnType.sale) {
      final p = TxnPresenter(ledger);
      return [
        for (final l in ledger.linesForSale(txn.id)) ...[
          ('Item', ledger.batchById[l.batchId]?.itemName ?? '-'),
          ('Quantity', '${l.quantity} @ ${formatKsh(l.unitPriceMinor)}'),
          (
            'Unit cost',
            formatKsh(ledger.batchById[l.batchId]?.unitCostMinor ?? 0),
          ),
        ],
        ('Gross profit', formatKsh(p.saleProfit(txn) ?? 0)),
      ];
    }
    return const [];
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Ledger ledger,
    Txn txn,
  ) async {
    final extra = switch (txn.type) {
      TxnType.sale => ' The units go back into stock.',
      TxnType.transfer => ' Both account balances will be restored.',
      _ => '',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text(
          '${TxnPresenter(ledger).title(txn)} · ${formatKsh(txn.amountMinor)}\n\n'
          'This cannot be undone.$extra',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(repositoryProvider).deleteTxn(txn.id);
      if (context.mounted) {
        Navigator.pop(context);
        showMessage(context, 'Entry deleted');
      }
    } on LedgerException catch (e) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text("Can't delete this yet"),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    }
  }
}
