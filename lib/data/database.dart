import 'package:drift/drift.dart';

import '../domain/models.dart';
import 'seed.dart';

part 'database.g.dart';

@DataClassName('AccountRow')
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get kind => textEnum<AccountKind>()();
  IntColumn get openingBalanceMinor =>
      integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('ActivityRow')
class Activities extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  BoolColumn get isBusiness => boolean()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('CategoryRow')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get direction => textEnum<CategoryDirection>()();
  TextColumn get systemKey => text().nullable().unique()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('TxnRow')
class Txns extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => textEnum<TxnType>()();

  /// `YYYY-MM-DD`.
  TextColumn get date => text().withLength(min: 10, max: 10)();
  IntColumn get amountMinor => integer()();
  @ReferenceName('outgoingOrOwnTxns')
  IntColumn get accountId => integer().references(Accounts, #id)();
  @ReferenceName('incomingTransfers')
  IntColumn get toAccountId => integer().nullable().references(Accounts, #id)();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  IntColumn get activityId =>
      integer().nullable().references(Activities, #id)();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();
  TextColumn get note => text().nullable()();
  TextColumn get project => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('StockBatchRow')
class StockBatches extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get txnId => integer().unique().references(Txns, #id)();
  TextColumn get itemName => text().withLength(min: 1, max: 120)();
  IntColumn get quantity => integer()();
  IntColumn get unitCostMinor => integer()();
}

@DataClassName('SaleLineRow')
class SaleLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get txnId => integer().references(Txns, #id)();
  IntColumn get batchId => integer().references(StockBatches, #id)();
  IntColumn get quantity => integer()();
  IntColumn get unitPriceMinor => integer()();
}

@DriftDatabase(
  tables: [Accounts, Activities, Categories, Txns, StockBatches, SaleLines],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await seedReferenceData(this);
    },
    // Future schema changes go here, e.g.
    // onUpgrade: (m, from, to) async { if (from < 2) { ... } },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
