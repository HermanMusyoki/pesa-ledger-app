import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/dates.dart';
import 'package:pesa_ledger/core/money.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/validation.dart';

import 'helpers.dart';

void main() {
  late Books b;

  setUp(() async => b = await Books.open(mpesa: ksh(50000)));
  tearDown(() => b.close());

  Future<int> buy(
    String item,
    int qty,
    int unitCost, {
    String date = '2026-11-01',
  }) async {
    final txnId = await b.repo.savePurchase(
      PurchaseInput(
        date: date,
        itemName: item,
        quantity: qty,
        unitCostMinor: ksh(unitCost),
        accountId: b.account('M-Pesa'),
        activityId: b.activity('Computer & accessory sales'),
      ),
    );
    await b.refresh();
    return b.ledger.batchForPurchase(txnId)!.id;
  }

  Future<int> sell(
    int batchId,
    int qty,
    int price, {
    String date = '2026-11-15',
    int? editId,
  }) => b.repo.saveSale(
    SaleInput(
      date: date,
      batchId: batchId,
      quantity: qty,
      unitPriceMinor: ksh(price),
      accountId: b.account('M-Pesa'),
      activityId: b.activity('Computer & accessory sales'),
    ),
    editId: editId,
  );

  test('partial sale: profit uses only the cost of units sold', () async {
    final chargers = await buy('Charger', 10, 800);
    await sell(chargers, 3, 1500);
    await b.refresh();

    final s = b.ledger.summarize(const Month(2026, 11));
    expect(s.salesRevenueMinor, ksh(4500));
    expect(s.costOfUnitsSoldMinor, ksh(2400));
    expect(s.grossProfitMinor, ksh(2100));
    // The full purchase still reduced cash.
    expect(b.balance('M-Pesa'), ksh(50000 - 8000 + 4500));
    expect(b.ledger.remainingQuantity(chargers), 7);
    expect(b.ledger.stockOnHandAtCostMinor, ksh(7 * 800));
  });

  test('unsold stock reduces cash but not gross profit', () async {
    await buy('Laptop', 1, 25000);
    final s = b.ledger.summarize(const Month(2026, 11));
    expect(b.balance('M-Pesa'), ksh(25000));
    expect(s.moneyOutMinor, ksh(25000));
    expect(s.grossProfitMinor, 0);
  });

  test(
    'batches with different costs: profit follows the selected batch',
    () async {
      final cheap = await buy('Mouse', 2, 500, date: '2026-11-01');
      final dear = await buy('Mouse', 2, 700, date: '2026-11-03');
      await sell(dear, 1, 1000);
      await sell(cheap, 1, 1000);
      await b.refresh();
      final s = b.ledger.summarize(const Month(2026, 11));
      expect(s.costOfUnitsSoldMinor, ksh(1200));
      expect(s.grossProfitMinor, ksh(800));
      // Oldest batch listed first for the sale picker.
      expect(b.ledger.batchesInStock.first.id, cheap);
    },
  );

  test('profit is reported in the month of the sale', () async {
    final laptop = await buy('Laptop', 1, 25000, date: '2026-10-20');
    await sell(laptop, 1, 32000, date: '2026-11-03');
    await b.refresh();
    expect(b.ledger.summarize(const Month(2026, 10)).grossProfitMinor, 0);
    expect(
      b.ledger.summarize(const Month(2026, 11)).grossProfitMinor,
      ksh(7000),
    );
  });

  test('cannot sell more than available stock', () async {
    final chargers = await buy('Charger', 3, 800);
    await sell(chargers, 2, 1500);
    await expectLater(
      sell(chargers, 2, 1500),
      throwsA(
        isA<LedgerException>().having(
          (e) => e.message,
          'message',
          contains('Only 1 unit'),
        ),
      ),
    );
    await sell(chargers, 1, 1500);
    await expectLater(
      sell(chargers, 1, 1500),
      throwsA(
        isA<LedgerException>().having(
          (e) => e.message,
          'message',
          contains('out of stock'),
        ),
      ),
    );
  });

  test('cannot sell before the stock was bought', () async {
    final laptop = await buy('Laptop', 1, 25000, date: '2026-11-10');
    await expectLater(
      sell(laptop, 1, 30000, date: '2026-11-09'),
      throwsA(isA<LedgerException>()),
    );
  });

  test(
    'editing a sale re-checks stock without counting itself twice',
    () async {
      final chargers = await buy('Charger', 5, 800);
      final saleId = await sell(chargers, 2, 1500);
      // Raising this sale to all 5 units is fine: its own 2 units are freed first.
      await sell(chargers, 5, 1500, editId: saleId);
      await b.refresh();
      expect(b.ledger.remainingQuantity(chargers), 0);
      await expectLater(
        sell(chargers, 6, 1500, editId: saleId),
        throwsA(isA<LedgerException>()),
      );
    },
  );

  test(
    'deleting a sale returns units to stock and reverses the money',
    () async {
      final chargers = await buy('Charger', 5, 800);
      final saleId = await sell(chargers, 2, 1500);
      await b.repo.deleteTxn(saleId);
      await b.refresh();
      expect(b.ledger.remainingQuantity(chargers), 5);
      expect(b.balance('M-Pesa'), ksh(50000 - 4000));
      expect(b.ledger.summarize(const Month(2026, 11)).grossProfitMinor, 0);
    },
  );

  test(
    'purchase edits that would invalidate sales are blocked with a reason',
    () async {
      final chargers = await buy('Charger', 5, 800);
      final purchaseTxnId = b.ledger.batchById[chargers]!.txnId;
      await sell(chargers, 3, 1500);

      PurchaseInput edit({int qty = 5, String date = '2026-11-01'}) =>
          PurchaseInput(
            date: date,
            itemName: 'Charger',
            quantity: qty,
            unitCostMinor: ksh(800),
            accountId: b.account('M-Pesa'),
            activityId: b.activity('Computer & accessory sales'),
          );

      await expectLater(
        b.repo.savePurchase(edit(qty: 2), editId: purchaseTxnId),
        throwsA(
          isA<LedgerException>().having(
            (e) => e.message,
            'message',
            contains('already sold 3'),
          ),
        ),
      );
      await expectLater(
        b.repo.savePurchase(edit(date: '2026-11-20'), editId: purchaseTxnId),
        throwsA(isA<LedgerException>()),
      );
      await expectLater(
        b.repo.deleteTxn(purchaseTxnId),
        throwsA(
          isA<LedgerException>().having(
            (e) => e.message,
            'message',
            contains('Delete that sale'),
          ),
        ),
      );

      // Allowed: quantity down to exactly what was sold.
      await b.repo.savePurchase(edit(qty: 3), editId: purchaseTxnId);
      await b.refresh();
      expect(b.ledger.remainingQuantity(chargers), 0);
      expect(b.balance('M-Pesa'), ksh(50000 - 2400 + 4500));
    },
  );

  test('a failed save leaves nothing behind', () async {
    final before = (await b.repo.loadLedger()).txns.length;
    final chargers = await buy('Charger', 1, 800);
    await expectLater(sell(chargers, 2, 1500), throwsA(isA<LedgerException>()));
    await b.refresh();
    expect(b.ledger.txns.length, before + 1);
    expect(b.ledger.saleLines, isEmpty);
  });
}
