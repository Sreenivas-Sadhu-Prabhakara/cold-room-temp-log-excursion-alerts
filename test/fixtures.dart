import 'package:cold_room_log/domain/clock.dart';
import 'package:cold_room_log/domain/model.dart';

/// The worked example from the README and the explainer page.
///
/// Cold room 1 (0 to 4 °C, a sensor every 15 min, 30 min tolerance) on
/// 7 Dec 2026: 3.0 °C all night except a door left open at 01:15 (one
/// reading of 5.2 °C) and a compressor trip from 03:00 to 04:45, peak
/// 8.2 °C, back to 3.8 °C at 05:00.
///
/// Reefer KA-01 (0 to 5 °C, read by hand every 4 h): 4.0 at 06:00, 6.5 at
/// 10:00, 4.5 at 14:00 but typed in at 18:30, then nothing until 23:00.
int at(String s) => parseStamp(s)!;

final int now = at('2026-12-08 00:00');

const coldRoom = Chamber(
  id: 'c1',
  name: 'Cold room 1',
  kind: ChamberKind.chiller,
  minCenti: 0,
  maxCenti: 400,
  intervalMinutes: 15,
  toleranceMinutes: 30,
);

const reefer = Chamber(
  id: 'c2',
  name: 'Reefer KA-01',
  kind: ChamberKind.reefer,
  minCenti: 0,
  maxCenti: 500,
  intervalMinutes: 240,
  toleranceMinutes: 30,
);

const Map<String, int> compressorTrip = {
  '01:15': 520,
  '03:00': 480,
  '03:15': 650,
  '03:30': 820,
  '03:45': 700,
  '04:00': 600,
  '04:15': 510,
  '04:30': 450,
  '04:45': 420,
  '05:00': 380,
};

/// "hh:mm" for every quarter hour from 00:00 to 06:00.
List<String> quarterHours() => [
  for (var m = 0; m <= 360; m += 15)
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}',
];

Reading reading(
  Chamber c,
  String when,
  int centi, {
  String? entered,
  ReadingSource source = ReadingSource.manual,
  String by = 'Ravi',
}) => Reading(
  id: 'r-${c.id}-$when',
  chamberId: c.id,
  at: at(when),
  centi: centi,
  minCenti: c.minCenti,
  maxCenti: c.maxCenti,
  enteredAt: at(entered ?? when),
  source: source,
  by: by,
);

Book exampleBook() {
  var b = Book.empty
      .withSettings(
        site: 'Example Cold Store',
        licence: '10000000000000',
        operator: 'Ravi',
        lateMinutes: 60,
        now: at('2026-12-06 09:00'),
      )
      .addChamber(coldRoom, at('2026-12-06 09:00'))
      .addChamber(reefer, at('2026-12-06 09:01'));
  final batch = [
    for (final t in quarterHours())
      reading(
        coldRoom,
        '2026-12-07 $t',
        compressorTrip[t] ?? 300,
        entered: '2026-12-07 06:10',
        source: ReadingSource.sensor,
        by: '',
      ),
  ];
  (b, _) = b.importReadings(batch, at('2026-12-07 06:10'));
  for (final (time, centi, entered) in [
    ('2026-12-07 06:00', 400, '2026-12-07 06:02'),
    ('2026-12-07 10:00', 650, '2026-12-07 10:01'),
    ('2026-12-07 14:00', 450, '2026-12-07 18:30'),
    ('2026-12-07 23:00', 300, '2026-12-07 23:00'),
  ]) {
    b = b.addReading(
      reading(reefer, time, centi, entered: entered),
      at(entered),
    );
  }
  return b.addAction(
    CorrectiveAction(
      id: 'a1',
      chamberId: 'c1',
      excursionStart: at('2026-12-07 03:00'),
      text: 'Compressor reset; product core temp checked 3.6 °C, released',
      by: 'Ravi',
      at: at('2026-12-07 06:20'),
    ),
    at('2026-12-07 06:20'),
  );
}
