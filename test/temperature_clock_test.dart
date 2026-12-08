import 'package:cold_room_log/domain/clock.dart';
import 'package:cold_room_log/domain/temperature.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseCenti', () {
    test('reads plain, signed and unicode-minus decimals', () {
      expect(parseCenti('4'), 400);
      expect(parseCenti('4.0'), 400);
      expect(parseCenti('-18.5'), -1850);
      expect(parseCenti('−0.25'), -25);
      expect(parseCenti('+3.1'), 310);
      expect(parseCenti('3,7'), 370);
      expect(parseCenti('4.0 °C'), 400);
    });

    test('rounds a third decimal half away from zero', () {
      expect(parseCenti('4.005'), 401);
      expect(parseCenti('4.004'), 400);
      expect(parseCenti('-4.005'), -401);
    });

    test('refuses what is not a number', () {
      for (final s in ['', 'abc', '4.2.1', '1e3', '--4', '12345']) {
        expect(parseCenti(s), isNull, reason: s);
      }
    });
  });

  test('Fahrenheit converts exactly and rounds half away from zero', () {
    expect(fahrenheitToCelsiusCenti(3920), 400); // 39.2 °F = 4.0 °C
    expect(fahrenheitToCelsiusCenti(-40 * 100), -4000);
    expect(fahrenheitToCelsiusCenti(0), -1778); // -17.777…
    expect(fahrenheitToCelsiusCenti(3200), 0);
    expect(roundDiv(-5, 2), -3);
    expect(roundDiv(5, 2), 3);
  });

  test('format shows one decimal unless two are needed', () {
    expect(formatCenti(400), '4.0');
    expect(formatCenti(-1850), '-18.5');
    expect(formatCenti(-25), '-0.25');
    expect(formatCenti(5), '0.05');
    expect(degrees(820), '8.2 °C');
  });

  group('clock', () {
    test('stamps round-trip and drop seconds', () {
      final s = parseStamp('2026-12-08 06:05')!;
      expect(formatStamp(s), '2026-12-08 06:05');
      expect(parseStamp('2026-12-08T06:05:59'), s);
      expect(parseStamp('2026-12-08'), dayStart('2026-12-08'));
      expect(s - dayStart('2026-12-08')!, 365);
    });

    test('impossible dates and times are refused', () {
      expect(parseStamp('2026-02-29 00:00'), isNull);
      expect(parseStamp('2028-02-29 00:00'), isNotNull);
      expect(parseStamp('2026-04-31'), isNull);
      expect(parseStamp('2026-12-08 24:00'), isNull);
      expect(parseStamp('08/12/2026 06:05'), isNull);
    });

    test('stampOf ignores the time zone of the DateTime', () {
      expect(
        formatStamp(stampOf(DateTime(2026, 12, 8, 6, 5))),
        '2026-12-08 06:05',
      );
    });

    test('durations read naturally', () {
      expect(duration(45), '45 min');
      expect(duration(125), '2 h 05 min');
      expect(duration(3 * 1440 + 240), '3 d 4 h');
      expect(duration(1440), '1 d');
    });
  });
}
