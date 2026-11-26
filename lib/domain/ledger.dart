/// Pure financial calculations. Everything here is a function of the data
/// passed in, so it is easy to test and has no Flutter or database imports.
library;

import '../core/dates.dart';
import 'models.dart';

/// An immutable snapshot of all records, with lookups and calculations.
class Ledger {
  Ledger({
    required List<Account> accounts,
    required List<Activity> activities,
    required List<Category> categories,
    required List<Txn> txns,
    required List<StockBatch> batches,
    required List<SaleLine> saleLines,
  }) : accounts = List.unmodifiable(accounts),
       activities = List.unmodifiable(activities),
       categories = List.unmodifiable(categories),
       txns = List.unmodifiable(txns),
       batches = List.unmodifiable(batches),
       saleLines = List.unmodifiable(saleLines),
       accountById = {for (final a in accounts) a.id: a},
       activityById = {for (final a in activities) a.id: a},
       categoryById = {for (final c in categories) c.id: c},
       txnById = {for (final t in txns) t.id: t},
       batchById = {for (final b in batches) b.id: b};

  final List<Account> accounts;
  final List<Activity> activities;
  final List<Category> categories;
  final List<Txn> txns;
  final List<StockBatch> batches;
  final List<SaleLine> saleLines;

  final Map<int, Account> accountById;
  final Map<int, Activity> activityById;
  final Map<int, Category> categoryById;
  final Map<int, Txn> txnById;
  final Map<int, StockBatch> batchById;

  // ---------------------------------------------------------------------------
  // Balances
  // ---------------------------------------------------------------------------

  /// Current balance of every account: opening balance plus the effect of
  /// every transaction. Balances are always derived, never stored, so they
  /// cannot drift out of sync with the history.
  late final Map<int, int> balances = () {
    final result = {for (final a in accounts) a.id: a.openingBalanceMinor};
    for (final t in txns) {
      accountEffects(t).forEach((accountId, delta) {
        result[accountId] = (result[accountId] ?? 0) + delta;
      });
    }
    return Map<int, int>.unmodifiable(result);
  }();

  int balanceOf(int accountId) => balances[accountId] ?? 0;

  int get totalBalance => balances.values.fold(0, (a, b) => a + b);

  // ---------------------------------------------------------------------------
  // Stock
  // ---------------------------------------------------------------------------

  late final Map<int, int> _soldByBatch = () {
    final result = <int, int>{};
    for (final line in saleLines) {
      result[line.batchId] = (result[line.batchId] ?? 0) + line.quantity;
    }
    return result;
  }();

  int soldQuantity(int batchId) => _soldByBatch[batchId] ?? 0;

  int remainingQuantity(int batchId) {
    final batch = batchById[batchId];
    if (batch == null) return 0;
    return batch.quantity - soldQuantity(batchId);
  }

