import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';

/// Human-readable descriptions of transactions for lists and details.
class TxnPresenter {
  const TxnPresenter(this.ledger);

  final Ledger ledger;

  String title(Txn t) {
    switch (t.type) {
      case TxnType.transfer:
        return '${accountName(t.accountId)} to ${accountName(t.toAccountId)}';
      case TxnType.stockPurchase:
        final b = ledger.batchForPurchase(t.id);
        return b == null
            ? 'Stock purchase'
            : 'Bought ${b.quantity} × ${b.itemName}';
      case TxnType.sale:
        final lines = ledger.linesForSale(t.id);
        if (lines.isEmpty) return 'Product sale';
        final l = lines.first;
        return 'Sold ${l.quantity} × ${ledger.batchById[l.batchId]?.itemName ?? 'item'}';
      case TxnType.income:
      case TxnType.expense:
        final note = t.note?.trim();
        if (note != null && note.isNotEmpty) return note;
        return categoryName(t.categoryId) ??
            (t.type == TxnType.income ? 'Money in' : 'Money out');
    }
  }

  /// Date · account · category or project.
  String subtitle(Txn t) {
    final parts = <String>[shortDate(t.date)];
    switch (t.type) {
      case TxnType.transfer:
        parts.add('Transfer');
        if (t.feeMinor > 0) parts.add('fee ${formatKsh(t.feeMinor)}');
      case TxnType.income:
      case TxnType.expense:
        parts.add(accountName(t.accountId));
        final note = t.note?.trim();
        if (note != null && note.isNotEmpty) {
          final c = categoryName(t.categoryId);
          if (c != null) parts.add(c);
        }
      case TxnType.stockPurchase:
      case TxnType.sale:
        parts.add(accountName(t.accountId));
    }
    final project = t.project?.trim();
    if (project != null && project.isNotEmpty) parts.add('#$project');
    return parts.join(' · ');
  }

  IconData icon(Txn t) => switch (t.type) {
    TxnType.income => Icons.south_west,
    TxnType.expense => Icons.north_east,
    TxnType.transfer => Icons.swap_horiz,
    TxnType.stockPurchase => Icons.inventory_2_outlined,
    TxnType.sale => Icons.sell_outlined,
  };

  String typeLabel(TxnType type) => switch (type) {
    TxnType.income => 'Money in',
    TxnType.expense => 'Money out',
    TxnType.transfer => 'Transfer',
    TxnType.stockPurchase => 'Stock purchase',
    TxnType.sale => 'Product sale',
  };

  String accountName(int? id) =>
      ledger.accountById[id]?.name ?? 'Unknown account';
  String? categoryName(int? id) => ledger.categoryById[id]?.name;
  String? activityName(int? id) => ledger.activityById[id]?.name;

  /// Gross profit of a single sale, or null if not a sale.
  int? saleProfit(Txn t) {
    if (t.type != TxnType.sale) return null;
    var profit = 0;
    for (final l in ledger.linesForSale(t.id)) {
      profit +=
          l.revenueMinor -
          l.quantity * (ledger.batchById[l.batchId]?.unitCostMinor ?? 0);
    }
    return profit;
  }
}

String shortDate(String iso) {
  final d = parseIsoDate(iso);
  final today = DateTime.now();
  final t = DateTime(today.year, today.month, today.day);
  final diff = t.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return d.year == t.year
      ? DateFormat('d MMM').format(d)
      : DateFormat('d MMM y').format(d);
}

String longDate(String iso) =>
    DateFormat('EEE, d MMM y').format(parseIsoDate(iso));

String monthLabel(Month m) =>
    DateFormat('MMMM y').format(DateTime(m.year, m.month));
