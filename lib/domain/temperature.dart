/// Temperatures are held as whole hundredths of a degree Celsius ("centi"),
/// so 4.00 against a limit of 4.00 is equal, never "slightly over", and
/// nothing drifts through binary floating point.
library;

/// Parses "4", "-18.5", "−0.25", "+3.1" into hundredths of °C.
/// More than two decimals are rounded half away from zero.
/// Returns null for anything that is not a plain decimal number.
int? parseCenti(String input) {
  var s = input.trim().replaceAll('−', '-').replaceAll(',', '.');
  if (s.endsWith('°C')) s = s.substring(0, s.length - 2).trim();
  final m = RegExp(r'^([+-]?)(\d{1,4})(?:\.(\d+))?$').firstMatch(s);
  if (m == null) return null;
  final negative = m.group(1) == '-';
  final whole = int.parse(m.group(2)!);
  final frac = m.group(3) ?? '';
  var hundredths = int.parse('${frac}00'.substring(0, 2));
  if (frac.length > 2 && frac.codeUnitAt(2) >= 0x35) hundredths++; // '5'
  final value = whole * 100 + hundredths;
  return negative ? -value : value;
}

/// Converts hundredths of °F to hundredths of °C, rounded half away from zero.
int fahrenheitToCelsiusCenti(int centiF) => roundDiv((centiF - 3200) * 5, 9);

/// [n] / [d] for d > 0, rounded half away from zero.
int roundDiv(int n, int d) {
  final q = n.abs() ~/ d;
  final m = (n.abs() % d) * 2 >= d ? q + 1 : q;
  return n < 0 ? -m : m;
}

/// "4.0", "-18.5", "3.25": one decimal unless the second one is needed.
String formatCenti(int centi) {
  final sign = centi < 0 ? '-' : '';
  final a = centi.abs();
  final whole = a ~/ 100;
  final frac = a % 100;
  if (frac % 10 == 0) return '$sign$whole.${frac ~/ 10}';
  return '$sign$whole.${frac.toString().padLeft(2, '0')}';
}

/// "4.0 °C".
String degrees(int centi) => '${formatCenti(centi)} °C';

/// Difference in degrees, always positive: "2.5 °C".
String delta(int centi) => degrees(centi.abs());
