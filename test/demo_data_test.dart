import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/dates.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/features/backup/backup_codec.dart';
import 'package:pesa_ledger/features/settings/demo_data.dart';

import 'helpers.dart';

void main() {
  for (final now in [
    DateTime(2026, 11, 26),
    DateTime(2026, 3, 1),
    DateTime(2027, 1, 31),
  ]) {
    test(
      'demo data is consistent when generated on ${toIsoDate(now)}',
      () async {
        final db = memoryDb();
        addTearDown(db.close);
        final repo = LedgerRepository(db);
        await seedDemoData(repo, now: now);
        final ledger = await repo.loadLedger();

        expect(ledger.txns, isNotEmpty);
        expect(
          ledger.txns.every((t) => t.date.compareTo(toIsoDate(now)) <= 0),
          isTrue,
        );
        expect(
          ledger.summarize(Month.of(now).previous).grossProfitMinor,
          greaterThan(0),
        );
        // The full backup validator accepts it.
        expect(() => decodeBackup(encodeBackup(ledger)), returnsNormally);

        await repo.resetToEmpty();
        expect((await repo.loadLedger()).accounts, isEmpty);
      },
    );
  }
}
