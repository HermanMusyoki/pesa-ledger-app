/// Money is stored and calculated as integer minor units (cents).
/// KSh 1 = 100 minor units. Never use doubles for money.
library;

const int minorPerShilling = 100;

/// Formats [minor] as Kenyan shillings, e.g. `KSh 32,000` or `KSh 1,250.50`.
///
/// Cents are shown only when non-zero. Negative amounts get a leading minus.
/// When [signed] is true, positive amounts get a leading `+`.
String formatKsh(int minor, {bool signed = false}) {
  final negative = minor < 0;
  final abs = minor.abs();
  final shillings = abs ~/ minorPerShilling;
  final cents = abs % minorPerShilling;
  final whole = _groupThousands(shillings);
  final body = cents == 0
      ? 'KSh $whole'
      : 'KSh $whole.${cents.toString().padLeft(2, '0')}';
  if (negative) return '-$body';
  if (signed && minor > 0) return '+$body';
  return body;
}

/// Formats [minor] for an editable text field, e.g. `32000` or `1250.5`.
String formatMinorForInput(int minor) {
  final shillings = minor ~/ minorPerShilling;
  final cents = minor.abs() % minorPerShilling;
  if (cents == 0) return '$shillings';
  final c = cents.toString().padLeft(2, '0');
  return '$shillings.${c.endsWith('0') ? c.substring(0, 1) : c}';
}

String _groupThousands(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Parses user input like `32000`, `32,000`, `KSh 32,000` or `1250.50`
/// into minor units without going through floating point.
///
/// Returns null for empty, negative, malformed input or more than two
/// decimal places.
int? parseKshToMinor(String input) {
  var s = input.trim().replaceAll(',', '').replaceAll(' ', '');
  if (s.toLowerCase().startsWith('ksh')) s = s.substring(3);
  if (s.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{0,2}))?$').firstMatch(s);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  if (whole == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  // Guard against overflow from absurd input (well beyond any real balance).
  if (match.group(1)!.length > 13) return null;
  return whole * minorPerShilling + int.parse(fraction);
}

/// Converts whole shillings to minor units. Handy for tests and seeding.
int ksh(int shillings) => shillings * minorPerShilling;
