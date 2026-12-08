import 'analysis.dart';
import 'audit.dart';
import 'clock.dart';
import 'csv.dart';
import 'model.dart';
import 'temperature.dart';

const String _rule =
    '------------------------------------------------------------';

String _pad(String s, int w) => s.length >= w ? '$s ' : s.padRight(w);

String readingStatus(Reading r) {
  if (r.isVoid) return 'VOID';
  if (r.tooHigh) return 'HIGH';
  if (r.tooLow) return 'LOW';
  return 'OK';
}

String permille(int p) => '${p ~/ 10}.${p % 10} %';

/// The plain-text record for one chamber and period: what a buyer or a
/// food-safety auditor asks to see, with the audit seal at the end.
String chamberReport(Book book, ChamberReview rv) {
  final c = rv.chamber;
  final s = rv.stats;
  final b = StringBuffer()
    ..writeln('COLD-ROOM TEMPERATURE RECORD')
    ..writeln('Site: ${book.site.isEmpty ? '(not set)' : book.site}')
    ..writeln(
      'Licence / registration no.: '
      '${book.licence.isEmpty ? '(not set)' : book.licence}',
    )
    ..writeln('Chamber: ${c.name} (${c.kind.label})')
    ..writeln(
      'Limits: ${c.band} · reading every ${duration(c.intervalMinutes)} · '
      'tolerance ${duration(c.toleranceMinutes)}',
    )
    ..writeln('Period: ${formatStamp(rv.from)} to ${formatStamp(rv.to)}')
    ..writeln('Generated: ${formatStamp(rv.now)}')
    ..writeln(_rule)
    ..writeln('RESULT: ${rv.verdict.label}');
  for (final f in rv.findings) {
    b.writeln(
      '  - ${f.severity == Severity.breach ? 'BREACH' : 'CHECK'}: ${f.message}',
    );
  }

  final voids = rv.readings.where((r) => r.isVoid).length;
  b
    ..writeln(_rule)
    ..writeln('SUMMARY')
    ..writeln(
      'Readings: ${s.count} (${s.outCount} out of range'
      '${voids > 0 ? ', $voids void, not counted' : ''})',
    );
  if (s.count > 0) {
    b.writeln(
      'Lowest ${degrees(s.minCenti!)} · highest ${degrees(s.maxCenti!)} · '
      'mean ${degrees(s.meanCenti!)}',
    );
  }
  if (s.inRangePermille != null) {
    b.writeln('Logged time in range: ${permille(s.inRangePermille!)}');
  }

  b
    ..writeln(_rule)
    ..writeln('EXCURSIONS (${rv.excursions.length})');
  if (rv.excursions.isEmpty) b.writeln('None.');
  for (final e in rv.excursions) {
    b.writeln('${rv.classOf(e).label.toUpperCase()}: ${e.describe(rv.now)}');
    final acts = book.actionsFor(c.id, e.start);
    if (acts.isEmpty) b.writeln('  Corrective action: none recorded');
    for (final a in acts) {
      b.writeln(
        '  Corrective action ${formatStamp(a.at)}'
        '${a.by.isEmpty ? '' : ' by ${a.by}'}: ${a.text}',
      );
    }
  }

  b
    ..writeln(_rule)
    ..writeln('READINGS (${rv.readings.length})')
    ..writeln(
      '${_pad('Date', 11)}${_pad('Time', 6)}${_pad('Temp °C', 9)}'
      '${_pad('Status', 7)}${_pad('Source', 8)}By',
    );
  for (final r in rv.readings) {
    b.writeln(
      '${_pad(dayOf(r.at), 11)}${_pad(timeOf(r.at), 6)}'
      '${_pad(formatCenti(r.centi), 9)}${_pad(readingStatus(r), 7)}'
      '${_pad(r.source == ReadingSource.sensor ? 'sensor' : 'manual', 8)}'
      '${r.by}',
    );
    if (r.note.isNotEmpty) b.writeln('    Note: ${r.note}');
    if (r.isVoid) b.writeln('    Void: ${r.voidReason}');
  }

  final chain = verifyChain(book.log);
  final problems = verifyBook(book);
  b
    ..writeln(_rule)
    ..writeln('AUDIT SEAL')
    ..writeln(
      'Audit log: ${chain.entries} entries, '
      '${chain.ok ? 'hash chain intact' : 'HASH CHAIN BROKEN at entry ${chain.brokenAt}'}',
    )
    ..writeln(
      problems.isEmpty
          ? 'Every stored reading matches its log entry.'
          : 'RECORD DOES NOT MATCH THE LOG: ${problems.length} problem(s)',
    );
  if (chain.ok && chain.entries > 0) {
    b
      ..writeln('Seal (SHA-256 of entry ${book.log.last.seq}):')
      ..writeln(chain.seal);
  }
  b
    ..writeln(
      'Keep this seal. A later copy of the log that does not end in, or '
      'pass through, this hash has been changed.',
    )
    ..writeln(_rule)
    ..writeln('Checked by: ____________________  Signature: ____________')
    ..writeln('Date: ______________');
  return b.toString();
}

/// Every reading in the period as CSV, void ones included and marked.
String readingsCsv(ChamberReview rv) {
  final b = StringBuffer()
    ..writeln(
      'chamber,date,time,temp_c,min_c,max_c,status,source,by,entered,note,void_reason',
    );
  for (final r in rv.readings) {
    b.writeln(
      csvRow([
        rv.chamber.name,
        dayOf(r.at),
        timeOf(r.at),
        formatCenti(r.centi),
        formatCenti(r.minCenti),
        formatCenti(r.maxCenti),
        readingStatus(r),
        r.source.name,
        r.by,
        formatStamp(r.enteredAt),
        r.note,
        r.voidReason ?? '',
      ]),
    );
  }
  return b.toString();
}
