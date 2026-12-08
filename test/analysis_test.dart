import 'package:cold_room_log/domain/analysis.dart';
import 'package:cold_room_log/domain/model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  final book = exampleBook();
  final day = at('2026-12-07 00:00');

  group('Cold room 1, sensor every 15 min', () {
    final rv = review(book, 'c1', day, at('2026-12-07 06:15'), now);

    test('finds the door opening and the compressor trip', () {
      expect(rv.excursions.length, 2);
      final door = rv.excursions[0];
      expect(door.start, at('2026-12-07 01:15'));
      expect(door.observedMinutes, 0);
      expect(door.worstMinutes(now), 30);
      expect(rv.classOf(door), ExcursionClass.brief);

      final trip = rv.excursions[1];
      expect(trip.start, at('2026-12-07 03:00'));
      expect(trip.lastOut, at('2026-12-07 04:45'));
      expect(trip.end, at('2026-12-07 05:00'));
      expect(trip.lastInBefore, at('2026-12-07 02:45'));
      expect(trip.observedMinutes, 105);
      expect(trip.worstMinutes(now), 135);
      expect(trip.peakCenti, 820);
      expect(trip.high, isTrue);
      expect(trip.count, 8);
      expect(rv.classOf(trip), ExcursionClass.excursion);
    });

    test('an excursion with a corrective action is still an excursion', () {
      expect(rv.verdict, Verdict.excursion);
      expect(rv.findings.length, 1);
      expect(rv.findings.single.severity, Severity.breach);
      expect(rv.findings.single.message, contains('peak 8.2 °C'));
    });

    test('statistics are exact', () {
      final s = rv.stats;
      expect(s.count, 25);
      expect(s.outCount, 9);
      expect(s.minCenti, 300);
      expect(s.maxCenti, 820);
      // 15 readings of 3.0 °C plus the ten in the fixture: 10030 / 25.
      expect(s.meanCenti, 401);
      // 25 readings × 15 min, 9 of them out of range: 240 / 375 minutes.
      expect(s.inRangePermille, 640);
    });

    test('without the action the report asks for one', () {
      final bare = Book.fromJson({
        ...book.toJson(),
        'actions': const <Object>[],
      });
      final r = review(bare, 'c1', day, at('2026-12-07 06:15'), now);
      expect(
        r.findings.where((f) => f.message.contains('No corrective action')),
        hasLength(1),
      );
    });
  });

  group('Reefer KA-01, by hand every 4 h', () {
    final rv = review(book, 'c2', day, now, now);

    test(
      'one reading out between 4-hourly readings is a possible excursion',
      () {
        final e = rv.excursions.single;
        expect(e.observedMinutes, 0);
        expect(e.worstMinutes(now), 8 * 60);
        expect(rv.classOf(e), ExcursionClass.possible);
      },
    );

    test('flags the gap and the late entry', () {
      expect(rv.gaps.single.from, at('2026-12-07 14:00'));
      expect(rv.gaps.single.to, at('2026-12-07 23:00'));
      expect(rv.late.single.at, at('2026-12-07 14:00'));
      final messages = rv.findings.map((f) => f.message).join('\n');
      expect(messages, contains('Possible excursion'));
      expect(messages, contains('No reading for 9 h 00 min'));
      expect(messages, contains('entered 4 h 30 min later'));
      expect(rv.verdict, Verdict.check);
    });
  });

  test('a clean period is IN CONTROL', () {
    final rv = review(
      book,
      'c1',
      at('2026-12-07 05:00'),
      at('2026-12-07 06:15'),
      at('2026-12-07 06:15'),
    );
    expect(rv.excursions, isEmpty);
    expect(rv.verdict, Verdict.inControl);
    expect(rv.stats.inRangePermille, 1000);
  });

  test('an empty period asks for a check', () {
    final rv = review(
      book,
      'c1',
      at('2026-11-01 00:00'),
      at('2026-11-02 00:00'),
      now,
    );
    expect(rv.verdict, Verdict.check);
    expect(rv.stats.count, 0);
  });

  group('status now', () {
    test('ok, overdue and no data', () {
      final c1 = book.readingsOf('c1');
      expect(
        statusOf(coldRoom, c1, at('2026-12-07 06:10')).kind,
        StatusKind.ok,
      );
      // gap allowance for 15 min is 22 min
      expect(
        statusOf(coldRoom, c1, at('2026-12-07 06:23')).kind,
        StatusKind.overdue,
      );
      expect(statusOf(coldRoom, const [], now).kind, StatusKind.noData);
      expect(
        findGaps(c1, coldRoom.gapMinutes, at('2026-12-07 06:23')).single.to,
        isNull,
      );
    });

    test('alarm while the last reading is out of range, from its start', () {
      final upTo = book
          .readingsOf('c1')
          .where((r) => r.at <= at('2026-12-07 03:30'))
          .toList();
      final s = statusOf(coldRoom, upTo, at('2026-12-07 03:31'));
      expect(s.kind, StatusKind.alarm);
      expect(s.since, at('2026-12-07 03:00'));
      expect(findExcursions(upTo).last.ongoing, isTrue);
    });

    test('void readings are ignored', () {
      final b = book.voidReading('r-c2-2026-12-07 10:00', 'probe fault', now);
      expect(findExcursions(b.readingsOf('c2')), isEmpty);
    });
  });

  test('a warning before logging out of range', () {
    expect(
      rangeWarning(coldRoom, 650),
      '6.5 °C is 2.5 °C above the limit of 4.0 °C',
    );
    expect(
      rangeWarning(coldRoom, -50),
      '-0.5 °C is 0.5 °C below the limit of 0.0 °C',
    );
    expect(rangeWarning(coldRoom, 400), isNull);
    expect(rangeWarning(coldRoom, 0), isNull);
  });
}
