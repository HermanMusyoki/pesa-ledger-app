import 'package:material_ui/material_ui.dart';

const _seed = Color(0xFF1F6F50);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [MoneyColors.forBrightness(brightness)],
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero),
  );
}

/// Colours for money in and out. Always paired with an icon or sign in the
/// UI so meaning never relies on colour alone. Both meet 4.5:1 contrast on
/// the matching surface.
class MoneyColors extends ThemeExtension<MoneyColors> {
  const MoneyColors({required this.moneyIn, required this.moneyOut});

  factory MoneyColors.forBrightness(Brightness b) => b == Brightness.light
      ? const MoneyColors(
          moneyIn: Color(0xFF1B6B36),
          moneyOut: Color(0xFFB3261E),
        )
      : const MoneyColors(
          moneyIn: Color(0xFF7EDB9A),
          moneyOut: Color(0xFFFFB4AB),
        );

  final Color moneyIn;
  final Color moneyOut;

  static MoneyColors of(BuildContext context) =>
      Theme.of(context).extension<MoneyColors>() ??
      MoneyColors.forBrightness(Theme.of(context).brightness);

  @override
  MoneyColors copyWith({Color? moneyIn, Color? moneyOut}) => MoneyColors(
    moneyIn: moneyIn ?? this.moneyIn,
    moneyOut: moneyOut ?? this.moneyOut,
  );

  @override
  MoneyColors lerp(MoneyColors? other, double t) {
    if (other == null) return this;
    return MoneyColors(
      moneyIn: Color.lerp(moneyIn, other.moneyIn, t)!,
      moneyOut: Color.lerp(moneyOut, other.moneyOut, t)!,
    );
  }
}
