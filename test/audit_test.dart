import 'package:cold_room_log/domain/audit.dart';
import 'package:cold_room_log/domain/clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = parseStamp('2026-12-08 06:05')!;

  List<AuditEntry> chain(int n) {
    final log = <AuditEntry>[];
    for (var i = 0; i < n; i++) {
      log.add(AuditEntry.after(log, t + i, 'reading.add', 'reading $i'));
    }
    return log;
  }

  test(
    'the hash is SHA-256 of the documented line, so any tool can check it',
    () {
      final e = AuditEntry.after(const [], t, 'settings', 'site A');
      expect(e.seq, 1);
      expect(e.prev, genesisHash);
      // python3 -c "import hashlib;print(hashlib.sha256(
      //   '1|2026-12-08 06:05|settings|site A|000…000'.encode()).hexdigest())"
      expect(
        e.hash,
        '83aad6d4bb762b748663bb90157759131d3b6f0e2bd46a5cb4269a363997119c',
      );
    },
  );

  test('entries link to the one before', () {
    final log = chain(3);
    expect(log[1].prev, log[0].hash);
    expect(log[2].prev, log[1].hash);
    final check = verifyChain(log);
    expect(check.ok, isTrue);
    expect(check.seal, log.last.hash);
    expect(check.entries, 3);
  });

  test('changing an old entry is caught at that entry', () {
    final log = chain(4);
    final e = log[1];
    log[1] = AuditEntry(
      seq: e.seq,
      at: e.at,
      kind: e.kind,
      detail: 'reading 1 · 3.0 °C',
      prev: e.prev,
      hash: e.hash,
    );
    final check = verifyChain(log);
    expect(check.ok, isFalse);
    expect(check.brokenAt, 2);
    expect(check.reason, contains('changed'));
  });

  test('re-hashing a changed entry still breaks the next link', () {
    final log = chain(4);
    final e = log[1];
    final forged = AuditEntry.hashOf(e.seq, e.at, e.kind, 'forged', e.prev);
    log[1] = AuditEntry(
      seq: e.seq,
      at: e.at,
      kind: e.kind,
      detail: 'forged',
      prev: e.prev,
      hash: forged,
    );
    final check = verifyChain(log);
    expect(check.brokenAt, 3);
    expect(check.reason, contains('link'));
  });

  test('deleting an entry is caught', () {
    final log = chain(4)..removeAt(2);
    expect(verifyChain(log).brokenAt, 4);
  });

  test('line breaks in free text are flattened before hashing', () {
    final e = AuditEntry.after(const [], t, 'action.add', 'a\nb\r\nc');
    expect(e.detail, 'a b c');
  });

  test('the CSV export reads back and verifies, and a tampered copy fails', () {
    final log = [...chain(2)];
    log.add(AuditEntry.after(log, t + 9, 'action.add', 'Door "B", re-sealed'));
    final csv = auditCsv(log);
    expect(csv.split('\n').first, 'seq,at,kind,detail,prev,hash');
    final back = parseAuditCsv(csv);
    expect(back.length, 3);
    expect(back.last.detail, 'Door "B", re-sealed');
    expect(verifyChain(back).seal, log.last.hash);

    final tampered = csv.replaceFirst('reading 1', 'reading 7');
    expect(verifyChain(parseAuditCsv(tampered)).ok, isFalse);
  });

  test('unreadable CSV says which line', () {
    expect(
      () => parseAuditCsv('seq,at,kind,detail,prev,hash\n1,2,3'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Line 2'),
        ),
      ),
    );
    expect(() => parseAuditCsv('  '), throwsFormatException);
  });
}
