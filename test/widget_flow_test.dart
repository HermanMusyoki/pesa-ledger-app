import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pesa_ledger/app/app.dart';
import 'package:pesa_ledger/app/providers.dart';
import 'package:pesa_ledger/data/database.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/domain/models.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDb());

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseFactoryProvider.overrideWithValue((_) => db)],
        child: const PesaLedgerApp(),
      ),
    );
    await settle(tester);
  }

  testWidgets('first launch: enter opening balances, then see them on Home', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Welcome to Pesa Ledger'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'M-Pesa balance'),
      '30,000',
    );
    await tester.tap(find.text('Save opening balances'));
    await settle(tester);

    expect(find.text('Current balances'), findsOneWidget);
    expect(find.text('KSh 30,000'), findsNWidgets(2)); // total and M-Pesa row
    expect(find.text('No transactions yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('add an expense from the Add transaction button', (tester) async {
    await LedgerRepository(db).createOpeningAccounts(const [
      OpeningAccountInput('M-Pesa', AccountKind.mpesa, 3000000),
      OpeningAccountInput('Cash', AccountKind.cash, 0),
    ]);
    await pumpApp(tester);

    await tester.tap(find.text('Add transaction'));
    await settle(tester);
    await tester.tap(find.text('Money out'));
    await settle(tester);
    await tester.tap(find.text('Groceries'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '1500',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Current balances'), findsOneWidget);
    expect(find.text('KSh 28,500'), findsNWidgets(2));
    expect(find.text('Groceries'), findsOneWidget);
    // Groceries auto-selected the Personal activity.
    final ledger = await LedgerRepository(db).loadLedger();
    expect(
      ledger.activityById[ledger.txns.single.activityId]!.name,
      'Personal',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('save without required fields shows errors and writes nothing', (
    tester,
  ) async {
    await LedgerRepository(db).createOpeningAccounts(const [
      OpeningAccountInput('M-Pesa', AccountKind.mpesa, 0),
    ]);
    await pumpApp(tester);
    await tester.tap(find.text('Add transaction'));
    await settle(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Choose a category'), findsWidgets);
    expect(find.text('Enter amount'), findsOneWidget);
    expect((await LedgerRepository(db).loadLedger()).txns, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('transfer to the same account is blocked', (tester) async {
    await LedgerRepository(db).createOpeningAccounts(const [
      OpeningAccountInput('M-Pesa', AccountKind.mpesa, 1000000),
      OpeningAccountInput('Bank', AccountKind.bank, 0),
    ]);
    await pumpApp(tester);
    await tester.tap(find.text('Add transaction'));
    await settle(tester);
    await tester.tap(find.text('Transfer'));
    await settle(tester);
    // From defaults to M-Pesa; pick M-Pesa as destination too.
    await tester.tap(find.widgetWithText(ChoiceChip, 'M-Pesa').last);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount moved'),
      '5000',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Choose two different accounts'), findsOneWidget);
    expect((await LedgerRepository(db).loadLedger()).txns, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tapping Save twice records one entry', (tester) async {
    await LedgerRepository(db).createOpeningAccounts(const [
      OpeningAccountInput('M-Pesa', AccountKind.mpesa, 0),
    ]);
    await pumpApp(tester);
    await tester.tap(find.text('Add transaction'));
    await settle(tester);
    await tester.tap(find.text('Salary'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '60000',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await settle(tester);

    expect((await LedgerRepository(db).loadLedger()).txns, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
}

/// Lets database futures complete between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }
}
