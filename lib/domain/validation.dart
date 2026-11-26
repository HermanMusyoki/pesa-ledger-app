/// Input validation shared by forms and the repository. Returning
/// human-readable messages keeps the UI and the data layer consistent.
library;

/// Thrown when a change would break the books (for example selling more than
/// is in stock). [message] is written for the user.
class LedgerException implements Exception {
  const LedgerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The largest single amount accepted: KSh 1 billion. Catches typos like an
/// extra few zeros and keeps sums far from integer limits.
const int maxAmountMinor = 100000000000;

String? validateAmount(
  int? minor, {
  String label = 'Amount',
  bool allowZero = false,
}) {
  if (minor == null) return 'Enter a valid $label, e.g. 1500 or 1,500.50';
  if (minor < 0) return '$label cannot be negative';
  if (minor == 0 && !allowZero) return '$label must be more than zero';
  if (minor > maxAmountMinor) return '$label is too large';
  return null;
}

String? validateQuantity(int? qty) {
  if (qty == null) return 'Enter a whole number of units';
  if (qty <= 0) return 'Quantity must be at least 1';
  if (qty > 100000) return 'Quantity is too large';
  return null;
}

String? validateTransferAccounts(int? fromId, int? toId) {
  if (fromId == null) return 'Choose the account the money leaves';
  if (toId == null) return 'Choose the account the money goes to';
  if (fromId == toId) return 'Choose two different accounts';
  return null;
}

String? validateRequiredText(String? value, String label) {
  if (value == null || value.trim().isEmpty) return 'Enter $label';
  if (value.trim().length > 120) return '$label is too long';
  return null;
}
