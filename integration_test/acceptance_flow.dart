// The brief's acceptance scenario, driven entirely through the UI.
//
// Shared by:
// - integration_test/app_test.dart  (real Android emulator, real database)
// - test/acceptance_ui_test.dart    (host, SQLite file in a temp folder)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pesa_ledger/features/reports/reports_screen.dart';
import 'package:pesa_ledger/features/transactions/add_transaction_screen.dart';

typedef Launch = Future<void> Function(WidgetTester tester);

/// [launch] pumps the app; calling it again after the widget tree is torn
/// down simulates an app restart that reopens the same database.
Future<void> runAcceptanceFlow(
  WidgetTester tester, {
  required Launch launch,
  required Future<void> Function() idle,
}) async {
  final d = _Driver(tester, idle);

  await launch(tester);
  await d.waitFor(find.text('Welcome to Pesa Ledger'));

  // Start with KSh 30,000 in M-Pesa, zero in bank and cash.
  await d.enter(find.widgetWithText(TextFormField, 'M-Pesa balance'), '30000');
  await d.tap(find.text('Save opening balances'));
  await d.waitFor(find.text('Current balances'));

  // Receive a KSh 20,000 website deposit into bank.
  await d.openAdd();
  await d.chip('Client deposit');
  await d.enter(find.widgetWithText(TextFormField, 'Amount'), '20000');
  await d.chip('Bank');
  await d.save();

  // Buy one laptop for KSh 25,000 from M-Pesa.
  await d.openAdd();
  await d.segment('Money out');
  await d.chip('Stock purchase');
  await d.enter(find.widgetWithText(TextFormField, 'Item'), 'Laptop');
  await d.enter(find.widgetWithText(TextFormField, 'Unit cost'), '25000');
  await d.chip('M-Pesa');
  await d.save();

  // Sell it for KSh 32,000 into M-Pesa.
  await d.openAdd();
  await d.chip('Product sale');
  expect(find.text('Laptop'), findsWidgets);
  await d.enter(find.widgetWithText(TextFormField, 'Price per unit'), '32000');
  await d.chip('M-Pesa');
  await d.save();

  // Transfer KSh 3,000 from M-Pesa to cash with no fee.
  await d.openAdd();
  await d.segment('Transfer');
  await d.chip('M-Pesa', first: true);
  await d.chip('Cash', first: false);
  await d.enter(find.widgetWithText(TextFormField, 'Amount moved'), '3000');
  await d.save();

  // Spend KSh 3,000 cash on groceries.
  await d.openAdd();
  await d.segment('Money out');
  await d.chip('Groceries');
  await d.enter(find.widgetWithText(TextFormField, 'Amount'), '3000');
  await d.chip('Cash');
  await d.save();

  Future<void> expectHome() async {
    await d.waitFor(find.text('KSh 54,000'));
    expect(find.text('KSh 54,000'), findsOneWidget, reason: 'total');
    expect(find.text('KSh 34,000'), findsOneWidget, reason: 'M-Pesa');
    expect(find.text('KSh 20,000'), findsWidgets, reason: 'bank');
    expect(find.text('KSh 0'), findsOneWidget, reason: 'cash');
    expect(find.text('+KSh 52,000'), findsOneWidget, reason: 'money in');
    expect(find.text('-KSh 28,000'), findsOneWidget, reason: 'money out');
    expect(find.text('KSh 24,000'), findsOneWidget, reason: 'net cash flow');
  }

  await expectHome();

  // Gross profit in Reports.
  await d.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Reports'),
    ),
  );
  final reportsList = find
      .descendant(
        of: find.byType(ReportsScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    find.text('Gross profit'),
    300,
    scrollable: reportsList,
  );
  await d.idle();
  final profitRow = find.ancestor(
    of: find.text('Gross profit'),
    matching: find.byType(ListTile),
  );
  expect(
    find.descendant(of: profitRow, matching: find.text('KSh 7,000')),
    findsOneWidget,
  );

  // Restart: tear down the app (closing the database) and launch again.
  await tester.pumpWidget(const SizedBox());
  await d.idle();
  await launch(tester);
  await d.waitFor(find.text('Current balances'));
  await expectHome();
}

class _Driver {
  _Driver(this.tester, this._idle);

  final WidgetTester tester;
  final Future<void> Function() _idle;

  Future<void> idle() async {
    for (var i = 0; i < 3; i++) {
      await _idle();
      await tester.pumpAndSettle();
    }
  }

  Future<void> waitFor(Finder f, {int tries = 60}) async {
    for (var i = 0; i < tries; i++) {
      await idle();
      if (f.evaluate().isNotEmpty) return;
    }
    expect(f, findsWidgets, reason: 'timed out waiting');
  }

  Future<void> tap(Finder f) async {
    await waitFor(f);
    await tester.ensureVisible(f.first);
    await idle();
    await tester.tap(f.first);
    await idle();
  }

  Future<void> enter(Finder f, String text) async {
    await waitFor(f);
    await tester.ensureVisible(f.first);
    await idle();
    await tester.enterText(f.first, text);
    await idle();
  }

  Finder get _addScreen => find.byType(AddTransactionScreen);

  Future<void> openAdd() async {
    await tap(find.text('Add transaction').last);
    await waitFor(_addScreen);
  }

  Future<void> segment(String label) => tap(
    find.descendant(
      of: find.byType(SegmentedButton<EntryKind>),
      matching: find.text(label),
    ),
  );

  /// Taps a choice chip on the add screen. With two account groups
  /// (transfers), [first] picks From (true) or To (false).
  Future<void> chip(String label, {bool? first}) async {
    final chips = find.descendant(
      of: _addScreen,
      matching: find.widgetWithText(ChoiceChip, label),
    );
    await waitFor(chips);
    final target = first == false ? chips.last : chips.first;
    await tester.ensureVisible(target);
    await idle();
    await tester.tap(target);
    await idle();
  }

  Future<void> save() async {
    await tap(find.descendant(of: _addScreen, matching: find.text('Save')));
    for (var i = 0; i < 60 && _addScreen.evaluate().isNotEmpty; i++) {
      await idle();
    }
    expect(_addScreen, findsNothing, reason: 'save should close the form');
  }
}
