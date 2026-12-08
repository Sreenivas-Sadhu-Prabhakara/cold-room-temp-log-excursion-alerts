import 'audit.dart';
import 'clock.dart';
import 'temperature.dart';

/// A change the record refuses, with the reason to show the user.
class LogException implements Exception {
  const LogException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Starting limits only: the real ones come from the product's spec, the
/// buyer and your HACCP plan.
enum ChamberKind {
  chiller('Chiller / cold room', 0, 400),
  freezer('Freezer', -2500, -1800),
  reefer('Reefer van (chilled)', 0, 500),
  custom('Other', 0, 800);

  const ChamberKind(this.label, this.defaultMin, this.defaultMax);
  final String label;
  final int defaultMin;
  final int defaultMax;

  static ChamberKind byName(String? n) =>
      values.firstWhere((k) => k.name == n, orElse: () => custom);
}

class Chamber {
  const Chamber({
    required this.id,
    required this.name,
    required this.kind,
    required this.minCenti,
    required this.maxCenti,
    this.intervalMinutes = 240,
    this.toleranceMinutes = 30,
  });

  factory Chamber.fromJson(Map<String, Object?> j) => Chamber(
    id: j['id']! as String,
    name: j['name']! as String,
    kind: ChamberKind.byName(j['kind'] as String?),
    minCenti: j['min']! as int,
    maxCenti: j['max']! as int,
    intervalMinutes: j['interval'] as int? ?? 240,
    toleranceMinutes: j['tolerance'] as int? ?? 30,
  );

  final String id;
  final String name;
  final ChamberKind kind;

  /// Acceptable band, inclusive, in hundredths of °C.
  final int minCenti;
  final int maxCenti;

  /// How often a reading is due. A longer silence is a logging gap.
  final int intervalMinutes;

  /// How long the temperature may be outside the band (a door opening, a
  /// defrost) before it counts as an excursion. From your HACCP plan.
  final int toleranceMinutes;

  /// Spacing between readings that counts as a gap in the record:
  /// one and a half intervals.
  int get gapMinutes => intervalMinutes + intervalMinutes ~/ 2;

  String get band => '${formatCenti(minCenti)} to ${degrees(maxCenti)}';

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'min': minCenti,
    'max': maxCenti,
    'interval': intervalMinutes,
    'tolerance': toleranceMinutes,
  };

  String get auditDetail =>
      'chamber $id · $name · ${kind.name} · limits $band · '
      'reading every $intervalMinutes min · tolerance $toleranceMinutes min';
}

enum ReadingSource {
  manual('manual'),
  sensor('sensor import');

  const ReadingSource(this.label);
  final String label;

  static ReadingSource byName(String? n) =>
      values.firstWhere((s) => s.name == n, orElse: () => manual);
}

class Reading {
  const Reading({
    required this.id,
    required this.chamberId,
    required this.at,
    required this.centi,
    required this.minCenti,
    required this.maxCenti,
    required this.enteredAt,
    this.source = ReadingSource.manual,
    this.by = '',
    this.note = '',
    this.voidReason,
  });

  factory Reading.fromJson(Map<String, Object?> j) => Reading(
    id: j['id']! as String,
    chamberId: j['chamber']! as String,
    at: j['at']! as int,
    centi: j['t']! as int,
    minCenti: j['min']! as int,
    maxCenti: j['max']! as int,
    enteredAt: j['entered']! as int,
    source: ReadingSource.byName(j['source'] as String?),
    by: j['by'] as String? ?? '',
    note: j['note'] as String? ?? '',
    voidReason: j['void'] as String?,
  );

  final String id;
  final String chamberId;

  /// When the temperature was read.
  final int at;
  final int centi;

  /// The chamber's limits when this reading was logged. Changing a
  /// chamber's limits later never re-judges past readings.
  final int minCenti;
  final int maxCenti;

  /// When it was typed in or imported: a manual reading entered long after
  /// [at] is flagged as a late (possibly back-filled) entry.
  final int enteredAt;
  final ReadingSource source;
  final String by;
  final String note;

  /// Set when the reading was struck out. It stays in the record.
  final String? voidReason;

  bool get isVoid => voidReason != null;
  bool get tooHigh => centi > maxCenti;
  bool get tooLow => centi < minCenti;
  bool get outOfRange => tooHigh || tooLow;

  /// Hundredths of a degree outside the band; 0 when inside.
  int get deviation => tooHigh
      ? centi - maxCenti
      : tooLow
      ? minCenti - centi
      : 0;

  Reading voided(String reason) => Reading(
    id: id,
    chamberId: chamberId,
    at: at,
    centi: centi,
    minCenti: minCenti,
    maxCenti: maxCenti,
    enteredAt: enteredAt,
    source: source,
    by: by,
    note: note,
    voidReason: reason,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'chamber': chamberId,
    'at': at,
    't': centi,
    'min': minCenti,
    'max': maxCenti,
    'entered': enteredAt,
    'source': source.name,
    if (by.isNotEmpty) 'by': by,
    if (note.isNotEmpty) 'note': note,
    'void': ?voidReason,
  };

