// Runs on a real Android device or emulator with the real on-disk database:
//
//   flutter test integration_test
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pesa_ledger/app/app.dart';

import 'acceptance_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('acceptance scenario on device, surviving a restart', (
    tester,
  ) async {
    await runAcceptanceFlow(
      tester,
      idle: () => Future<void>.delayed(const Duration(milliseconds: 50)),
      launch: (tester) =>
          tester.pumpWidget(const ProviderScope(child: PesaLedgerApp())),
    );
  });
}
