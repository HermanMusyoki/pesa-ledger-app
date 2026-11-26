import 'package:drift/drift.dart';

import '../domain/ledger.dart';
import '../domain/models.dart';
import '../domain/validation.dart';
import 'database.dart';
import 'seed.dart';

/// Income or expense entry.
class MoneyEntryInput {
  const MoneyEntryInput({
    required this.type,
    required this.date,
    required this.amountMinor,
    required this.accountId,
    required this.activityId,
    required this.categoryId,
    this.note,
    this.project,
  });

  final TxnType type;
  final String date;
  final int amountMinor;
  final int accountId;
  final int activityId;
  final int categoryId;
  final String? note;
  final String? project;
}

class TransferInput {
  const TransferInput({
    required this.date,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amountMinor,
    this.feeMinor = 0,
    this.activityId,
    this.note,
  });

  final String date;
  final int fromAccountId;
  final int toAccountId;
  final int amountMinor;
  final int feeMinor;

  /// Activity the fee is charged to (personal or business).
  final int? activityId;
  final String? note;
}

class PurchaseInput {
  const PurchaseInput({
    required this.date,
    required this.itemName,
    required this.quantity,
    required this.unitCostMinor,
    required this.accountId,
    required this.activityId,
    this.note,
    this.project,
  });

  final String date;
  final String itemName;
  final int quantity;
  final int unitCostMinor;
  final int accountId;
  final int activityId;
  final String? note;
  final String? project;
}

class SaleInput {
  const SaleInput({
    required this.date,
    required this.batchId,
    required this.quantity,
    required this.unitPriceMinor,
    required this.accountId,
    required this.activityId,
    this.note,
    this.project,
  });

  final String date;
  final int batchId;
  final int quantity;
  final int unitPriceMinor;
  final int accountId;
  final int activityId;
  final String? note;
  final String? project;
}

class OpeningAccountInput {
  const OpeningAccountInput(this.name, this.kind, this.openingBalanceMinor);

  final String name;
  final AccountKind kind;
  final int openingBalanceMinor;
}

/// All reads and writes. Every write that touches more than one row runs in a
/// single database transaction so history, balances and stock stay
/// consistent even if the app is killed mid-save.
class LedgerRepository {
  LedgerRepository(this.db);

  final AppDatabase db;

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  Future<Ledger> loadLedger() async {
    final accounts =
        await (db.select(db.accounts)..orderBy([
              (a) => OrderingTerm(expression: a.sortOrder),
              (a) => OrderingTerm(expression: a.id),
            ]))
            .get();
    final activities = await db.select(db.activities).get();
    final categories = await db.select(db.categories).get();
    final txns = await db.select(db.txns).get();
    final batches = await db.select(db.stockBatches).get();
    final lines = await db.select(db.saleLines).get();
    return Ledger(
      accounts: accounts.map(_account).toList(),
      activities: activities.map(_activity).toList(),
      categories: categories.map(_category).toList(),
      txns: txns.map(_txn).toList(),
      batches: batches.map(_batch).toList(),
      saleLines: lines.map(_line).toList(),
    );
  }

