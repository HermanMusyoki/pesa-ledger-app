/// JSON backup format. Encoding and validation are pure so they can be
/// tested without a device; the repository does the atomic replace.
library;

import 'dart:convert';

import '../../domain/ledger.dart';
import '../../domain/models.dart';

const backupAppId = 'pesa_ledger';

/// Bump when the JSON layout changes. Older formats get a migration in
/// [decodeBackup] rather than being rejected.
const backupFormatVersion = 1;

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A validated backup, ready to restore.
class ParsedBackup {
  const ParsedBackup({required this.ledger, required this.exportedAt});

  final Ledger ledger;
  final DateTime? exportedAt;

  int get accountCount => ledger.accounts.length;
  int get transactionCount => ledger.txns.length;
  int get stockItemCount => ledger.batches.length;
  int get projectCount => ledger.projectNames.length;

  /// First and last transaction dates, or null if there are none.
  (String, String)? get dateRange {
    if (ledger.txns.isEmpty) return null;
    final dates = ledger.txns.map((t) => t.date).toList()..sort();
    return (dates.first, dates.last);
  }
}

String encodeBackup(Ledger ledger, {DateTime? now}) {
  final map = <String, Object?>{
    'app': backupAppId,
    'format': backupFormatVersion,
    'exportedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'accounts': [
      for (final a in ledger.accounts)
        {
          'id': a.id,
          'name': a.name,
          'kind': a.kind.name,
          'openingBalanceMinor': a.openingBalanceMinor,
          'archived': a.archived,
          'sortOrder': a.sortOrder,
        },
    ],
    'activities': [
      for (final a in ledger.activities)
        {
          'id': a.id,
          'name': a.name,
          'isBusiness': a.isBusiness,
          'archived': a.archived,
        },
    ],
    'categories': [
      for (final c in ledger.categories)
        {
          'id': c.id,
          'name': c.name,
          'direction': c.direction.name,
          'systemKey': c.systemKey,
          'archived': c.archived,
        },
    ],
    'transactions': [
      for (final t in ledger.txns)
        {
          'id': t.id,
          'type': t.type.name,
          'date': t.date,
          'amountMinor': t.amountMinor,
          'accountId': t.accountId,
          'toAccountId': t.toAccountId,
          'feeMinor': t.feeMinor,
          'activityId': t.activityId,
          'categoryId': t.categoryId,
          'note': t.note,
          'project': t.project,
        },
    ],
    'stockBatches': [
      for (final b in ledger.batches)
        {
          'id': b.id,
          'txnId': b.txnId,
          'itemName': b.itemName,
          'quantity': b.quantity,
          'unitCostMinor': b.unitCostMinor,
        },
    ],
    'saleLines': [
      for (final l in ledger.saleLines)
        {
          'id': l.id,
          'txnId': l.txnId,
          'batchId': l.batchId,
          'quantity': l.quantity,
          'unitPriceMinor': l.unitPriceMinor,
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(map);
}

/// Parses and fully validates a backup. Throws [BackupFormatException] with a
/// user-readable reason if anything is wrong; nothing is written here.
ParsedBackup decodeBackup(String source) {
  final Object? root;
  try {
    root = jsonDecode(source);
  } on FormatException {
    throw const BackupFormatException('This file is not valid JSON.');
  }
  if (root is! Map<String, Object?>) {
    throw const BackupFormatException('This is not a Pesa Ledger backup.');
  }
  if (root['app'] != backupAppId) {
    throw const BackupFormatException('This is not a Pesa Ledger backup.');
  }
  final format = root['format'];
  if (format is! int) {
    throw const BackupFormatException('The backup format version is missing.');
  }
  if (format > backupFormatVersion) {
    throw const BackupFormatException(
      'This backup was made by a newer version of the app. Update the app first.',
    );
  }

  final r = _Reader();
  final accounts = r.list(
    root,
    'accounts',
    (m) => Account(
      id: r.id(m),
      name: r.text(m, 'name'),
      kind: r.enumValue(m, 'kind', AccountKind.values),
      openingBalanceMinor: r.amount(m, 'openingBalanceMinor', allowZero: true),
      archived: r.boolean(m, 'archived'),
      sortOrder: r.integer(m, 'sortOrder'),
    ),
  );
  final activities = r.list(
    root,
    'activities',
    (m) => Activity(
      id: r.id(m),
      name: r.text(m, 'name'),
      isBusiness: r.boolean(m, 'isBusiness'),
      archived: r.boolean(m, 'archived'),
    ),
  );
  final categories = r.list(
    root,
    'categories',
    (m) => Category(
      id: r.id(m),
      name: r.text(m, 'name'),
      direction: r.enumValue(m, 'direction', CategoryDirection.values),
      systemKey: r.optionalText(m, 'systemKey'),
      archived: r.boolean(m, 'archived'),
    ),
  );
  final txns = r.list(
    root,
    'transactions',
    (m) => Txn(
      id: r.id(m),
      type: r.enumValue(m, 'type', TxnType.values),
      date: r.date(m, 'date'),
      amountMinor: r.amount(m, 'amountMinor'),
      accountId: r.integer(m, 'accountId'),
      toAccountId: r.optionalInt(m, 'toAccountId'),
      feeMinor: r.amount(m, 'feeMinor', allowZero: true),
      activityId: r.optionalInt(m, 'activityId'),
      categoryId: r.optionalInt(m, 'categoryId'),
      note: r.optionalText(m, 'note'),
      project: r.optionalText(m, 'project'),
    ),
  );
  final batches = r.list(
    root,
    'stockBatches',
    (m) => StockBatch(
      id: r.id(m),
      txnId: r.integer(m, 'txnId'),
      itemName: r.text(m, 'itemName'),
      quantity: r.positiveInt(m, 'quantity'),
      unitCostMinor: r.amount(m, 'unitCostMinor'),
    ),
  );
  final lines = r.list(
    root,
    'saleLines',
    (m) => SaleLine(
      id: r.id(m),
      txnId: r.integer(m, 'txnId'),
      batchId: r.integer(m, 'batchId'),
      quantity: r.positiveInt(m, 'quantity'),
      unitPriceMinor: r.amount(m, 'unitPriceMinor'),
    ),
  );

  _unique('account', accounts.map((e) => e.id));
  _unique('activity', activities.map((e) => e.id));
  _unique('category', categories.map((e) => e.id));
  _unique('transaction', txns.map((e) => e.id));
  _unique('stock item', batches.map((e) => e.id));
  _unique('sale line', lines.map((e) => e.id));
  _unique('purchase', batches.map((e) => e.txnId));
  _unique(
    'system category',
    categories.map((c) => c.systemKey).whereType<String>(),
  );

  final ledger = Ledger(
    accounts: accounts,
    activities: activities,
    categories: categories,
    txns: txns,
    batches: batches,
    saleLines: lines,
  );
  _checkReferences(ledger);

  final exportedAt = root['exportedAt'];
  return ParsedBackup(
    ledger: ledger,
    exportedAt: exportedAt is String ? DateTime.tryParse(exportedAt) : null,
  );
}

void _checkReferences(Ledger l) {
  for (final key in [
    SystemCategory.productSale,
    SystemCategory.stockPurchase,
    SystemCategory.transactionFees,
  ]) {
    if (l.categoryByKey(key) == null) {
      throw BackupFormatException(
        'The backup is missing the built-in "$key" category.',
      );
    }
  }
  for (final t in l.txns) {
    String where() => 'Transaction ${t.id} (${t.date})';
    if (!l.accountById.containsKey(t.accountId)) {
      throw BackupFormatException('${where()} refers to a missing account.');
    }
    if (t.activityId != null && !l.activityById.containsKey(t.activityId)) {
      throw BackupFormatException('${where()} refers to a missing activity.');
    }
    if (t.categoryId != null && !l.categoryById.containsKey(t.categoryId)) {
      throw BackupFormatException('${where()} refers to a missing category.');
    }
    if (t.type == TxnType.transfer) {
      if (t.toAccountId == null || !l.accountById.containsKey(t.toAccountId)) {
        throw BackupFormatException(
          '${where()} is a transfer without a valid destination.',
        );
      }
      if (t.toAccountId == t.accountId) {
        throw BackupFormatException(
          '${where()} transfers to the same account.',
        );
      }
    } else if (t.feeMinor != 0 || t.toAccountId != null) {
      throw BackupFormatException(
        '${where()} has transfer fields but is not a transfer.',
      );
    }
  }
  for (final b in l.batches) {
    final t = l.txnById[b.txnId];
    if (t == null || t.type != TxnType.stockPurchase) {
      throw BackupFormatException(
        'Stock item "${b.itemName}" has no matching purchase.',
      );
    }
    if (t.amountMinor != b.totalCostMinor) {
      throw BackupFormatException(
        'Stock item "${b.itemName}" does not match its purchase amount.',
      );
    }
  }
  for (final t in l.txns.where((t) => t.type == TxnType.stockPurchase)) {
    if (l.batchForPurchase(t.id) == null) {
      throw BackupFormatException(
        'Purchase ${t.id} (${t.date}) has no stock details.',
      );
    }
  }
  final saleTotals = <int, int>{};
  for (final line in l.saleLines) {
    final t = l.txnById[line.txnId];
    if (t == null || t.type != TxnType.sale) {
      throw const BackupFormatException('A sale line has no matching sale.');
    }
    if (!l.batchById.containsKey(line.batchId)) {
      throw const BackupFormatException(
        'A sale refers to a missing stock item.',
      );
    }
    saleTotals[line.txnId] = (saleTotals[line.txnId] ?? 0) + line.revenueMinor;
  }
  for (final t in l.txns.where((t) => t.type == TxnType.sale)) {
    if (saleTotals[t.id] != t.amountMinor) {
      throw BackupFormatException(
        'Sale ${t.id} (${t.date}) does not match its stock details.',
      );
    }
  }
  for (final b in l.batches) {
    if (l.remainingQuantity(b.id) < 0) {
      throw BackupFormatException(
        'More "${b.itemName}" units were sold than bought.',
      );
    }
  }
}

void _unique(String label, Iterable<Object> ids) {
  final seen = <Object>{};
  for (final id in ids) {
    if (!seen.add(id)) {
      throw BackupFormatException('The backup has a duplicate $label ($id).');
    }
  }
}

/// Typed field readers that throw readable errors.
class _Reader {
  String _ctx = '';

  List<T> list<T>(
    Map<String, Object?> root,
    String key,
    T Function(Map<String, Object?>) read,
  ) {
    final raw = root[key];
    if (raw is! List) {
      throw BackupFormatException('The backup is missing "$key".');
    }
    final out = <T>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      _ctx = '$key #${i + 1}';
      if (item is! Map<String, Object?>) {
        throw BackupFormatException('$_ctx is not a record.');
      }
      out.add(read(item));
    }
    return out;
  }

  Never _bad(String field, String why) =>
      throw BackupFormatException('$_ctx: "$field" $why.');

  int id(Map<String, Object?> m) => positiveInt(m, 'id');

  int integer(Map<String, Object?> m, String f) {
    final v = m[f];
    if (v is! int) _bad(f, 'must be a whole number');
    return v;
  }

  int positiveInt(Map<String, Object?> m, String f) {
    final v = integer(m, f);
    if (v <= 0) _bad(f, 'must be more than zero');
    return v;
  }

  int? optionalInt(Map<String, Object?> m, String f) {
    final v = m[f];
    if (v == null) return null;
    if (v is! int) _bad(f, 'must be a whole number');
    return v;
  }

  int amount(Map<String, Object?> m, String f, {bool allowZero = false}) {
    final v = m[f];
    // Doubles are rejected outright: money is always integer minor units.
    if (v is! int) _bad(f, 'must be a whole number of cents');
    if (v < 0 || (!allowZero && v == 0)) _bad(f, 'is not a valid amount');
    return v;
  }

  bool boolean(Map<String, Object?> m, String f) {
    final v = m[f];
    if (v is! bool) _bad(f, 'must be true or false');
    return v;
  }

  String text(Map<String, Object?> m, String f) {
    final v = m[f];
    if (v is! String || v.trim().isEmpty) _bad(f, 'is missing');
    return v;
  }

  String? optionalText(Map<String, Object?> m, String f) {
    final v = m[f];
    if (v == null) return null;
    if (v is! String) _bad(f, 'must be text');
    return v;
  }

  String date(Map<String, Object?> m, String f) {
    final v = text(m, f);
    final ok =
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) &&
        DateTime.tryParse(v) != null;
    if (!ok) _bad(f, 'is not a date (YYYY-MM-DD)');
    return v;
  }

  T enumValue<T extends Enum>(
    Map<String, Object?> m,
    String f,
    List<T> values,
  ) {
    final v = m[f];
    for (final e in values) {
      if (e.name == v) return e;
    }
    _bad(f, 'has an unknown value "$v"');
  }
}