  /// What the audit log holds for this reading. Any later edit to the
  /// stored reading makes it disagree with its log entry.
  String get auditDetail => oneLine(
    'reading $id · chamber $chamberId · ${formatStamp(at)} · '
    '${degrees(centi)} · limits ${formatCenti(minCenti)} to '
    '${formatCenti(maxCenti)} · ${source.name} · entered '
    '${formatStamp(enteredAt)} · by $by · note $note',
  );

  String get voidDetail => oneLine('reading $id · void · $voidReason');
}

/// What was done about an excursion: HACCP principle 5.
class CorrectiveAction {
  const CorrectiveAction({
    required this.id,
    required this.chamberId,
    required this.excursionStart,
    required this.text,
    required this.by,
    required this.at,
  });

  factory CorrectiveAction.fromJson(Map<String, Object?> j) => CorrectiveAction(
    id: j['id']! as String,
    chamberId: j['chamber']! as String,
    excursionStart: j['start']! as int,
    text: j['text']! as String,
    by: j['by'] as String? ?? '',
    at: j['at']! as int,
  );

  final String id;
  final String chamberId;

  /// Time of the first out-of-range reading of the excursion it answers.
  final int excursionStart;
  final String text;
  final String by;
  final int at;

  Map<String, Object?> toJson() => {
    'id': id,
    'chamber': chamberId,
    'start': excursionStart,
    'text': text,
    'by': by,
    'at': at,
  };

  String get auditDetail => oneLine(
    'action $id · chamber $chamberId · excursion from '
    '${formatStamp(excursionStart)} · $text · by $by',
  );
}

/// The whole record on this device.
class Book {
  const Book({
    this.site = '',
    this.licence = '',
    this.operator = '',
    this.lateMinutes = 60,
    this.chambers = const [],
    this.readings = const [],
    this.actions = const [],
    this.log = const [],
  });

  static const Book empty = Book();

