import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../data/database.dart';
import '../data/ledger_repository.dart';
import '../domain/ledger.dart';

/// Whether the app starts in demo mode. Read from disk in `main` and
/// overridden there; defaults to the real books.
final initialDemoModeProvider = Provider<bool>((ref) => false);

/// Demo mode switches to a separate database file, so sample data for
/// portfolio screenshots never mixes with real records.
final demoModeProvider = NotifierProvider<DemoModeNotifier, bool>(
  DemoModeNotifier.new,
);

class DemoModeNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(initialDemoModeProvider);

  Future<void> set(bool demo) async {
    await ModeStore.write(demo);
    state = demo;
  }
}

/// Opens the database for a mode. Overridden in tests with an in-memory one.
final databaseFactoryProvider = Provider<AppDatabase Function(bool demo)>(
  (ref) =>
      (demo) => AppDatabase(
        driftDatabase(
          name: demo ? 'pesa_ledger_demo' : 'pesa_ledger',
          native: const DriftNativeOptions(
            databaseDirectory: getApplicationSupportDirectory,
          ),
        ),
      ),
);

final databaseProvider = Provider<AppDatabase>((ref) {
  final demo = ref.watch(demoModeProvider);
  final db = ref.watch(databaseFactoryProvider)(demo);
  ref.onDispose(db.close);
  return db;
});

final repositoryProvider = Provider<LedgerRepository>(
  (ref) => LedgerRepository(ref.watch(databaseProvider)),
);

/// The whole ledger, recomputed whenever any table changes.
final ledgerProvider = StreamProvider<Ledger>(
  (ref) => ref.watch(repositoryProvider).watchLedger(),
);

/// Persists the demo-mode flag in a tiny file next to the database.
abstract final class ModeStore {
  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/mode.txt');
  }

  static Future<bool> read() async {
    try {
      final f = await _file();
      return await f.exists() && (await f.readAsString()).trim() == 'demo';
    } catch (_) {
      return false;
    }
  }

  static Future<void> write(bool demo) async {
    final f = await _file();
    await f.writeAsString(demo ? 'demo' : 'real');
  }
}
