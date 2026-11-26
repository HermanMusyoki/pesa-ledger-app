import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../ui/common.dart';
import '../transactions/txn_presenter.dart';
import 'backup_codec.dart';

String backupFileName() => 'pesa-ledger-backup-${todayIso()}.json';

/// Lets the user choose where to save the backup (Downloads, Drive...).
Future<void> saveBackupToDevice(BuildContext context, WidgetRef ref) async {
  try {
    final ledger = await ref.read(repositoryProvider).loadLedger();
    final bytes = Uint8List.fromList(utf8.encode(encodeBackup(ledger)));
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save backup',
      fileName: backupFileName(),
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (context.mounted && uri != null) showMessage(context, 'Backup saved');
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not save the backup: $e');
  }
}

/// Opens the share sheet (WhatsApp to self, Gmail, Drive...).
Future<void> shareBackup(BuildContext context, WidgetRef ref) async {
  try {
    final ledger = await ref.read(repositoryProvider).loadLedger();
    final bytes = Uint8List.fromList(utf8.encode(encodeBackup(ledger)));
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/json',
            name: backupFileName(),
          ),
        ],
        fileNameOverrides: [backupFileName()],
        subject: 'Pesa Ledger backup',
      ),
    );
  } catch (e) {
    if (context.mounted) showMessage(context, 'Could not share the backup: $e');
  }
}

/// Picks a file, validates it, shows what will be restored and replaces all
/// data only after confirmation. Any failure leaves current data untouched.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final PlatformFile? file;
  try {
    file = await FilePicker.pickFile(
      dialogTitle: 'Choose a Pesa Ledger backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
  } catch (e) {
    if (context.mounted) {
      showMessage(context, 'Could not open the file picker: $e');
    }
    return;
  }
  if (file == null || !context.mounted) return;

  final ParsedBackup parsed;
  try {
    final text = await file.xFile.readAsString();
    parsed = decodeBackup(text);
  } on BackupFormatException catch (e) {
    if (context.mounted) {
      await _info(context, 'This backup cannot be restored', e.message);
    }
    return;
  } catch (e) {
    if (context.mounted) {
      await _info(
        context,
        'This backup cannot be restored',
        'The file could not be read ($e).',
      );
    }
    return;
  }
  if (!context.mounted) return;

  final current = await ref.read(repositoryProvider).loadLedger();
  if (!context.mounted) return;
  final range = parsed.dateRange;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Replace all data?'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('From ${file!.name}', style: Theme.of(c).textTheme.bodySmall),
            if (parsed.exportedAt != null)
              Text(
                'Made ${parsed.exportedAt!.toLocal().toString().substring(0, 16)}',
                style: Theme.of(c).textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            Text(
              '${parsed.accountCount} accounts · ${parsed.transactionCount} transactions',
            ),
            Text(
              '${parsed.stockItemCount} stock purchases · ${parsed.projectCount} projects',
            ),
            if (range != null)
              Text('${longDate(range.$1)} to ${longDate(range.$2)}'),
            const SizedBox(height: 8),
            Text(
              'Total balance after restore: ${formatKsh(parsed.ledger.totalBalance)}',
            ),
            const SizedBox(height: 12),
            Text(
              'Your current ${current.txns.length} transactions and ${current.accounts.length} accounts '
              'will be replaced. Consider saving a backup of them first.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Replace and restore'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  try {
    await ref.read(repositoryProvider).replaceAll(parsed.ledger);
    if (context.mounted) showMessage(context, 'Backup restored');
  } catch (e) {
    if (context.mounted) {
      await _info(
        context,
        'Restore failed',
        'Nothing was changed. Your existing data is intact.\n\n$e',
      );
    }
  }
}

Future<void> _info(BuildContext context, String title, String message) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('OK'),
          ),
        ],
      ),
    );
