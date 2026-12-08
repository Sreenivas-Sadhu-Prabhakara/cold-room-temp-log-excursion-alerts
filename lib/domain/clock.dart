/// Times are whole minutes on the site's wall clock, counted from
/// 1970-01-01 00:00 as if it were UTC. A cold room is in one place, so the
/// log never needs a time zone, and minute arithmetic stays exact.
library;

const int minutesPerDay = 24 * 60;

/// The wall-clock minute of a local [DateTime].
int stampOf(DateTime local) =>
    DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    ).millisecondsSinceEpoch ~/
    60000;

DateTime _utc(int stamp) =>
    DateTime.fromMillisecondsSinceEpoch(stamp * 60000, isUtc: true);

String _two(int n) => n.toString().padLeft(2, '0');

/// "2026-12-08".
String dayOf(int stamp) {
  final d = _utc(stamp);
  return '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
}

/// "06:05".
String timeOf(int stamp) {
  final d = _utc(stamp);
  return '${_two(d.hour)}:${_two(d.minute)}';
}

/// "2026-12-08 06:05".
String formatStamp(int stamp) => '${dayOf(stamp)} ${timeOf(stamp)}';

/// Builds a stamp from parts, or null if the date or time does not exist.
int? stampFrom(int y, int mo, int d, [int h = 0, int mi = 0]) {
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59) return null;
  if (h < 0 || mi < 0 || y < 1970 || y > 9999) return null;
  final t = DateTime.utc(y, mo, d, h, mi);
  if (t.month != mo || t.day != d) return null; // 31 April, 29 Feb 2027
  return t.millisecondsSinceEpoch ~/ 60000;
}

final _stamp = RegExp(
  r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?)?$',
);

/// Parses "2026-12-08 06:05", "2026-12-08T06:05:30" or a bare
/// "2026-12-08" (midnight). Seconds are dropped. Null if not a real time.
int? parseStamp(String input) {
  final m = _stamp.firstMatch(input.trim());
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i) ?? '0');
  return stampFrom(g(1), g(2), g(3), g(4), g(5));
}

/// Midnight at the start of a "yyyy-mm-dd" day, or null.
int? dayStart(String isoDate) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(isoDate.trim());
  if (m == null) return null;
  return stampFrom(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// "45 min", "2 h 05 min", "3 d 4 h".
String duration(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes < minutesPerDay) {
    return '${minutes ~/ 60} h ${_two(minutes % 60)} min';
  }
  final d = minutes ~/ minutesPerDay;
  final h = (minutes % minutesPerDay) ~/ 60;
  return h == 0 ? '$d d' : '$d d $h h';
}
