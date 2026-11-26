import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/dates.dart';
import 'package:pesa_ledger/core/money.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/models.dart';
import 'package:pesa_ledger/domain/validation.dart';

import 'helpers.dart';

void main() {
  late Books b;
  const nov = Month(2026, 11);

  setUp(() async => b = await Books.open(mpesa: ksh(10000), bank: ksh(2000)));
  tearDown(() => b.close());

  group('transfers', () {
    test('a transfer without a fee leaves the total unchanged', () async {
      await b.repo.saveTransfer(
        TransferInput(
          date: '2026-11-03',
          fromAccountId: b.account('M-Pesa'),
          toAccountId: b.account('Bank'),
          amountMinor: ksh(5000),
        ),
      );
      await b.refresh();
      expect(b.balance('M-Pesa'), ksh(5000));
      expect(b.balance('Bank'), ksh(7000));
      expect(b.ledger.totalBalance, ksh(12000));
      final s = b.ledger.summarize(nov);
      expect(s.moneyInMinor, 0);
      expect(s.moneyOutMinor, 0);
    });

    test(
      'a transfer fee comes out of the source and counts as spending',
      () async {
        await b.repo.saveTransfer(
          TransferInput(
            date: '2026-11-03',
            fromAccountId: b.account('M-Pesa'),
            toAccountId: b.account('Bank'),
            amountMinor: ksh(5000),
            feeMinor: ksh(30),
            activityId: b.activity('Personal'),
          ),
        );
        await b.refresh();
        expect(b.balance('M-Pesa'), ksh(10000 - 5000 - 30));
        expect(b.balance('Bank'), ksh(7000));
        expect(b.ledger.totalBalance, ksh(12000 - 30));

        final s = b.ledger.summarize(nov);
        expect(s.moneyInMinor, 0);
        expect(s.moneyOutMinor, ksh(30));
        expect(s.moneyOutByCategory, {b.category('Transaction fees'): ksh(30)});
        expect(s.personalSpendingMinor, ksh(30));

        // Account filter: the fee belongs to the source account only.
        expect(
          b.ledger.summarize(nov, accountId: b.account('Bank')).moneyOutMinor,
          0,
        );
        expect(
          b.ledger.summarize(nov, accountId: b.account('M-Pesa')).moneyOutMinor,
          ksh(30),
        );
      },
    );

    test('transfers to the same account are rejected', () async {
      await expectLater(
        b.repo.saveTransfer(
          TransferInput(
            date: '2026-11-03',
            fromAccountId: b.account('M-Pesa'),
            toAccountId: b.account('M-Pesa'),
            amountMinor: ksh(100),
          ),
        ),
        throwsA(isA<LedgerException>()),
      );
    });
  });

  group('editing and deleting', () {
    Future<int> spend(
      int amount, {
      int? editId,
      String account = 'M-Pesa',
      String category = 'Hosting',
    }) => b.repo.saveMoneyEntry(
      MoneyEntryInput(
        type: TxnType.expense,
        date: '2026-11-04',
        amountMinor: ksh(amount),
        accountId: b.account(account),
        activityId: b.activity('Client projects'),
        categoryId: b.category(category),
        project: 'Acme site',
      ),
      editId: editId,
    );

    test('editing an amount and account moves the balance effect', () async {
      final id = await spend(1500);
      await b.refresh();
      expect(b.balance('M-Pesa'), ksh(8500));

      await spend(
        1200,
        editId: id,
        account: 'Bank',
        category: 'Software & tools',
      );
      await b.refresh();
      expect(b.balance('M-Pesa'), ksh(10000));
      expect(b.balance('Bank'), ksh(800));
      expect(b.ledger.txns, hasLength(1));
      expect(b.ledger.summarize(nov).moneyOutByCategory, {
        b.category('Software & tools'): ksh(1200),
      });
    });

    test('deleting restores the balance', () async {
      final id = await spend(1500);
      await b.repo.deleteTxn(id);
      await b.refresh();
      expect(b.balance('M-Pesa'), ksh(10000));
      expect(b.ledger.txns, isEmpty);
    });

    test('the type of an entry cannot be changed by editing', () async {
      final id = await spend(1500);
      await expectLater(
        b.repo.saveTransfer(
          TransferInput(
            date: '2026-11-04',
            fromAccountId: b.account('M-Pesa'),
            toAccountId: b.account('Bank'),
            amountMinor: ksh(1),
          ),
          editId: id,
        ),
        throwsA(isA<LedgerException>()),
      );
    });

    test('a category must match the direction', () async {
      await expectLater(
        b.repo.saveMoneyEntry(
          MoneyEntryInput(
            type: TxnType.income,
            date: '2026-11-04',
            amountMinor: ksh(100),
            accountId: b.account('M-Pesa'),
            activityId: b.activity('Personal'),
            categoryId: b.category('Groceries'),
          ),
        ),
        throwsA(isA<LedgerException>()),
      );
    });

    test('project tags group related entries', () async {
      await spend(1500);
      await b.repo.saveMoneyEntry(
        MoneyEntryInput(
          type: TxnType.income,
          date: '2026-11-08',
          amountMinor: ksh(40000),
          accountId: b.account('Bank'),
          activityId: b.activity('Client projects'),
          categoryId: b.category('Final payment'),
          project: 'acme SITE ',
        ),
      );
      await b.refresh();
      expect(b.ledger.txnsForProject('Acme site'), hasLength(2));
      expect(b.ledger.projectNames, ['Acme site']);
    });
  });

  test('opening balances are not counted as monthly income', () async {
    expect(b.ledger.totalBalance, ksh(12000));
    expect(b.ledger.summarize(nov).moneyInMinor, 0);
  });

  test('changing an opening balance updates the current balance', () async {
    await b.repo.updateAccount(
      b.account('Bank'),
      name: 'Equity Bank',
      openingBalanceMinor: ksh(2500),
    );
    await b.refresh();
    expect(b.balance('Equity Bank'), ksh(2500));
  });

  test('reports filter by activity', () async {
    await b.repo.saveMoneyEntry(
      MoneyEntryInput(
        type: TxnType.income,
        date: '2026-11-25',
        amountMinor: ksh(60000),
        accountId: b.account('Bank'),
        activityId: b.activity('Employment'),
        categoryId: b.category('Salary'),
      ),
    );
    await b.refresh();
    expect(
      b.ledger
          .summarize(nov, activityId: b.activity('Employment'))
          .moneyInMinor,
      ksh(60000),
    );
    expect(
      b.ledger
          .summarize(nov, activityId: b.activity('Client projects'))
          .moneyInMinor,
      0,
    );
    // Different month.
    expect(b.ledger.summarize(const Month(2026, 12)).moneyInMinor, 0);
  });
}
