import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/money.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/ledger.dart';
import 'package:pesa_ledger/domain/models.dart';
import 'package:pesa_ledger/features/backup/backup_codec.dart';

import 'helpers.dart';

Future<Books> populated() async {
  final b = await Books.open(mpesa: ksh(30000), bank: ksh(1000));
  await b.repo.saveMoneyEntry(
    MoneyEntryInput(
      type: TxnType.income,
      date: '2026-11-02',
      amountMinor: ksh(20000),
      accountId: b.account('Bank'),
      activityId: b.activity('Client projects'),
      categoryId: b.category('Client deposit'),
      project: 'Website',
      note: 'Deposit',
    ),
  );
  final purchase = await b.repo.savePurchase(
    PurchaseInput(
      date: '2026-11-05',
      itemName: 'Charger',
      quantity: 4,
      unitCostMinor: ksh(800),
      accountId: b.account('M-Pesa'),
      activityId: b.activity('Computer & accessory sales'),
    ),
  );
  await b.refresh();
  await b.repo.saveSale(
    SaleInput(
      date: '2026-11-06',
      batchId: b.ledger.batchForPurchase(purchase)!.id,
      quantity: 1,
      unitPriceMinor: ksh(1500),
      accountId: b.account('Cash'),
      activityId: b.activity('Computer & accessory sales'),
    ),
  );
  await b.repo.saveTransfer(
    TransferInput(
      date: '2026-11-07',
      fromAccountId: b.account('M-Pesa'),
      toAccountId: b.account('Bank'),
      amountMinor: ksh(5000),
      feeMinor: ksh(30),
      activityId: b.activity('Personal'),
    ),
  );
  await b.refresh();
  return b;
}

void main() {
  test('backup round-trips every record into a fresh database', () async {
    final source = await populated();
    addTearDown(source.close);
    final json = encodeBackup(source.ledger);

    final parsed = decodeBackup(json);
    expect(parsed.accountCount, 3);
    expect(parsed.transactionCount, 4);
    expect(parsed.stockItemCount, 1);
    expect(parsed.projectCount, 1);
    expect(parsed.ledger.totalBalance, source.ledger.totalBalance);

    final target = await Books.open(mpesa: ksh(1));
    addTearDown(target.close);
    await target.repo.replaceAll(parsed.ledger);
    await target.refresh();

    // Re-encoding the restored data gives an identical backup body.
    String body(Ledger l) {
      final m = jsonDecode(encodeBackup(l, now: DateTime.utc(2026))) as Map;
      return jsonEncode(m);
    }

    expect(body(target.ledger), body(source.ledger));
    expect(target.balance('M-Pesa'), source.balance('M-Pesa'));
    expect(target.ledger.remainingQuantity(target.ledger.batches.single.id), 3);

    // New entries after restore get fresh ids and work normally.
    await target.repo.saveMoneyEntry(
      MoneyEntryInput(
        type: TxnType.expense,
        date: '2026-11-20',
        amountMinor: ksh(100),
        accountId: target.account('Cash'),
        activityId: target.activity('Personal'),
        categoryId: target.category('Transport'),
      ),
    );
    await target.refresh();
    expect(target.ledger.txns, hasLength(5));
  });

  group('invalid backups are rejected with a reason', () {
    late String good;
    setUpAll(() async {
      final b = await populated();
      good = encodeBackup(b.ledger);
      await b.close();
    });

    String mutate(void Function(Map<String, dynamic> m) change) {
      final m = jsonDecode(good) as Map<String, dynamic>;
      change(m);
      return jsonEncode(m);
    }

    void rejects(String source, String reasonContains) {
      expect(
        () => decodeBackup(source),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            contains(reasonContains),
          ),
        ),
      );
    }

    test('not JSON', () => rejects('{oops', 'not valid JSON'));
    test(
      'another app',
      () => rejects(mutate((m) => m['app'] = 'other'), 'not a Pesa Ledger'),
    );
    test(
      'newer format',
      () => rejects(mutate((m) => m['format'] = 99), 'newer version'),
    );
    test(
      'missing section',
      () => rejects(
        mutate((m) => m.remove('transactions')),
        'missing "transactions"',
      ),
    );
    test('floating point money', () {
      rejects(
        mutate((m) => (m['transactions'] as List).first['amountMinor'] = 200.5),
        'whole number of cents',
      );
    });
    test('missing account reference', () {
      rejects(
        mutate((m) => (m['transactions'] as List).first['accountId'] = 999),
        'missing account',
      );
    });
    test('oversold stock', () {
      rejects(
        mutate((m) {
          final line = (m['saleLines'] as List).first as Map;
          line['quantity'] = 9;
          final sale = (m['transactions'] as List).firstWhere(
            (t) => t['type'] == 'sale',
          ) as Map;
          sale['amountMinor'] = 9 * (line['unitPriceMinor'] as int);
        }),
        'sold than bought',
      );
    });
    test('duplicate ids', () {
      rejects(
        mutate((m) {
          final list = m['accounts'] as List;
          list.add(Map.of(list.first as Map));
        }),
        'duplicate account',
      );
    });
  });

  test('a restore that fails part-way leaves existing data intact', () async {
    final b = await populated();
    addTearDown(b.close);
    final before = encodeBackup(b.ledger, now: DateTime.utc(2026));

    // Bypass validation to force a foreign-key failure on the last insert.
    final broken = Ledger(
      accounts: b.ledger.accounts,
      activities: b.ledger.activities,
      categories: b.ledger.categories,
      txns: b.ledger.txns,
      batches: b.ledger.batches,
      saleLines: [
        const SaleLine(
          id: 1,
          txnId: 1,
          batchId: 999,
          quantity: 1,
          unitPriceMinor: 100,
        ),
      ],
    );
    await expectLater(b.repo.replaceAll(broken), throwsA(anything));

    await b.refresh();
    expect(encodeBackup(b.ledger, now: DateTime.utc(2026)), before);
  });
}
