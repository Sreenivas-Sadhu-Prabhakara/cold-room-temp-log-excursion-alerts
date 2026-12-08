import 'clock.dart';
import 'model.dart';
import 'temperature.dart';

/// How a chamber's period reads to an auditor.
enum Verdict {
  inControl('IN CONTROL'),
  check('CHECK'),
  excursion('EXCURSION');

  const Verdict(this.label);
  final String label;
}

enum Severity { check, breach }

class Finding {
  const Finding(this.severity, this.message);
  final Severity severity;
  final String message;
  @override
  String toString() => '${severity.name}: $message';
}

/// How serious a run of out-of-range readings is, given that nobody knows
/// what the temperature did between two readings.
enum ExcursionClass {
  /// Out of range for longer than the tolerance, between readings that
  /// both show it.
  excursion('Excursion'),

  /// Readings are too far apart to prove it was brief: it may have been
  /// out of range for longer than the tolerance.
  possible('Possible excursion'),

  /// Even at worst, back in range within the tolerance.
  brief('Brief, within tolerance');

  const ExcursionClass(this.label);
  final String label;
}

/// A run of consecutive out-of-range readings.
class Excursion {
  const Excursion({
    required this.start,
    required this.lastOut,
    required this.lastInBefore,
    required this.end,
    required this.peakCenti,
    required this.high,
    required this.count,
  });

  /// First out-of-range reading.
  final int start;

  /// Last out-of-range reading of the run.
  final int lastOut;

  /// The in-range reading before it, if any: it went out after this.
  final int? lastInBefore;

  /// The first reading back in range; null while still out.
  final int? end;

  /// The worst reading.
  final int peakCenti;
  final bool high;
  final int count;

  bool get ongoing => end == null;

  /// Proven: out of range at both of these readings.
  int get observedMinutes => lastOut - start;

  /// At worst: from the last good reading to the next good one (or now).
  int worstMinutes(int now) => (end ?? now) - (lastInBefore ?? start);

  ExcursionClass classify(int toleranceMinutes, int now) {
    if (observedMinutes > toleranceMinutes) return ExcursionClass.excursion;
    if (worstMinutes(now) > toleranceMinutes) return ExcursionClass.possible;
    return ExcursionClass.brief;
  }

  String describe(int now) {
    final dir = high ? 'high' : 'low';
    final span = observedMinutes == 0
        ? 'one reading'
        : '$count readings over ${duration(observedMinutes)}';
    final until = ongoing
        ? 'still out of range'
        : 'back in range ${formatStamp(end!)}';
    return '${formatStamp(start)}: $dir, peak ${degrees(peakCenti)}, $span, '
        '$until (at worst ${duration(worstMinutes(now))})';
  }
}

/// Readings further apart than the chamber's gap allowance.
class Gap {
  const Gap(this.from, this.to);
  final int from;

  /// Null when the gap runs up to now (a reading is overdue).
  final int? to;
  int minutes(int now) => (to ?? now) - from;
}

/// Runs of out-of-range readings in [readings] (one chamber, oldest first;
/// void readings are ignored).
List<Excursion> findExcursions(List<Reading> readings) {
  final live = readings.where((r) => !r.isVoid).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  final out = <Excursion>[];
  int? lastIn;
  Reading? first;
  Reading? peak;
  Reading? last;
  var count = 0;

  void close(int? end) {
    out.add(
      Excursion(
        start: first!.at,
        lastOut: last!.at,
        lastInBefore: lastIn,
        end: end,
        peakCenti: peak!.centi,
        high: peak.tooHigh,
        count: count,
      ),
    );
    first = null;
  }

  for (final r in live) {
    if (r.outOfRange) {
      if (first == null) {
        first = r;
        peak = r;
        count = 0;
      } else if (r.deviation > peak!.deviation) {
        peak = r;
      }
      last = r;
      count++;
    } else {
      if (first != null) close(r.at);
      lastIn = r.at;
    }
  }
  if (first != null) close(null);
  return out;
}

