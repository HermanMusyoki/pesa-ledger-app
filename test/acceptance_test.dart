import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/dates.dart';
import 'package:pesa_ledger/core/money.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/models.dart';

import 'helpers.dart';

/// The acceptance scenario from the project brief.
void main() {
  test(
    'acceptance scenario produces the expected balances and monthly figures',
    () async {
      final b = await Books.open(mpesa: ksh(30000));
      addTearDown(b.close);
      const month = Month(2026, 11);

      // Receive a KSh 20,000 website deposit into bank.
      await b.repo.saveMoneyEntry(
        MoneyEntryInput(
          type: TxnType.income,
          date: '2026-11-02',
          amountMinor: ksh(20000),
          accountId: b.account('Bank'),
          activityId: b.activity('Client projects'),
          categoryId: b.category('Client deposit'),
          project: 'Website',
        ),
      );

      // Buy one laptop for KSh 25,000 from M-Pesa.
      final purchaseId = await b.repo.savePurchase(
        PurchaseInput(
          date: '2026-11-05',
          itemName: 'Laptop',
          quantity: 1,
          unitCostMinor: ksh(25000),
          accountId: b.account('M-Pesa'),
          activityId: b.activity('Computer & accessory sales'),
        ),
      );
      await b.refresh();
      final laptop = b.ledger.batchForPurchase(purchaseId)!;

      // Sell it for KSh 32,000 into M-Pesa.
      await b.repo.saveSale(
        SaleInput(
          date: '2026-11-10',
          batchId: laptop.id,
          quantity: 1,
          unitPriceMinor: ksh(32000),
          accountId: b.account('M-Pesa'),
          activityId: b.activity('Computer & accessory sales'),
        ),
      );

      // Transfer KSh 3,000 from M-Pesa to cash with no fee, then spend it.
      await b.repo.saveTransfer(
        TransferInput(
          date: '2026-11-12',
          fromAccountId: b.account('M-Pesa'),
          toAccountId: b.account('Cash'),
          amountMinor: ksh(3000),
        ),
      );
      await b.repo.saveMoneyEntry(
        MoneyEntryInput(
          type: TxnType.expense,
          date: '2026-11-12',
          amountMinor: ksh(3000),
          accountId: b.account('Cash'),
          activityId: b.activity('Personal'),
          categoryId: b.category('Groceries'),
        ),
      );

      await b.refresh();
      expect(b.balance('M-Pesa'), ksh(34000));
      expect(b.balance('Bank'), ksh(20000));
      expect(b.balance('Cash'), ksh(0));
      expect(b.ledger.totalBalance, ksh(54000));

      final s = b.ledger.summarize(month);
      expect(s.moneyInMinor, ksh(52000));
      expect(s.moneyOutMinor, ksh(28000));
      expect(s.netCashFlowMinor, ksh(24000));
      expect(s.salesRevenueMinor, ksh(32000));
      expect(s.costOfUnitsSoldMinor, ksh(25000));
      expect(s.grossProfitMinor, ksh(7000));

      // Opening balance and the internal transfer are not income or spending.
      expect(s.items.where((i) => i.txn.type == TxnType.transfer), isEmpty);

      // Spending split: stock is business, groceries are personal.
      expect(s.businessSpendingMinor, ksh(25000));
      expect(s.personalSpendingMinor, ksh(3000));
      expect(formatKsh(b.ledger.totalBalance), 'KSh 54,000');
    },
  );
}
