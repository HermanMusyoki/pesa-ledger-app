import 'package:drift/drift.dart';

import '../domain/models.dart';
import 'database.dart';

/// Activities and categories every new install starts with. No accounts or
/// transactions are created here: the user enters opening balances on first
/// launch.
const seedActivities = <(String, bool)>[
  ('Client projects', true),
  ('Computer & accessory sales', true),
  ('Employment', false),
  ('Personal', false),
];

const seedCategories = <(String, CategoryDirection, String?)>[
  // Money in
  ('Client deposit', CategoryDirection.moneyIn, null),
  ('Final payment', CategoryDirection.moneyIn, null),
  ('Salary', CategoryDirection.moneyIn, null),
  ('Product sale', CategoryDirection.moneyIn, SystemCategory.productSale),
  ('Other income', CategoryDirection.moneyIn, null),
  // Money out
  ('Stock purchase', CategoryDirection.moneyOut, SystemCategory.stockPurchase),
  ('Delivery', CategoryDirection.moneyOut, null),
  (
    'Transaction fees',
    CategoryDirection.moneyOut,
    SystemCategory.transactionFees,
  ),
  ('Hosting', CategoryDirection.moneyOut, null),
  ('Software & tools', CategoryDirection.moneyOut, null),
  ('Internet & airtime', CategoryDirection.moneyOut, null),
  ('Groceries', CategoryDirection.moneyOut, null),
  ('Rent', CategoryDirection.moneyOut, null),
  ('Transport', CategoryDirection.moneyOut, null),
  ('Eating out', CategoryDirection.moneyOut, null),
  ('Other expense', CategoryDirection.moneyOut, null),
];

Future<void> seedReferenceData(AppDatabase db) async {
  await db.batch((b) {
    b.insertAll(db.activities, [
      for (final (name, business) in seedActivities)
        ActivitiesCompanion.insert(name: name, isBusiness: business),
    ]);
    b.insertAll(db.categories, [
      for (final (name, direction, key) in seedCategories)
        CategoriesCompanion.insert(
          name: name,
          direction: direction,
          systemKey: Value(key),
        ),
    ]);
  });
}