  factory Book.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Not a cold-room log');
    }
    try {
      List<T> list<T>(String key, T Function(Map<String, Object?>) f) => [
        for (final e in (json[key] as List? ?? const []))
          f(e as Map<String, Object?>),
      ];
      return Book(
        site: json['site'] as String? ?? '',
        licence: json['licence'] as String? ?? '',
        operator: json['operator'] as String? ?? '',
        lateMinutes: json['lateMinutes'] as int? ?? 60,
        chambers: list('chambers', Chamber.fromJson),
        readings: list('readings', Reading.fromJson),
        actions: list('actions', CorrectiveAction.fromJson),
        log: list('log', AuditEntry.fromJson),
      );
    } on TypeError {
      throw const FormatException('Not a cold-room log');
    }
  }

  /// Business name printed on reports.
  final String site;

  /// FSSAI licence / registration no. or FDA-PH LTO no., as declared.
  final String licence;

  /// Default "read by" name for new readings.
  final String operator;

  /// A manual reading typed in more than this many minutes after it was
  /// taken is flagged as a late entry.
  final int lateMinutes;

  final List<Chamber> chambers;
  final List<Reading> readings;
  final List<CorrectiveAction> actions;
  final List<AuditEntry> log;

  Map<String, Object?> toJson() => {
    'version': 1,
    'site': site,
    'licence': licence,
    'operator': operator,
    'lateMinutes': lateMinutes,
    'chambers': [for (final c in chambers) c.toJson()],
    'readings': [for (final r in readings) r.toJson()],
    'actions': [for (final a in actions) a.toJson()],
    'log': [for (final e in log) e.toJson()],
  };

  Book _copy({
    String? site,
    String? licence,
    String? operator,
    int? lateMinutes,
    List<Chamber>? chambers,
    List<Reading>? readings,
    List<CorrectiveAction>? actions,
    required List<AuditEntry> log,
  }) => Book(
    site: site ?? this.site,
    licence: licence ?? this.licence,
    operator: operator ?? this.operator,
    lateMinutes: lateMinutes ?? this.lateMinutes,
    chambers: chambers ?? this.chambers,
    readings: readings ?? this.readings,
    actions: actions ?? this.actions,
    log: log,
  );

  List<AuditEntry> _logged(int now, String kind, String detail) => [
    ...log,
    AuditEntry.after(log, now, kind, detail),
  ];

  Chamber? chamber(String id) {
    for (final c in chambers) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Readings of one chamber, oldest first, voided ones included.
  List<Reading> readingsOf(String chamberId) =>
      readings.where((r) => r.chamberId == chamberId).toList()
        ..sort((a, b) => a.at.compareTo(b.at));

  List<CorrectiveAction> actionsFor(String chamberId, int excursionStart) =>
      actions
          .where(
            (a) =>
                a.chamberId == chamberId && a.excursionStart == excursionStart,
          )
          .toList();

  Book withSettings({
    required String site,
    required String licence,
    required String operator,
    required int lateMinutes,
    required int now,
  }) {
    if (lateMinutes < 1) {
      throw const LogException(
        'Late-entry threshold must be at least 1 minute',
      );
    }
    final s = oneLine(site), l = oneLine(licence), o = oneLine(operator);
    return _copy(
      site: s,
      licence: l,
      operator: o,
      lateMinutes: lateMinutes,
      log: _logged(
        now,
        'settings',
        'site $s · licence $l · late entry after $lateMinutes min',
      ),
    );
  }

  void _checkChamber(Chamber c) {
    if (c.name.trim().isEmpty) throw const LogException('Name the chamber');
    if (c.minCenti >= c.maxCenti) {
      throw const LogException('The lowest limit must be below the highest');
    }
    if (c.intervalMinutes < 1) {
      throw const LogException('Reading interval must be at least 1 minute');
    }
    if (c.toleranceMinutes < 0) {
      throw const LogException('Tolerance cannot be negative');
    }
    final clash = chambers.any(
      (o) =>
          o.id != c.id &&
          o.name.trim().toLowerCase() == c.name.trim().toLowerCase(),
    );
    if (clash) {
      throw LogException('There is already a chamber called ${c.name}');
    }
  }

  Book addChamber(Chamber c, int now) {
    _checkChamber(c);
    return _copy(
      chambers: [...chambers, c],
      log: _logged(now, 'chamber.add', c.auditDetail),
    );
  }

  /// New limits apply to readings logged from now on.
  Book updateChamber(Chamber c, int now) {
    if (chamber(c.id) == null) throw const LogException('No such chamber');
    _checkChamber(c);
    return _copy(
      chambers: [for (final o in chambers) o.id == c.id ? c : o],
      log: _logged(now, 'chamber.edit', c.auditDetail),
    );
  }

  void _checkReading(Reading r, int now) {
    if (chamber(r.chamberId) == null) {
      throw const LogException('No such chamber');
    }
    if (r.at > now + 5) {
      throw const LogException('A reading cannot be in the future');
    }
    final clash = readings.any(
      (o) => o.chamberId == r.chamberId && o.at == r.at && !o.isVoid,
    );
    if (clash) {
      throw LogException(
        'There is already a reading at ${formatStamp(r.at)}. '
        'Void it first if it was wrong.',
      );
    }
  }

  Book addReading(Reading r, int now) {
    _checkReading(r, now);
    return _copy(
      readings: [...readings, r],
      log: _logged(now, 'reading.add', r.auditDetail),
    );
  }

  /// Adds every reading not already in the record at the same minute.
  /// Returns the new book and how many were skipped as duplicates.
  (Book, int) importReadings(List<Reading> batch, int now) {
    var book = this;
    var skipped = 0;
    for (final r in batch) {
      try {
        book = book.addReading(r, now);
      } on LogException {
        skipped++;
      }
    }
    return (book, skipped);
  }

  /// Strikes a reading out. It stays in the record and the report, marked.
  Book voidReading(String id, String reason, int now) {
    final why = oneLine(reason);
    if (why.isEmpty) throw const LogException('Say why the reading is void');
    final r = readings.where((r) => r.id == id).firstOrNull;
    if (r == null) throw const LogException('No such reading');
    if (r.isVoid) throw const LogException('That reading is already void');
    final v = r.voided(why);
    return _copy(
      readings: [for (final o in readings) o.id == id ? v : o],
      log: _logged(now, 'reading.void', v.voidDetail),
    );
  }

  Book addAction(CorrectiveAction a, int now) {
    if (chamber(a.chamberId) == null) {
      throw const LogException('No such chamber');
    }
    if (oneLine(a.text).isEmpty) {
      throw const LogException('Describe what was done');
    }
    return _copy(
      actions: [...actions, a],
      log: _logged(now, 'action.add', a.auditDetail),
    );
  }
}

/// Checks the chain and that every stored reading, void and action still
/// matches what the log recorded when it was made. Returns the problems;
/// empty means the record is intact.
List<String> verifyBook(Book book) {
  final problems = <String>[];
  final chain = verifyChain(book.log);
  if (!chain.ok) {
    problems.add('Audit log entry ${chain.brokenAt}: ${chain.reason}');
  }
  final details = <String, Set<String>>{};
  for (final e in book.log) {
    (details[e.kind] ??= <String>{}).add(e.detail);
  }
  bool has(String kind, String detail) =>
      details[kind]?.contains(detail) ?? false;
  for (final r in book.readings) {
    if (!has('reading.add', r.auditDetail)) {
      problems.add(
        'Reading at ${formatStamp(r.at)} (${degrees(r.centi)}) does not '
        'match the audit log',
      );
    }
    if (r.isVoid && !has('reading.void', r.voidDetail)) {
      problems.add(
        'The void of the reading at ${formatStamp(r.at)} is not in the log',
      );
    }
  }
  for (final a in book.actions) {
    if (!has('action.add', a.auditDetail)) {
      problems.add(
        'Corrective action "${a.text}" does not match the audit log',
      );
    }
  }
  final logged = book.log.where((e) => e.kind == 'reading.add').length;
  if (logged != book.readings.length) {
    problems.add(
      'The log records $logged readings but ${book.readings.length} are stored',
    );
  }
  return problems;
}