  /// Batches that still have units to sell, oldest purchase first.
  List<StockBatch> get batchesInStock {
    final list = batches.where((b) => remainingQuantity(b.id) > 0).toList();
    list.sort((a, b) {
      final da = txnById[a.txnId]?.date ?? '';
      final db = txnById[b.txnId]?.date ?? '';
      final c = da.compareTo(db);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  StockBatch? batchForPurchase(int txnId) {
    for (final b in batches) {
      if (b.txnId == txnId) return b;
    }
    return null;
  }

  List<SaleLine> linesForSale(int txnId) =>
      saleLines.where((l) => l.txnId == txnId).toList();

  List<SaleLine> linesForBatch(int batchId) =>
      saleLines.where((l) => l.batchId == batchId).toList();

  /// Value of unsold stock at cost.
  int get stockOnHandAtCostMinor => batches.fold(
    0,
    (sum, b) => sum + remainingQuantity(b.id) * b.unitCostMinor,
  );

  // ---------------------------------------------------------------------------
  // Monthly figures
  // ---------------------------------------------------------------------------

  /// Transactions in [month] matching the optional filters, newest first.
  List<Txn> txnsIn(Month month, {int? activityId, int? accountId}) {
    final list = txns.where((t) {
      if (!month.containsIso(t.date)) return false;
      if (activityId != null && t.activityId != activityId) return false;
      if (accountId != null &&
          t.accountId != accountId &&
          t.toAccountId != accountId) {
        return false;
      }
      return true;
    }).toList();
    list.sort(compareNewestFirst);
    return list;
  }

  MonthSummary summarize(Month month, {int? activityId, int? accountId}) {
    final items = <FlowItem>[];
    for (final t in txnsIn(
      month,
      activityId: activityId,
      accountId: accountId,
    )) {
      items.addAll(flowItems(t));
    }
    // An account filter only counts flows on that account. A transfer fee is
    // always charged to the source account.
    final filtered = accountId == null
        ? items
        : items.where((i) => i.txn.accountId == accountId).toList();

    final saleTxnIds = filtered
        .where((i) => i.txn.type == TxnType.sale)
        .map((i) => i.txn.id)
        .toSet();
    var revenue = 0;
    var cost = 0;
    for (final line in saleLines) {
      if (!saleTxnIds.contains(line.txnId)) continue;
      revenue += line.revenueMinor;
      cost += line.quantity * (batchById[line.batchId]?.unitCostMinor ?? 0);
    }

    return MonthSummary(
      month: month,
      items: List.unmodifiable(filtered),
      salesRevenueMinor: revenue,
      costOfUnitsSoldMinor: cost,
      saleTxnIds: saleTxnIds,
      isBusinessActivity: (id) =>
          id != null && (activityById[id]?.isBusiness ?? false),
    );
  }

  /// Splits a transaction into money-in and money-out items for reports.
  /// Transfers produce only their fee; the moved amount is internal.
  List<FlowItem> flowItems(Txn t) {
    switch (t.type) {
      case TxnType.income:
      case TxnType.sale:
        return [
          FlowItem(t, FlowDirection.moneyIn, t.amountMinor, t.categoryId),
        ];
      case TxnType.expense:
      case TxnType.stockPurchase:
        return [
          FlowItem(t, FlowDirection.moneyOut, t.amountMinor, t.categoryId),
        ];
      case TxnType.transfer:
        if (t.feeMinor <= 0) return const [];
        return [
          FlowItem(
            t,
            FlowDirection.moneyOut,
            t.feeMinor,
            transferFeeCategoryId,
          ),
        ];
    }
  }

  int? get transferFeeCategoryId {
    for (final c in categories) {
      if (c.systemKey == SystemCategory.transactionFees) return c.id;
    }
    return null;
  }

  Category? categoryByKey(String key) {
    for (final c in categories) {
      if (c.systemKey == key) return c;
    }
    return null;
  }

  /// Most recent transactions first.
  List<Txn> recent([int limit = 30]) {
    final list = [...txns]..sort(compareNewestFirst);
    return list.take(limit).toList();
  }

  /// All transactions tagged with [project], newest first.
  List<Txn> txnsForProject(String project) {
    final key = project.trim().toLowerCase();
    final list =
        txns
            .where((t) => (t.project ?? '').trim().toLowerCase() == key)
            .toList()
          ..sort(compareNewestFirst);
    return list;
  }

  /// Distinct project names, for autocomplete.
  List<String> get projectNames {
    final seen = <String, String>{};
    for (final t in txns) {
      final p = t.project?.trim();
      if (p == null || p.isEmpty) continue;
      seen.putIfAbsent(p.toLowerCase(), () => p);
    }
    return seen.values.toList()..sort();
  }

  static int compareNewestFirst(Txn a, Txn b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.id.compareTo(a.id);
  }
}

/// How a transaction changes each account's balance.
Map<int, int> accountEffects(Txn t) {
  switch (t.type) {
    case TxnType.income:
    case TxnType.sale:
      return {t.accountId: t.amountMinor};
    case TxnType.expense:
    case TxnType.stockPurchase:
      return {t.accountId: -t.amountMinor};
    case TxnType.transfer:
      final to = t.toAccountId!;
      return {t.accountId: -(t.amountMinor + t.feeMinor), to: t.amountMinor};
  }
}

enum FlowDirection { moneyIn, moneyOut }

/// One contribution to monthly money in or money out.
class FlowItem {
  const FlowItem(this.txn, this.direction, this.amountMinor, this.categoryId);

  final Txn txn;
  final FlowDirection direction;
  final int amountMinor;
  final int? categoryId;
}

class MonthSummary {
  MonthSummary({
    required this.month,
    required this.items,
    required this.salesRevenueMinor,
    required this.costOfUnitsSoldMinor,
    required this.saleTxnIds,
    required bool Function(int? activityId) isBusinessActivity,
  }) : _isBusiness = isBusinessActivity;

  final Month month;
  final List<FlowItem> items;
  final int salesRevenueMinor;
  final int costOfUnitsSoldMinor;
  final Set<int> saleTxnIds;
  final bool Function(int?) _isBusiness;

  Iterable<FlowItem> get _in =>
      items.where((i) => i.direction == FlowDirection.moneyIn);
  Iterable<FlowItem> get _out =>
      items.where((i) => i.direction == FlowDirection.moneyOut);

  int get moneyInMinor => _in.fold(0, (s, i) => s + i.amountMinor);
  int get moneyOutMinor => _out.fold(0, (s, i) => s + i.amountMinor);
  int get netCashFlowMinor => moneyInMinor - moneyOutMinor;

  int get grossProfitMinor => salesRevenueMinor - costOfUnitsSoldMinor;

  /// Money in grouped by activity (the source of the money).
  Map<int?, int> get moneyInByActivity => _group(_in, (i) => i.txn.activityId);

  /// Money in grouped by category (deposit, final payment, salary...).
  Map<int?, int> get moneyInByCategory => _group(_in, (i) => i.categoryId);

  /// Money out grouped by category.
  Map<int?, int> get moneyOutByCategory => _group(_out, (i) => i.categoryId);

  int get businessSpendingMinor => _out
      .where((i) => _isBusiness(i.txn.activityId))
      .fold(0, (s, i) => s + i.amountMinor);

  int get personalSpendingMinor => moneyOutMinor - businessSpendingMinor;

  List<FlowItem> itemsWhere(bool Function(FlowItem) test) =>
      items.where(test).toList();

  static Map<int?, int> _group(
    Iterable<FlowItem> items,
    int? Function(FlowItem) key,
  ) {
    final result = <int?, int>{};
    for (final i in items) {
      final k = key(i);
      result[k] = (result[k] ?? 0) + i.amountMinor;
    }
    final entries = result.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }
}
