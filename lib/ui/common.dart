import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../app/theme.dart';
import '../core/money.dart';
import '../domain/models.dart';

enum AmountTone { moneyIn, moneyOut, neutral }

/// An amount with an icon and sign so in/out is clear without colour.
class AmountText extends StatelessWidget {
  const AmountText(
    this.minor, {
    super.key,
    this.tone = AmountTone.neutral,
    this.style,
    this.showIcon = true,
  });

  final int minor;
  final AmountTone tone;
  final TextStyle? style;
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final colors = MoneyColors.of(context);
    final base = style ?? Theme.of(context).textTheme.titleMedium!;
    final (color, icon, prefix, label) = switch (tone) {
      AmountTone.moneyIn => (colors.moneyIn, Icons.south_west, '+', 'Money in'),
      AmountTone.moneyOut => (
        colors.moneyOut,
        Icons.north_east,
        '-',
        'Money out',
      ),
      AmountTone.neutral => (
        base.color ?? Theme.of(context).colorScheme.onSurface,
        null,
        '',
        '',
      ),
    };
    final text = '$prefix${formatKsh(minor.abs())}';
    final display = tone == AmountTone.neutral ? formatKsh(minor) : text;
    return Semantics(
      label: label.isEmpty ? display : '$label ${formatKsh(minor.abs())}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon && icon != null) ...[
            Icon(icon, size: (base.fontSize ?? 16) * 0.95, color: color),
            const SizedBox(width: 2),
          ],
          Text(
            display,
            style: base.copyWith(
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

AmountTone toneFor(TxnType type) => switch (type) {
  TxnType.income || TxnType.sale => AmountTone.moneyIn,
  TxnType.expense || TxnType.stockPurchase => AmountTone.moneyOut,
  TxnType.transfer => AmountTone.neutral,
};

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: t.titleMedium),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: t.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: EmptyState(
      icon: Icons.error_outline,
      title: 'Something went wrong',
      message: message,
    ),
  );
}

class DemoBanner extends ConsumerWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(
                Icons.science_outlined,
                size: 18,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Demo mode: sample data, separate from your real books',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
              TextButton(
                onPressed: () => ref.read(demoModeProvider.notifier).set(false),
                child: const Text('Exit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData accountIcon(AccountKind kind) => switch (kind) {
  AccountKind.mpesa => Icons.phone_android,
  AccountKind.bank => Icons.account_balance,
  AccountKind.cash => Icons.payments_outlined,
  AccountKind.other => Icons.wallet_outlined,
};

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
