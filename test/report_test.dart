import 'package:cold_room_log/domain/analysis.dart';
import 'package:cold_room_log/domain/csv.dart';
import 'package:cold_room_log/domain/report.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cold_room_log/domain/model.dart';

import 'fixtures.dart';

Book exampleBookFrom(Map<String, Object?> json) => Book.fromJson(json);

void main() {
  final book = exampleBook();
  final rv = review(
    book,
    'c1',
    at('2026-12-07 00:00'),
    at('2026-12-07 06:15'),
    now,
  );

  test('the report states the verdict, excursions, actions and seal', () {
    final text = chamberReport(book, rv);
    expect(text, contains('Site: Example Cold Store'));
    expect(
      text,
      contains(
        'Limits: 0.0 to 4.0 °C · reading every 15 min · tolerance 30 min',
      ),
    );
    expect(text, contains('RESULT: EXCURSION'));
    expect(
      text,
      contains(
        'BRIEF, WITHIN TOLERANCE: 2026-12-07 01:15: high, peak 5.2 °C, one reading',
      ),
    );
    expect(
      text,
      contains(
        'EXCURSION: 2026-12-07 03:00: high, peak 8.2 °C, 8 readings over 1 h 45 min, '
        'back in range 2026-12-07 05:00 (at worst 2 h 15 min)',
      ),
    );
    expect(
      text,
      contains('Corrective action 2026-12-07 06:20 by Ravi: Compressor reset'),
    );
    expect(text, contains('Logged time in range: 64.0 %'));
    expect(text, contains('mean 4.01 °C'));
    expect(text, contains('2026-12-07 03:30 8.2      HIGH   sensor'));
    expect(text, contains('hash chain intact'));
    expect(text, contains('Every stored reading matches its log entry.'));
    expect(text, contains(book.log.last.hash));
  });

  test('a tampered record says so in the report', () {
    final json = book.toJson();
    (json['readings']! as List).removeLast();
    final text = chamberReport(exampleBookFrom(json), rv);
    expect(text, contains('RECORD DOES NOT MATCH THE LOG'));
  });

  test('the readings CSV has one row per reading and parses back', () {
    final rows = parseCsv(readingsCsv(rv));
    expect(rows.length, 26);
    expect(rows.first.first, 'chamber');
    expect(rows[15], [
      'Cold room 1',
      '2026-12-07',
      '03:30',
      '8.2',
      '0.0',
      '4.0',
      'HIGH',
      'sensor',
      '',
      '2026-12-07 06:10',
      '',
      '',
    ]);
  });
}