  /// Emits a fresh [Ledger] now and after every change to any table.
  Stream<Ledger> watchLedger() async* {
    yield await loadLedger();
    await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables([
        db.accounts,
        db.activities,
        db.categories,
        db.txns,
        db.stockBatches,
        db.saleLines,
      ]),
    )) {
      yield await loadLedger();
    }
  }

  // ---------------------------------------------------------------------------
  // Accounts
  // ---------------------------------------------------------------------------

  Future<void> createOpeningAccounts(List<OpeningAccountInput> inputs) async {
    await db.transaction(() async {
      final existing = await db.select(db.accounts).get();
      if (existing.isNotEmpty) {
        throw const LedgerException('Accounts are already set up.');
      }
      var order = 0;
      for (final input in inputs) {
        _check(validateRequiredText(input.name, 'an account name'));
        _check(
          validateAmount(
            input.openingBalanceMinor,
            label: 'Opening balance',
            allowZero: true,
          ),
        );
        await db
            .into(db.accounts)
            .insert(
              AccountsCompanion.insert(
                name: input.name.trim(),
                kind: input.kind,
                openingBalanceMinor: Value(input.openingBalanceMinor),
                sortOrder: Value(order++),
              ),
            );
      }
    });
  }

  Future<int> addAccount(OpeningAccountInput input) async {
    _check(validateRequiredText(input.name, 'an account name'));
    _check(
      validateAmount(
        input.openingBalanceMinor,
        label: 'Opening balance',
        allowZero: true,
      ),
    );
    final count = await db.select(db.accounts).get().then((r) => r.length);
    return db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: input.name.trim(),
            kind: input.kind,
            openingBalanceMinor: Value(input.openingBalanceMinor),
            sortOrder: Value(count),
          ),
        );
  }

  Future<void> updateAccount(
    int id, {
    required String name,
    required int openingBalanceMinor,
    bool archived = false,
  }) async {
    _check(validateRequiredText(name, 'an account name'));
    _check(
      validateAmount(
        openingBalanceMinor,
        label: 'Opening balance',
        allowZero: true,
      ),
    );
    await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        name: Value(name.trim()),
        openingBalanceMinor: Value(openingBalanceMinor),
        archived: Value(archived),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Activities and categories
  // ---------------------------------------------------------------------------

  Future<int> addActivity(String name, {required bool isBusiness}) async {
    _check(validateRequiredText(name, 'an activity name'));
    return db
        .into(db.activities)
        .insert(
          ActivitiesCompanion.insert(name: name.trim(), isBusiness: isBusiness),
        );
  }

  Future<int> addCategory(String name, CategoryDirection direction) async {
    _check(validateRequiredText(name, 'a category name'));
    return db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(name: name.trim(), direction: direction),
        );
  }

  // ---------------------------------------------------------------------------
  // Income and expenses
  // ---------------------------------------------------------------------------

  Future<int> saveMoneyEntry(MoneyEntryInput input, {int? editId}) async {
    if (input.type != TxnType.income && input.type != TxnType.expense) {
      throw ArgumentError(
        'Use savePurchase/saveSale/saveTransfer for ${input.type}',
      );
    }
    _check(validateAmount(input.amountMinor));
    return db.transaction(() async {
      await _requireAccount(input.accountId);
      await _requireActivity(input.activityId);
      final category = await _requireCategory(input.categoryId);
      final wanted = input.type == TxnType.income
          ? CategoryDirection.moneyIn
          : CategoryDirection.moneyOut;
      if (category.direction != wanted) {
        throw const LedgerException(
          'That category is for the other direction.',
        );
      }
      if (category.systemKey == SystemCategory.productSale ||
          category.systemKey == SystemCategory.stockPurchase) {
        throw const LedgerException(
          'Use the stock form to record product purchases and sales.',
        );
      }
      final companion = TxnsCompanion(
        type: Value(input.type),
        date: Value(input.date),
        amountMinor: Value(input.amountMinor),
        accountId: Value(input.accountId),
        toAccountId: const Value(null),
        feeMinor: const Value(0),
        activityId: Value(input.activityId),
        categoryId: Value(input.categoryId),
        note: Value(_clean(input.note)),
        project: Value(_clean(input.project)),
      );
      if (editId == null) return db.into(db.txns).insert(companion);
      await _requireTxnOfType(editId, {input.type});
      await (db.update(
        db.txns,
      )..where((t) => t.id.equals(editId))).write(companion);
      return editId;
    });
  }

  // ---------------------------------------------------------------------------
  // Transfers
  // ---------------------------------------------------------------------------

  Future<int> saveTransfer(TransferInput input, {int? editId}) async {
    _check(validateTransferAccounts(input.fromAccountId, input.toAccountId));
    _check(validateAmount(input.amountMinor));
    _check(validateAmount(input.feeMinor, label: 'Fee', allowZero: true));
    return db.transaction(() async {
      await _requireAccount(input.fromAccountId);
      await _requireAccount(input.toAccountId);
      if (input.activityId != null) await _requireActivity(input.activityId!);
      final feeCategory =
          await (db.select(db.categories)..where(
                (c) => c.systemKey.equals(SystemCategory.transactionFees),
              ))
              .getSingleOrNull();
      final companion = TxnsCompanion(
        type: const Value(TxnType.transfer),
        date: Value(input.date),
        amountMinor: Value(input.amountMinor),
        accountId: Value(input.fromAccountId),
        toAccountId: Value(input.toAccountId),
        feeMinor: Value(input.feeMinor),
        activityId: Value(input.activityId),
        categoryId: Value(input.feeMinor > 0 ? feeCategory?.id : null),
        note: Value(_clean(input.note)),
        project: const Value(null),
      );
      if (editId == null) return db.into(db.txns).insert(companion);
      await _requireTxnOfType(editId, {TxnType.transfer});
      await (db.update(
        db.txns,
      )..where((t) => t.id.equals(editId))).write(companion);
      return editId;
    });
  }

  // ---------------------------------------------------------------------------
  // Stock purchases
  // ---------------------------------------------------------------------------

  Future<int> savePurchase(PurchaseInput input, {int? editId}) async {
    _check(validateRequiredText(input.itemName, 'the item name'));
    _check(validateQuantity(input.quantity));
    _check(validateAmount(input.unitCostMinor, label: 'Unit cost'));
    final total = input.quantity * input.unitCostMinor;
    _check(validateAmount(total, label: 'Total cost'));
    return db.transaction(() async {
      await _requireAccount(input.accountId);
      await _requireActivity(input.activityId);
      final category =
          await (db.select(
                db.categories,
              )..where((c) => c.systemKey.equals(SystemCategory.stockPurchase)))
              .getSingle();
      final companion = TxnsCompanion(
        type: const Value(TxnType.stockPurchase),
        date: Value(input.date),
        amountMinor: Value(total),
        accountId: Value(input.accountId),
        toAccountId: const Value(null),
        feeMinor: const Value(0),
        activityId: Value(input.activityId),
        categoryId: Value(category.id),
        note: Value(_clean(input.note)),
        project: Value(_clean(input.project)),
      );

      if (editId == null) {
        final txnId = await db.into(db.txns).insert(companion);
        await db
            .into(db.stockBatches)
            .insert(
              StockBatchesCompanion.insert(
                txnId: txnId,
                itemName: input.itemName.trim(),
                quantity: input.quantity,
                unitCostMinor: input.unitCostMinor,
              ),
            );
        return txnId;
      }

      await _requireTxnOfType(editId, {TxnType.stockPurchase});
      final batch = await (db.select(
        db.stockBatches,
      )..where((b) => b.txnId.equals(editId))).getSingle();
      final sold = await _soldQuantity(batch.id);
      if (input.quantity < sold) {
        throw LedgerException(
          'You have already sold $sold ${_units(sold)} from this purchase, '
          'so the quantity cannot be lower than $sold. '
          'Edit or delete those sales first.',
        );
      }
      if (sold > 0) {
        final saleIds =
            (await (db.select(
                  db.saleLines,
                )..where((l) => l.batchId.equals(batch.id))).get())
                .map((l) => l.txnId)
                .toSet();
        final sales = await (db.select(
          db.txns,
        )..where((t) => t.id.isIn(saleIds))).get();
        final earliest = sales
            .map((t) => t.date)
            .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
        if (input.date.compareTo(earliest) > 0) {
          throw LedgerException(
            'Some of this stock was sold on $earliest, so the purchase date '
            'cannot be later than that.',
          );
        }
      }
      await (db.update(
        db.txns,
      )..where((t) => t.id.equals(editId))).write(companion);
      await (db.update(
        db.stockBatches,
      )..where((b) => b.id.equals(batch.id))).write(
        StockBatchesCompanion(
          itemName: Value(input.itemName.trim()),
          quantity: Value(input.quantity),
          unitCostMinor: Value(input.unitCostMinor),
        ),
      );
      return editId;
    });
  }

  // ---------------------------------------------------------------------------
  // Sales
  // ---------------------------------------------------------------------------

  Future<int> saveSale(SaleInput input, {int? editId}) async {
    _check(validateQuantity(input.quantity));
    _check(validateAmount(input.unitPriceMinor, label: 'Selling price'));
    final total = input.quantity * input.unitPriceMinor;
    _check(validateAmount(total, label: 'Sale total'));
    return db.transaction(() async {
      await _requireAccount(input.accountId);
      await _requireActivity(input.activityId);
      final batch = await (db.select(
        db.stockBatches,
      )..where((b) => b.id.equals(input.batchId))).getSingleOrNull();
      if (batch == null) {
        throw const LedgerException('That stock item no longer exists.');
      }
      final purchase = await (db.select(
        db.txns,
      )..where((t) => t.id.equals(batch.txnId))).getSingle();
      if (input.date.compareTo(purchase.date) < 0) {
        throw LedgerException(
          'The sale date is before this stock was bought (${purchase.date}).',
        );
      }

      var soldElsewhere = await _soldQuantity(batch.id);
      if (editId != null) {
        await _requireTxnOfType(editId, {TxnType.sale});
        final ownLines =
            await (db.select(db.saleLines)..where(
                  (l) => l.txnId.equals(editId) & l.batchId.equals(batch.id),
                ))
                .get();
        soldElsewhere -= ownLines.fold<int>(0, (s, l) => s + l.quantity);
      }
      final available = batch.quantity - soldElsewhere;
      if (input.quantity > available) {
        throw LedgerException(
          available <= 0
              ? '${batch.itemName} is out of stock.'
              : 'Only $available ${_units(available)} of ${batch.itemName} '
                    '${available == 1 ? 'is' : 'are'} left in this batch.',
        );
      }

      final category =
          await (db.select(db.categories)
                ..where((c) => c.systemKey.equals(SystemCategory.productSale)))
              .getSingle();
      final companion = TxnsCompanion(
        type: const Value(TxnType.sale),
        date: Value(input.date),
        amountMinor: Value(total),
        accountId: Value(input.accountId),
        toAccountId: const Value(null),
        feeMinor: const Value(0),
        activityId: Value(input.activityId),
        categoryId: Value(category.id),
        note: Value(_clean(input.note)),
        project: Value(_clean(input.project)),
      );

      final int txnId;
      if (editId == null) {
        txnId = await db.into(db.txns).insert(companion);
      } else {
        txnId = editId;
        await (db.update(
          db.txns,
        )..where((t) => t.id.equals(editId))).write(companion);
        await (db.delete(
          db.saleLines,
        )..where((l) => l.txnId.equals(editId))).go();
      }
      await db
          .into(db.saleLines)
          .insert(
            SaleLinesCompanion.insert(
              txnId: txnId,
              batchId: batch.id,
              quantity: input.quantity,
              unitPriceMinor: input.unitPriceMinor,
            ),
          );
      return txnId;
    });
  }

  // ---------------------------------------------------------------------------
  // Delete
  // ---------------------------------------------------------------------------

  /// Deletes a transaction. Deleting a sale returns its units to stock.
  /// Deleting a stock purchase is blocked while sales depend on it.
  Future<void> deleteTxn(int id) async {
    return db.transaction(() async {
      final txn = await (db.select(
        db.txns,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (txn == null) return;
      switch (txn.type) {
        case TxnType.sale:
          await (db.delete(
            db.saleLines,
          )..where((l) => l.txnId.equals(id))).go();
        case TxnType.stockPurchase:
          final batch = await (db.select(
            db.stockBatches,
          )..where((b) => b.txnId.equals(id))).getSingleOrNull();
          if (batch != null) {
            final sales = await (db.select(
              db.saleLines,
            )..where((l) => l.batchId.equals(batch.id))).get();
            if (sales.isNotEmpty) {
              final count = sales.map((l) => l.txnId).toSet().length;
              throw LedgerException(
                'This purchase has $count ${count == 1 ? 'sale' : 'sales'} '
                'recorded against it. Delete ${count == 1 ? 'that sale' : 'those sales'} '
                'first so the profit figures stay correct.',
              );
            }
            await (db.delete(
              db.stockBatches,
            )..where((b) => b.id.equals(batch.id))).go();
          }
        case TxnType.income:
        case TxnType.expense:
        case TxnType.transfer:
          break;
      }
      await (db.delete(db.txns)..where((t) => t.id.equals(id))).go();
    });
  }

  // ---------------------------------------------------------------------------
  // Restore
  // ---------------------------------------------------------------------------

  /// Replaces every record with [data] in one database transaction. If any
  /// insert fails, the transaction rolls back and existing data is untouched.
  /// Callers must validate [data] first (see `decodeBackup`).
  Future<void> replaceAll(Ledger data) async {
    await db.transaction(() async {
      await db.delete(db.saleLines).go();
      await db.delete(db.stockBatches).go();
      await db.delete(db.txns).go();
      await db.delete(db.categories).go();
      await db.delete(db.activities).go();
      await db.delete(db.accounts).go();

      for (final a in data.accounts) {
        await db
            .into(db.accounts)
            .insert(
              AccountsCompanion.insert(
                id: Value(a.id),
                name: a.name,
                kind: a.kind,
                openingBalanceMinor: Value(a.openingBalanceMinor),
                archived: Value(a.archived),
                sortOrder: Value(a.sortOrder),
              ),
            );
      }
      for (final a in data.activities) {
        await db
            .into(db.activities)
            .insert(
              ActivitiesCompanion.insert(
                id: Value(a.id),
                name: a.name,
                isBusiness: a.isBusiness,
                archived: Value(a.archived),
              ),
            );
      }
      for (final c in data.categories) {
        await db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                id: Value(c.id),
                name: c.name,
                direction: c.direction,
                systemKey: Value(c.systemKey),
                archived: Value(c.archived),
              ),
            );
      }
      for (final t in data.txns) {
        await db
            .into(db.txns)
            .insert(
              TxnsCompanion.insert(
                id: Value(t.id),
                type: t.type,
                date: t.date,
                amountMinor: t.amountMinor,
                accountId: t.accountId,
                toAccountId: Value(t.toAccountId),
                feeMinor: Value(t.feeMinor),
                activityId: Value(t.activityId),
                categoryId: Value(t.categoryId),
                note: Value(t.note),
                project: Value(t.project),
              ),
            );
      }
      for (final b in data.batches) {
        await db
            .into(db.stockBatches)
            .insert(
              StockBatchesCompanion.insert(
                id: Value(b.id),
                txnId: b.txnId,
                itemName: b.itemName,
                quantity: b.quantity,
                unitCostMinor: b.unitCostMinor,
              ),
            );
      }
      for (final l in data.saleLines) {
        await db
            .into(db.saleLines)
            .insert(
              SaleLinesCompanion.insert(
                id: Value(l.id),
                txnId: l.txnId,
                batchId: l.batchId,
                quantity: l.quantity,
                unitPriceMinor: l.unitPriceMinor,
              ),
            );
      }
    });
  }

  /// Deletes everything and re-seeds the default activities and categories.
  /// Used only to reset demo data.
  Future<void> resetToEmpty() async {
    await db.transaction(() async {
      await db.delete(db.saleLines).go();
      await db.delete(db.stockBatches).go();
      await db.delete(db.txns).go();
      await db.delete(db.categories).go();
      await db.delete(db.activities).go();
      await db.delete(db.accounts).go();
      await seedReferenceData(db);
    });
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Future<int> _soldQuantity(int batchId) async {
    final lines = await (db.select(
      db.saleLines,
    )..where((l) => l.batchId.equals(batchId))).get();
    return lines.fold<int>(0, (s, l) => s + l.quantity);
  }

  Future<AccountRow> _requireAccount(int id) async {
    final row = await (db.select(
      db.accounts,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    if (row == null) throw const LedgerException('Choose an account.');
    return row;
  }

  Future<ActivityRow> _requireActivity(int id) async {
    final row = await (db.select(
      db.activities,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    if (row == null) throw const LedgerException('Choose an activity.');
    return row;
  }

  Future<CategoryRow> _requireCategory(int id) async {
    final row = await (db.select(
      db.categories,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null) throw const LedgerException('Choose a category.');
    return row;
  }

  Future<TxnRow> _requireTxnOfType(int id, Set<TxnType> types) async {
    final row = await (db.select(
      db.txns,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) {
      throw const LedgerException('This entry was deleted.');
    }
    if (!types.contains(row.type)) {
      throw const LedgerException('The type of an entry cannot be changed.');
    }
    return row;
  }

  static void _check(String? error) {
    if (error != null) throw LedgerException(error);
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  static String _units(int n) => n == 1 ? 'unit' : 'units';

  static Account _account(AccountRow r) => Account(
    id: r.id,
    name: r.name,
    kind: r.kind,
    openingBalanceMinor: r.openingBalanceMinor,
    archived: r.archived,
    sortOrder: r.sortOrder,
  );

  static Activity _activity(ActivityRow r) => Activity(
    id: r.id,
    name: r.name,
    isBusiness: r.isBusiness,
    archived: r.archived,
  );

  static Category _category(CategoryRow r) => Category(
    id: r.id,
    name: r.name,
    direction: r.direction,
    systemKey: r.systemKey,
    archived: r.archived,
  );

  static Txn _txn(TxnRow r) => Txn(
    id: r.id,
    type: r.type,
    date: r.date,
    amountMinor: r.amountMinor,
    accountId: r.accountId,
    toAccountId: r.toAccountId,
    feeMinor: r.feeMinor,
    activityId: r.activityId,
    categoryId: r.categoryId,
    note: r.note,
    project: r.project,
  );

  static StockBatch _batch(StockBatchRow r) => StockBatch(
    id: r.id,
    txnId: r.txnId,
    itemName: r.itemName,
    quantity: r.quantity,
    unitCostMinor: r.unitCostMinor,
  );

  static SaleLine _line(SaleLineRow r) => SaleLine(
    id: r.id,
    txnId: r.txnId,
    batchId: r.batchId,
    quantity: r.quantity,
    unitPriceMinor: r.unitPriceMinor,
  );
}
