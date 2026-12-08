import 'dart:convert';

import 'package:cold_room_log/domain/audit.dart';
import 'package:cold_room_log/domain/model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  test('every change is in the audit log and the record verifies', () {
    final b = exampleBook();
    expect(b.readings.length, 25 + 4);
    // settings + 2 chambers + 29 readings + 1 action
    expect(b.log.length, 33);
    expect(b.log.map((e) => e.kind).toSet(), {
      'settings',
      'chamber.add',
      'reading.add',
      'action.add',
    });
    expect(verifyChain(b.log).ok, isTrue);
    expect(verifyBook(b), isEmpty);
  });

  test('survives a JSON round trip', () {
    final b = exampleBook();
    final back = Book.fromJson(jsonDecode(jsonEncode(b.toJson())));
    expect(jsonEncode(back.toJson()), jsonEncode(b.toJson()));
    expect(verifyBook(back), isEmpty);
    expect(() => Book.fromJson('nope'), throwsFormatException);
    expect(() => Book.fromJson({'readings': 'x'}), throwsFormatException);
  });

  test('editing a stored temperature behind the app is caught', () {
    final json = exampleBook().toJson();
    final readings = (json['readings']! as List).cast<Map<String, Object?>>();
    readings.firstWhere((r) => r['id'] == 'r-c1-2026-12-07 03:30')['t'] = 300;
    final edited = Book.fromJson(jsonDecode(jsonEncode(json)));
    expect(verifyChain(edited.log).ok, isTrue);
    final problems = verifyBook(edited);
    expect(problems.single, contains('2026-12-07 03:30'));
  });

  test('moving the entered time to hide a late entry is caught', () {
    final json = exampleBook().toJson();
    final r = (json['readings']! as List)
        .cast<Map<String, Object?>>()
        .firstWhere((r) => r['id'] == 'r-c2-2026-12-07 14:00');
    r['entered'] = r['at'];
    expect(verifyBook(Book.fromJson(jsonDecode(jsonEncode(json)))), isNotEmpty);
  });

  test('deleting a reading behind the app is caught', () {
    final json = exampleBook().toJson();
    (json['readings']! as List).removeAt(3);
    final problems = verifyBook(Book.fromJson(jsonDecode(jsonEncode(json))));
    expect(problems.single, contains('29 readings but 28'));
  });

  test('a second reading in the same minute is refused, unless voided', () {
    var b = exampleBook();
    final dup = reading(reefer, '2026-12-07 10:00', 420);
    expect(
      () => b.addReading(dup, now),
      throwsA(
        isA<LogException>().having(
          (e) => e.message,
          'm',
          contains('Void it first'),
        ),
      ),
    );
    b = b.voidReading('r-c2-2026-12-07 10:00', 'Probe was in the door', now);
    b = b.addReading(
      Reading(
        id: 'r2',
        chamberId: 'c2',
        at: at('2026-12-07 10:00'),
        centi: 420,
        minCenti: 0,
        maxCenti: 500,
        enteredAt: now,
      ),
      now,
    );
    expect(
      b.readings.where((r) => r.isVoid).single.voidReason,
      'Probe was in the door',
    );
    expect(b.log.last.kind, 'reading.add');
    expect(b.log[b.log.length - 2].kind, 'reading.void');
    expect(verifyBook(b), isEmpty);
  });

  test('refusals', () {
    final b = exampleBook();
    expect(
      () => b.addReading(reading(reefer, '2026-12-08 01:00', 300), now),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.voidReading('r-c2-2026-12-07 10:00', '  ', now),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.voidReading('missing', 'x', now),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.addChamber(
        const Chamber(
          id: 'x',
          name: 'cold ROOM 1',
          kind: ChamberKind.chiller,
          minCenti: 0,
          maxCenti: 400,
        ),
        now,
      ),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.addChamber(
        const Chamber(
          id: 'x',
          name: 'F',
          kind: ChamberKind.freezer,
          minCenti: -1800,
          maxCenti: -1800,
        ),
        now,
      ),
      throwsA(isA<LogException>()),
    );
    expect(
      () => b.addAction(
        CorrectiveAction(
          id: 'a',
          chamberId: 'c1',
          excursionStart: 0,
          text: ' ',
          by: '',
          at: now,
        ),
        now,
      ),
      throwsA(isA<LogException>()),
    );
  });

  test('importing skips minutes already logged', () {
    final b = exampleBook();
    final (next, skipped) = b.importReadings([
      reading(coldRoom, '2026-12-07 00:00', 310, source: ReadingSource.sensor),
      reading(coldRoom, '2026-12-07 06:15', 310, source: ReadingSource.sensor),
    ], now);
    expect(skipped, 1);
    expect(next.readings.length, b.readings.length + 1);
  });

  test('new chamber limits do not re-judge old readings', () {
    final b = exampleBook().updateChamber(
      const Chamber(
        id: 'c2',
        name: 'Reefer KA-01',
        kind: ChamberKind.reefer,
        minCenti: 0,
        maxCenti: 800,
        intervalMinutes: 240,
      ),
      now,
    );
    final r = b.readings.firstWhere((r) => r.id == 'r-c2-2026-12-07 10:00');
    expect(r.outOfRange, isTrue);
    expect(b.log.last.kind, 'chamber.edit');
  });
}
