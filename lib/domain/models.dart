/// Plain domain models used by calculations and UI. They carry no database
/// or Flutter dependencies so the money logic can be tested in isolation.
library;

enum AccountKind { mpesa, bank, cash, other }

enum TxnType {
  /// Money received: client payment, salary, other income.
  income,

  /// Money spent on a category.
  expense,

  /// Money moved between two of the user's accounts. Not income or spending;
  /// only the optional fee counts as spending.
  transfer,

  /// Buying stock to resell. Reduces cash; cost is matched to sales later.
  stockPurchase,

  /// Selling units from a stock batch.
  sale,
}

enum CategoryDirection { moneyIn, moneyOut }

/// Categories with built-in behaviour. Users can add their own categories,
/// which have no system key.
abstract final class SystemCategory {
  static const productSale = 'product_sale';
  static const stockPurchase = 'stock_purchase';
  static const transactionFees = 'transaction_fees';
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.kind,
    required this.openingBalanceMinor,
    this.archived = false,
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final AccountKind kind;
  final int openingBalanceMinor;
  final bool archived;
  final int sortOrder;
}

class Activity {
  const Activity({
    required this.id,
    required this.name,
    required this.isBusiness,
    this.archived = false,
  });

  final int id;
  final String name;
  final bool isBusiness;
  final bool archived;
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.direction,
    this.systemKey,
    this.archived = false,
  });

  final int id;
  final String name;
  final CategoryDirection direction;
  final String? systemKey;
  final bool archived;
}

class Txn {
  const Txn({
    required this.id,
    required this.type,
    required this.date,
    required this.amountMinor,
    required this.accountId,
    this.toAccountId,
    this.feeMinor = 0,
    this.activityId,
    this.categoryId,
    this.note,
    this.project,
  });

  final int id;
  final TxnType type;

  /// Calendar date, `YYYY-MM-DD`.
  final String date;

  /// Always positive. For transfers this excludes the fee.
  final int amountMinor;

  /// The account money comes into (income, sale) or leaves from
  /// (expense, stock purchase, transfer source).
  final int accountId;

  /// Transfer destination.
  final int? toAccountId;

  /// Transfer fee, charged to [accountId].
  final int feeMinor;

  final int? activityId;
  final int? categoryId;
  final String? note;
  final String? project;
}

/// A batch of identical units bought in one stock purchase.
class StockBatch {
  const StockBatch({
    required this.id,
    required this.txnId,
    required this.itemName,
    required this.quantity,
    required this.unitCostMinor,
  });

  final int id;
  final int txnId;
  final String itemName;
  final int quantity;
  final int unitCostMinor;

  int get totalCostMinor => quantity * unitCostMinor;
}

/// Units sold from one batch in one sale.
class SaleLine {
  const SaleLine({
    required this.id,
    required this.txnId,
    required this.batchId,
    required this.quantity,
    required this.unitPriceMinor,
  });

  final int id;
  final int txnId;
  final int batchId;
  final int quantity;
  final int unitPriceMinor;

  int get revenueMinor => quantity * unitPriceMinor;
}