/// Silences longer than [gapMinutes] between readings, and up to [now].
List<Gap> findGaps(List<Reading> readings, int gapMinutes, int now) {
  final live = readings.where((r) => !r.isVoid).map((r) => r.at).toList()
    ..sort();
  final gaps = <Gap>[];
  for (var i = 1; i < live.length; i++) {
    if (live[i] - live[i - 1] > gapMinutes) gaps.add(Gap(live[i - 1], live[i]));
  }
  if (live.isNotEmpty && now - live.last > gapMinutes) {
    gaps.add(Gap(live.last, null));
  }
  return gaps;
}

/// Manual readings typed in more than [lateMinutes] after they were taken.
List<Reading> lateEntries(List<Reading> readings, int lateMinutes) => readings
    .where(
      (r) =>
          !r.isVoid &&
          r.source == ReadingSource.manual &&
          r.enteredAt - r.at > lateMinutes,
    )
    .toList();

enum StatusKind {
  noData('NO READINGS'),
  ok('OK'),
  overdue('READING OVERDUE'),
  alarm('OUT OF RANGE');

  const StatusKind(this.label);
  final String label;
}

/// What the chamber looks like right now.
class ChamberStatus {
  const ChamberStatus(this.kind, {this.last, this.since, this.dueAt});
  final StatusKind kind;
  final Reading? last;

  /// For an alarm: when the current excursion started.
  final int? since;

  /// When the next reading is due.
  final int? dueAt;
}

ChamberStatus statusOf(Chamber c, List<Reading> readings, int now) {
  final live = readings.where((r) => !r.isVoid).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  if (live.isEmpty) return const ChamberStatus(StatusKind.noData);
  final last = live.last;
  final due = last.at + c.intervalMinutes;
  if (last.outOfRange) {
    final ex = findExcursions(live).last;
    return ChamberStatus(
      StatusKind.alarm,
      last: last,
      since: ex.start,
      dueAt: due,
    );
  }
  if (now - last.at > c.gapMinutes) {
    return ChamberStatus(StatusKind.overdue, last: last, dueAt: due);
  }
  return ChamberStatus(StatusKind.ok, last: last, dueAt: due);
}

/// A warning for a temperature about to be logged, or null if in range.
String? rangeWarning(Chamber c, int centi) {
  if (centi > c.maxCenti) {
    return '${degrees(centi)} is ${delta(centi - c.maxCenti)} above the '
        'limit of ${degrees(c.maxCenti)}';
  }
  if (centi < c.minCenti) {
    return '${degrees(centi)} is ${delta(c.minCenti - centi)} below the '
        'limit of ${degrees(c.minCenti)}';
  }
  return null;
}

class Stats {
  const Stats({
    required this.count,
    required this.minCenti,
    required this.maxCenti,
    required this.meanCenti,
    required this.outCount,
    required this.inRangePermille,
  });
  final int count;
  final int? minCenti;
  final int? maxCenti;
  final int? meanCenti;
  final int outCount;

  /// Share of logged time in range, in tenths of a percent; null when no
  /// time is covered.
  final int? inRangePermille;
}

/// Each reading is taken to hold until the next one, the end of the
/// window, or the gap allowance, whichever comes first.
Stats statsOf(List<Reading> live, int to, int gapMinutes) {
  if (live.isEmpty) {
    return const Stats(
      count: 0,
      minCenti: null,
      maxCenti: null,
      meanCenti: null,
      outCount: 0,
      inRangePermille: null,
    );
  }
  var lo = live.first.centi, hi = live.first.centi, sum = 0, outs = 0;
  var inMin = 0, total = 0;
  for (var i = 0; i < live.length; i++) {
    final r = live[i];
    if (r.centi < lo) lo = r.centi;
    if (r.centi > hi) hi = r.centi;
    sum += r.centi;
    if (r.outOfRange) outs++;
    var until = i + 1 < live.length ? live[i + 1].at : to;
    if (until > to) until = to;
    if (until > r.at + gapMinutes) until = r.at + gapMinutes;
    final held = until - r.at;
    if (held <= 0) continue;
    total += held;
    if (!r.outOfRange) inMin += held;
  }
  return Stats(
    count: live.length,
    minCenti: lo,
    maxCenti: hi,
    meanCenti: roundDiv(sum, live.length),
    outCount: outs,
    inRangePermille: total == 0 ? null : (inMin * 1000) ~/ total,
  );
}

