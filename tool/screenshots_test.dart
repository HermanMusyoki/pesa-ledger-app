// Renders the main screens with demo data to PNG files for the README and
// portfolio. Not part of the normal test run:
//
//   flutter test tool/screenshots_test.dart --update-goldens
//
// Output: screenshots/*.png
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pesa_ledger/app/app.dart';
import 'package:pesa_ledger/app/providers.dart';
import 'package:pesa_ledger/data/ledger_repository.dart';
import 'package:pesa_ledger/features/settings/demo_data.dart';
import 'package:pesa_ledger/features/transactions/add_transaction_screen.dart';

import '../test/helpers.dart';

Future<void> _loadFonts() async {
  final root =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Light']) {
    roboto.addFont(
      Future.value(
        ByteData.sublistView(File('$root/Roboto-$w.ttf').readAsBytesSync()),
      ),
    );
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File('$root/MaterialIcons-Regular.otf').readAsBytesSync(),
        ),
      ),
    );
  await icons.load();
}

void main() {
  setUpAll(_loadFonts);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
    }
  }

  for (final dark in [false, true]) {
    testWidgets('screenshots ${dark ? 'dark' : 'light'}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.625;
      tester.platformDispatcher.platformBrightnessTestValue = dark
          ? Brightness.dark
          : Brightness.light;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final db = memoryDb();
      await tester.runAsync(
        () => seedDemoData(LedgerRepository(db), now: DateTime.now()),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseFactoryProvider.overrideWithValue((_) => db)],
          child: const PesaLedgerApp(),
        ),
      );
      await settle(tester);
      final suffix = dark ? '_dark' : '';

      await expectLater(
        find.byType(PesaLedgerApp),
        matchesGoldenFile('../screenshots/home$suffix.png'),
      );

      await tester.tap(find.text('Reports'));
      await settle(tester);
      await expectLater(
        find.byType(PesaLedgerApp),
        matchesGoldenFile('../screenshots/reports$suffix.png'),
      );

      if (!dark) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -1400));
        await settle(tester);
        await expectLater(
          find.byType(PesaLedgerApp),
          matchesGoldenFile('../screenshots/reports_profit.png'),
        );

        await tester.tap(find.text('Home'));
        await settle(tester);
        await tester.tap(find.text('Add transaction'));
        await settle(tester);
        await tester.tap(find.text('Product sale'));
        await settle(tester);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Price per unit'),
          '1500',
        );
        await settle(tester);
        await expectLater(
          find.byType(PesaLedgerApp),
          matchesGoldenFile('../screenshots/add_sale.png'),
        );
        Navigator.of(tester.element(find.byType(AddTransactionScreen))).pop();
        await settle(tester);

        await tester.tap(find.text('Add transaction'));
        await settle(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedButton<EntryKind>),
            matching: find.text('Transfer'),
          ),
        );
        await settle(tester);
        await expectLater(
          find.byType(PesaLedgerApp),
          matchesGoldenFile('../screenshots/add_transfer.png'),
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
  }
}
