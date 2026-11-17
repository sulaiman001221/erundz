/// Money is stored and moved as integer cents; rands only exist on screen.
String formatRand(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final rands = abs ~/ 100;
  final rem = abs % 100;
  final body = rem == 0 ? '$rands' : '$rands.${rem.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}R$body';
}

int randsToCents(int rands) => rands * 100;
