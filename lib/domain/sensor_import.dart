import 'clock.dart';
import 'csv.dart';
import 'temperature.dart';

/// Reads the CSV that cheap USB / Bluetooth data loggers export (through
/// their own phone or PC app) into timed readings. It looks, on each row,
/// for the first field that is a date-time (or a date followed by a time)
/// and takes the next number after it as the temperature. A leading row
/// number, a header, humidity or battery columns are all ignored.

/// How to read a date written with slashes or dots, e.g. 08/12/2026.
enum DateOrder {
  dmy('Day first: 08/12 = 8 Dec'),
  mdy('Month first: 12/08 = 8 Dec');

  const DateOrder(this.label);
  final String label;
}

class SensorPoint {
  const SensorPoint(this.at, this.centi);
  final int at;
  final int centi;
}

class SensorImport {
  const SensorImport(this.points, this.skipped);

  /// Oldest first, one per minute.
  final List<SensorPoint> points;

  /// Line number (1-based) and why it was not used.
  final List<(int, String)> skipped;
}

final _slashDate = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$');
final _time = RegExp(
  r'^(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?\s*([AaPp][Mm])?$',
);

/// "hh:mm[:ss] [AM|PM]" -> (hour, minute), or null.
(int, int)? _parseTime(String s) {
  final m = _time.firstMatch(s.trim());
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final mi = int.parse(m.group(2)!);
  final ampm = m.group(4)?.toLowerCase();
  if (ampm != null) {
    if (h < 1 || h > 12) return null;
    if (ampm == 'am' && h == 12) h = 0;
    if (ampm == 'pm' && h != 12) h += 12;
  }
  if (h > 23 || mi > 59) return null;
  return (h, mi);
}

/// A date alone (midnight) in ISO or slash form, or null.
int? _parseDate(String s, DateOrder order) {
  final iso = RegExp(r'^\d{4}-\d{1,2}-\d{1,2}$').hasMatch(s.trim());
  if (iso) return parseStamp(s);
  final m = _slashDate.firstMatch(s.trim());
  if (m == null) return null;
  final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!);
  final y = int.parse(m.group(3)!);
  return order == DateOrder.dmy ? stampFrom(y, b, a) : stampFrom(y, a, b);
}

/// A full date-time in one field, or null.
int? parseSensorStamp(String field, DateOrder order) {
  final s = field.trim();
  final iso = parseStamp(s);
  if (iso != null && s.length > 10) return iso;
  final split = s.indexOf(RegExp(r'[ T]'));
  if (split < 0) return null;
  final day = _parseDate(s.substring(0, split), order);
  final t = _parseTime(s.substring(split + 1));
  if (day == null || t == null) return null;
  return day + t.$1 * 60 + t.$2;
}

/// A temperature field: "4.2", "-18,5", "4.2°C", "39.6 F".
int? _parseTemp(String field, bool fahrenheit) {
  final s = field.trim().replaceAll(RegExp(r'\s*°?\s*[CcFf]$'), '');
  final v = parseCenti(s);
  if (v == null) return null;
  return fahrenheit ? fahrenheitToCelsiusCenti(v) : v;
}

String _separatorOf(String text) {
  final first = text
      .split('\n')
      .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  if (first.contains('\t')) return '\t';
  if (first.contains(';')) return ';';
  return ',';
}

SensorImport parseSensorCsv(
  String text, {
  bool fahrenheit = false,
  DateOrder order = DateOrder.dmy,
}) {
  final List<List<String>> rows;
  try {
    rows = parseCsv(text, sep: _separatorOf(text));
  } on FormatException catch (e) {
    return SensorImport(const [], [(0, e.message)]);
  }
  final byMinute = <int, SensorPoint>{};
  final skipped = <(int, String)>[];

  for (var n = 0; n < rows.length; n++) {
    final row = rows[n];
    final line = n + 1;
    int? at;
    var next = 0;
    for (var i = 0; i < row.length && at == null; i++) {
      at = parseSensorStamp(row[i], order);
      next = i + 1;
      if (at == null && i + 1 < row.length) {
        final day = _parseDate(row[i], order);
        final t = _parseTime(row[i + 1]);
        if (day != null && t != null) {
          at = day + t.$1 * 60 + t.$2;
          next = i + 2;
        }
      }
    }
    if (at == null) {
      skipped.add((line, 'no date and time'));
      continue;
    }
    int? centi;
    for (var i = next; i < row.length && centi == null; i++) {
      centi = _parseTemp(row[i], fahrenheit);
    }
    if (centi == null) {
      skipped.add((line, 'no temperature after the time'));
      continue;
    }
    if (byMinute.containsKey(at)) {
      skipped.add((line, 'second reading in minute ${formatStamp(at)}'));
      continue;
    }
    byMinute[at] = SensorPoint(at, centi);
  }

  final points = byMinute.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  return SensorImport(points, skipped);
}
