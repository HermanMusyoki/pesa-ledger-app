import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pesa_ledger/app/app.dart';
import 'package:pesa_ledger/app/providers.dart';
import 'package:pesa_ledger/data/database.dart';

import '../integration_test/acceptance_flow.dart';
import 'helpers.dart';

/// Runs the acceptance scenario through the UI on the host, against a real
/// SQLite file, including a restart that reopens it.
void main() {
  testWidgets('acceptance scenario through the UI, surviving a restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    memoryDb().close(); // sets drift runtime options

    final dir = Directory.systemTemp.createTempSync('pesa_ledger_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/books.sqlite');

    await runAcceptanceFlow(
      tester,
      idle: () async => tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      ),
      launch: (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseFactoryProvider.overrideWithValue(
                (_) => AppDatabase(NativeDatabase(file)),
              ),
            ],
            child: const PesaLedgerApp(),
          ),
        );
      },
    );
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });
}
