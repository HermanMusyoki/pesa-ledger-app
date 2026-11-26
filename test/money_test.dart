import 'package:flutter_test/flutter_test.dart';
import 'package:pesa_ledger/core/dates.dart';
import 'package:pesa_ledger/core/money.dart';

void main() {
  group('formatKsh', () {
    test('formats whole shillings with thousands separators', () {
      expect(formatKsh(ksh(32000)), 'KSh 32,000');
      expect(formatKsh(ksh(1234567)), 'KSh 1,234,567');
      expect(formatKsh(0), 'KSh 0');
      expect(formatKsh(ksh(999)), 'KSh 999');
    });

    test('shows cents only when present', () {
      expect(formatKsh(125050), 'KSh 1,250.50');
      expect(formatKsh(5), 'KSh 0.05');
    });

    test('signs', () {
      expect(formatKsh(-ksh(30)), '-KSh 30');
      expect(formatKsh(ksh(30), signed: true), '+KSh 30');
    });
  });

  group('parseKshToMinor', () {
    test('accepts common inputs', () {
      expect(parseKshToMinor('32000'), ksh(32000));
      expect(parseKshToMinor('32,000'), ksh(32000));
      expect(parseKshToMinor(' KSh 32,000 '), ksh(32000));
      expect(parseKshToMinor('1250.5'), 125050);
      expect(parseKshToMinor('1250.05'), 125005);
      expect(parseKshToMinor('0'), 0);
    });

    test('rejects bad inputs', () {
      expect(parseKshToMinor(''), isNull);
      expect(parseKshToMinor('-5'), isNull);
      expect(parseKshToMinor('12.345'), isNull);
      expect(parseKshToMinor('abc'), isNull);
      expect(parseKshToMinor('1.2.3'), isNull);
    });

    test('avoids floating point error', () {
      // 0.1 + 0.2 style inputs stay exact.
      expect(parseKshToMinor('0.10')! + parseKshToMinor('0.20')!, 30);
      expect(parseKshToMinor('19.99'), 1999);
    });

    test('round-trips through the input formatter', () {
      for (final m in [0, 5, 50, 125050, ksh(32000)]) {
        expect(parseKshToMinor(formatMinorForInput(m)), m);
      }
    });
  });

  group('Month', () {
    test('contains dates by string range', () {
      const nov = Month(2026, 11);
      expect(nov.containsIso('2026-11-01'), isTrue);
      expect(nov.containsIso('2026-11-30'), isTrue);
      expect(nov.containsIso('2026-12-01'), isFalse);
      expect(nov.containsIso('2026-10-31'), isFalse);
    });

    test('rolls over years', () {
      expect(const Month(2026, 12).next, const Month(2027, 1));
      expect(const Month(2026, 1).previous, const Month(2025, 12));
    });
  });
}
