/// Reads an amount typed by the user, such as `84`, `84.5` or `84,50`, as
/// whole cents. Returns `null` when [text] is not an amount.
int? parseCents(String text) {
  final match = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$').firstMatch(text.trim());
  if (match == null) return null;
  final whole = int.parse(match[1] ?? '0');
  final fraction = (match[2] ?? '').padRight(2, '0');
  return whole * 100 + int.parse(fraction.isEmpty ? '0' : fraction);
}

/// Writes [cents] as an amount with two decimals, such as `84.50`.
String formatCents(int cents) {
  final sign = cents < 0 ? '-' : '';
  final value = cents.abs();
  return '$sign${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';
}
