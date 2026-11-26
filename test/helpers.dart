import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:pesa_ledger/data/database.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/ledger.dart';
import 'package:pesa_ledger/domain/models.dart';

/// A fresh in-memory database with seeded activities and categories.
AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

/// Test fixture with M-Pesa, Bank and Cash accounts and name lookups.
class Books {
  Books._(this.db, this.repo);

  final AppDatabase db;
  final LedgerRepository repo;
  late Ledger ledger;

  static Future<Books> open({int mpesa = 0, int bank = 0, int cash = 0}) async {
    final db = memoryDb();
    final repo = LedgerRepository(db);
    await repo.createOpeningAccounts([
      OpeningAccountInput('M-Pesa', AccountKind.mpesa, mpesa),
      OpeningAccountInput('Bank', AccountKind.bank, bank),
      OpeningAccountInput('Cash', AccountKind.cash, cash),
    ]);
    final books = Books._(db, repo);
    await books.refresh();
    return books;
  }

  Future<Ledger> refresh() async => ledger = await repo.loadLedger();

  int account(String name) =>
      ledger.accounts.firstWhere((a) => a.name == name).id;

  int activity(String name) =>
      ledger.activities.firstWhere((a) => a.name == name).id;

  int category(String name) =>
      ledger.categories.firstWhere((c) => c.name == name).id;

  int balance(String name) => ledger.balanceOf(account(name));

  Future<void> close() => db.close();
}
