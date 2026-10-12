/// Normalises a South African mobile number to E.164 (`+27XXXXXXXXX`).
/// Accepts `082 123 4567`, `82 123 4567`, `+27 82 123 4567`, `27821234567`.
/// Returns null if it isn't a valid SA mobile number (starts 6, 7 or 8).
String? normalizeSaMobile(String input) {
  var digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('27') && digits.length == 11) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0') && digits.length == 10) {
    digits = digits.substring(1);
  }
  if (digits.length != 9) return null;
  if (!'678'.contains(digits[0])) return null;
  return '+27$digits';
}

/// `+27821234567` -> `+27 82 123 4567`.
String formatSaMobile(String e164) {
  final d = e164.replaceAll(RegExp(r'\D'), '');
  if (d.length != 11 || !d.startsWith('27')) return e164;
  return '+27 ${d.substring(2, 4)} ${d.substring(4, 7)} ${d.substring(7)}';
}
