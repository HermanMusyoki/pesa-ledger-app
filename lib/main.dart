import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final demo = await ModeStore.read();
  runApp(
    ProviderScope(
      overrides: [initialDemoModeProvider.overrideWithValue(demo)],
      child: const PesaLedgerApp(),
    ),
  );
}