/// One chamber over [from, to): everything the report and the screen show.
class ChamberReview {
  const ChamberReview({
    required this.chamber,
    required this.from,
    required this.to,
    required this.now,
    required this.readings,
    required this.excursions,
    required this.gaps,
    required this.late,
    required this.stats,
    required this.findings,
  });

  final Chamber chamber;
  final int from;
  final int to;
  final int now;

  /// Readings in the window, oldest first, void ones included.
  final List<Reading> readings;
  final List<Excursion> excursions;
  final List<Gap> gaps;
  final List<Reading> late;
  final Stats stats;
  final List<Finding> findings;

  Verdict get verdict {
    if (findings.any((f) => f.severity == Severity.breach)) {
      return Verdict.excursion;
    }
    return findings.isEmpty ? Verdict.inControl : Verdict.check;
  }

  ExcursionClass classOf(Excursion e) =>
      e.classify(chamber.toleranceMinutes, now);
}

ChamberReview review(Book book, String chamberId, int from, int to, int now) {
  final c = book.chamber(chamberId);
  if (c == null) throw const LogException('No such chamber');
  final all = book.readingsOf(chamberId);
  final inWindow = all.where((r) => r.at >= from && r.at < to).toList();
  final live = inWindow.where((r) => !r.isVoid).toList();
  final end = to < now ? to : now;

  final excursions = findExcursions(
    all,
  ).where((e) => e.start < to && (e.end ?? now) > from).toList();
  final gaps = findGaps(all, c.gapMinutes, now)
      // A gap starts once the allowance after the last reading has run out.
      .where((g) => g.from + c.gapMinutes < end && (g.to ?? now) > from)
      .toList();
  final late = lateEntries(inWindow, book.lateMinutes);
  final findings = <Finding>[];

  if (live.isEmpty) {
    findings.add(const Finding(Severity.check, 'No readings in this period'));
  }
  for (final e in excursions) {
    final cls = e.classify(c.toleranceMinutes, now);
    final acted = book.actionsFor(chamberId, e.start).isNotEmpty;
    switch (cls) {
      case ExcursionClass.excursion:
        findings.add(Finding(Severity.breach, 'Excursion ${e.describe(now)}'));
        if (!acted) {
          findings.add(
            Finding(
              Severity.check,
              'No corrective action recorded for the excursion of '
              '${formatStamp(e.start)}',
            ),
          );
        }
      case ExcursionClass.possible when !acted:
        findings.add(
          Finding(
            Severity.check,
            'Possible excursion ${e.describe(now)}: readings too far apart '
            'to show it lasted under ${duration(c.toleranceMinutes)}. '
            'Record what was done.',
          ),
        );
      case ExcursionClass.possible:
      case ExcursionClass.brief:
        break;
    }
    if (e.ongoing && cls != ExcursionClass.excursion) {
      findings.add(
        Finding(
          Severity.check,
          'Still out of range since ${formatStamp(e.start)}: log a reading '
          'once it is back in range',
        ),
      );
    }
  }
  for (final g in gaps) {
    final what = g.to == null
        ? 'No reading since ${formatStamp(g.from)} (${duration(g.minutes(now))})'
        : 'No reading for ${duration(g.minutes(now))}, '
              '${formatStamp(g.from)} to ${formatStamp(g.to!)}';
    findings.add(
      Finding(Severity.check, '$what — the record cannot show control'),
    );
  }
  for (final r in late) {
    findings.add(
      Finding(
        Severity.check,
        'Reading for ${formatStamp(r.at)} was entered '
        '${duration(r.enteredAt - r.at)} later, at ${formatStamp(r.enteredAt)}',
      ),
    );
  }

  return ChamberReview(
    chamber: c,
    from: from,
    to: to,
    now: now,
    readings: inWindow,
    excursions: excursions,
    gaps: gaps,
    late: late,
    stats: statsOf(live, end, c.gapMinutes),
    findings: findings,
  );
}
