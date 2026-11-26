import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_repository.dart';
import '../../domain/models.dart';

/// Fills an empty demo database with realistic sample activity over the
/// current and previous month. Only ever called in demo mode.
Future<void> seedDemoData(LedgerRepository repo, {DateTime? now}) async {
  final today = now ?? DateTime.now();
  await repo.createOpeningAccounts(const [
    OpeningAccountInput('M-Pesa', AccountKind.mpesa, 3000000),
    OpeningAccountInput('Bank', AccountKind.bank, 4500000),
    OpeningAccountInput('Cash', AccountKind.cash, 800000),
  ]);
  final l = await repo.loadLedger();
  int acc(String n) => l.accounts.firstWhere((a) => a.name == n).id;
  int act(String n) => l.activities.firstWhere((a) => a.name == n).id;
  int cat(String n) => l.categories.firstWhere((c) => c.name == n).id;

  // Dates relative to today so the demo always looks current; clamped to
  // today so nothing is in the future.
  String day(int monthsAgo, int d) {
    final m = DateTime(today.year, today.month - monthsAgo, 1);
    final last = DateTime(m.year, m.month + 1, 0).day;
    var date = DateTime(m.year, m.month, d > last ? last : d);
    if (date.isAfter(today)) date = today;
    return toIsoDate(date);
  }

  Future<void> money(
    TxnType type,
    String date,
    int shillings,
    String account,
    String activity,
    String category, {
    String? note,
    String? project,
  }) {
    return repo.saveMoneyEntry(
      MoneyEntryInput(
        type: type,
        date: date,
        amountMinor: ksh(shillings),
        accountId: acc(account),
        activityId: act(activity),
        categoryId: cat(category),
        note: note,
        project: project,
      ),
    );
  }

  const inc = TxnType.income;
  const exp = TxnType.expense;

  for (final ago in [1, 0]) {
    await money(
      inc,
      day(ago, 1),
      20000,
      'Bank',
      'Client projects',
      'Client deposit',
      note: 'Website deposit',
      project: 'Duka Online',
    );
    await money(
      exp,
      day(ago, 2),
      1200,
      'M-Pesa',
      'Client projects',
      'Hosting',
      project: 'Duka Online',
    );
    await money(exp, day(ago, 3), 3200, 'Cash', 'Personal', 'Groceries');
    await money(
      exp,
      day(ago, 4),
      1500,
      'M-Pesa',
      'Personal',
      'Internet & airtime',
    );
    await money(exp, day(ago, 5), 18000, 'Bank', 'Personal', 'Rent');
    await money(exp, day(ago, 7), 650, 'M-Pesa', 'Personal', 'Transport');
    await money(exp, day(ago, 9), 1100, 'M-Pesa', 'Personal', 'Eating out');
    if (ago == 1) {
      await money(
        inc,
        day(ago, 20),
        45000,
        'Bank',
        'Client projects',
        'Final payment',
        note: 'Website final payment',
        project: 'Duka Online',
      );
    }
    await money(
      inc,
      day(ago, 25),
      60000,
      'Bank',
      'Employment',
      'Salary',
      note: 'Part-time role',
    );
  }

  final laptopTxn = await repo.savePurchase(
    PurchaseInput(
      date: day(1, 6),
      itemName: 'HP EliteBook 840 G5',
      quantity: 1,
      unitCostMinor: ksh(25000),
      accountId: acc('M-Pesa'),
      activityId: act('Computer & accessory sales'),
    ),
  );
  final chargerTxn = await repo.savePurchase(
    PurchaseInput(
      date: day(1, 8),
      itemName: 'USB-C charger 65W',
      quantity: 10,
      unitCostMinor: ksh(800),
      accountId: acc('M-Pesa'),
      activityId: act('Computer & accessory sales'),
    ),
  );
  await money(
    exp,
    day(1, 8),
    300,
    'M-Pesa',
    'Computer & accessory sales',
    'Delivery',
    note: 'Stock delivery',
  );

  final stock = await repo.loadLedger();
  final laptop = stock.batchForPurchase(laptopTxn)!.id;
  final charger = stock.batchForPurchase(chargerTxn)!.id;
  Future<void> sell(String date, int batch, int qty, int price) =>
      repo.saveSale(
        SaleInput(
          date: date,
          batchId: batch,
          quantity: qty,
          unitPriceMinor: ksh(price),
          accountId: acc('M-Pesa'),
          activityId: act('Computer & accessory sales'),
        ),
      );
  await sell(day(1, 14), laptop, 1, 32000);
  await sell(day(1, 18), charger, 3, 1500);
  await sell(day(0, 6), charger, 2, 1500);

  await repo.saveTransfer(
    TransferInput(
      date: day(0, 10),
      fromAccountId: acc('M-Pesa'),
      toAccountId: acc('Bank'),
      amountMinor: ksh(5000),
      feeMinor: ksh(30),
      activityId: act('Personal'),
    ),
  );
  await repo.saveTransfer(
    TransferInput(
      date: day(0, 11),
      fromAccountId: acc('M-Pesa'),
      toAccountId: acc('Cash'),
      amountMinor: ksh(3000),
    ),
  );
}
