import 'package:cold_room_log/domain/clock.dart';
import 'package:cold_room_log/domain/sensor_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String stamps(SensorImport r) =>
      r.points.map((p) => '${formatStamp(p.at)}=${p.centi}').join(' ');

  test('ISO timestamps with a header and seconds', () {
    final r = parseSensorCsv(
      'Time,Temperature(°C),Humidity(%)\n'
      '2026-12-07 00:00:12,3.1,81\n'
      '2026-12-07T00:15:09,3.25,80\n',
    );
    expect(stamps(r), '2026-12-07 00:00=310 2026-12-07 00:15=325');
    expect(r.skipped.single.$1, 1);
  });

  test('row number first, day-first slashes, semicolons, decimal commas', () {
    final r = parseSensorCsv(
      'No.;Date Time;Temp\n'
      '1;08/12/2026 01:00;4,2\n'
      '2;08/12/2026 01:15;-0,5\n',
    );
    expect(stamps(r), '2026-12-08 01:00=420 2026-12-08 01:15=-50');
  });

  test('month-first dates and AM/PM times', () {
    final r = parseSensorCsv(
      '12/08/2026 12:05 AM,3.0\n12/08/2026 1:30 PM,3.5\n',
      order: DateOrder.mdy,
    );
    expect(stamps(r), '2026-12-08 00:05=300 2026-12-08 13:30=350');
  });

  test('date and time in separate columns, tab-separated, Fahrenheit', () {
    final r = parseSensorCsv(
      '2026-12-08\t06:00\t39.2°F\n2026-12-08\t06:15\t-0.4 F\n',
      fahrenheit: true,
    );
    expect(stamps(r), '2026-12-08 06:00=400 2026-12-08 06:15=-1800');
  });

  test(
    'sorts, keeps the first reading per minute and says what it skipped',
    () {
      final r = parseSensorCsv(
        '2026-12-08 06:15,3.0\n'
        '2026-12-08 06:00,3.1\n'
        '2026-12-08 06:15:40,9.9\n'
        '2026-12-08 06:30,n/a\n'
        '31/02/2026 06:45,3.0\n',
      );
      expect(stamps(r), '2026-12-08 06:00=310 2026-12-08 06:15=300');
      expect(r.skipped.map((s) => s.$1), [3, 4, 5]);
      expect(r.skipped[0].$2, contains('second reading'));
      expect(r.skipped[1].$2, contains('no temperature'));
      expect(r.skipped[2].$2, contains('no date'));
    },
  );

  test('an unclosed quote is reported, not thrown', () {
    final r = parseSensorCsv('"2026-12-08 06:00,3.0\n');
    expect(r.points, isEmpty);
    expect(r.skipped.single.$2, contains('never closed'));
  });
}
