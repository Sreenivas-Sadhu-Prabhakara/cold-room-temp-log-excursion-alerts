import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'clock.dart';
import 'csv.dart';

/// The tamper-evident log. Every change to the record — a reading, a
/// voided reading, a corrective action, a chamber's limits — is appended
/// as one entry whose SHA-256 hash covers the entry and the hash before it.
/// Editing, deleting or reordering any past entry breaks every hash after
/// it. The last hash (the "seal") is what you send to a buyer or auditor:
/// a log that later disagrees with a seal they hold has been changed.
///
/// Hash input, so anyone can re-check an exported log with any SHA-256 tool:
///   `seq|yyyy-mm-dd hh:mm|kind|detail|prev`  (UTF-8, no trailing newline)

const String genesisHash =
    '0000000000000000000000000000000000000000000000000000000000000000';

class AuditEntry {
  const AuditEntry({
    required this.seq,
    required this.at,
    required this.kind,
    required this.detail,
    required this.prev,
    required this.hash,
  });

  /// Appends to [log]: numbers the entry and chains it to the last hash.
  factory AuditEntry.after(
    List<AuditEntry> log,
    int at,
    String kind,
    String detail,
  ) {
    final seq = log.isEmpty ? 1 : log.last.seq + 1;
    final prev = log.isEmpty ? genesisHash : log.last.hash;
    final clean = oneLine(detail);
    return AuditEntry(
      seq: seq,
      at: at,
      kind: kind,
      detail: clean,
      prev: prev,
      hash: hashOf(seq, at, kind, clean, prev),
    );
  }

  factory AuditEntry.fromJson(Map<String, Object?> j) => AuditEntry(
    seq: j['seq']! as int,
    at: j['at']! as int,
    kind: j['kind']! as String,
    detail: j['detail']! as String,
    prev: j['prev']! as String,
    hash: j['hash']! as String,
  );

  final int seq;

  /// Wall-clock minute the entry was made on the device.
  final int at;
  final String kind;
  final String detail;
  final String prev;
  final String hash;

  Map<String, Object?> toJson() => {
    'seq': seq,
    'at': at,
    'kind': kind,
    'detail': detail,
    'prev': prev,
    'hash': hash,
  };

  static String hashOf(
    int seq,
    int at,
    String kind,
    String detail,
    String prev,
  ) => sha256
      .convert(utf8.encode('$seq|${formatStamp(at)}|$kind|$detail|$prev'))
      .toString();
}

/// Free text inside a hashed line: no line breaks, so the exported CSV and
/// the hash input stay one line each.
String oneLine(String s) => s.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();

/// The result of re-computing a chain.
class ChainCheck {
  const ChainCheck.intact(this.entries, this.seal)
    : brokenAt = null,
      reason = null;
  const ChainCheck.broken(this.entries, this.brokenAt, this.reason)
    : seal = null;

  final int entries;

  /// The last hash, when every entry checks out.
  final String? seal;

  /// Sequence number of the first entry that does not check out.
  final int? brokenAt;
  final String? reason;

  bool get ok => brokenAt == null;
}

/// Re-computes every hash in order and checks each link.
ChainCheck verifyChain(List<AuditEntry> log) {
  var prev = genesisHash;
  var expectSeq = 1;
  for (final e in log) {
    if (e.seq != expectSeq) {
      return ChainCheck.broken(
        log.length,
        e.seq,
        'entry $expectSeq is missing or out of order (found ${e.seq})',
      );
    }
    if (e.prev != prev) {
      return ChainCheck.broken(
        log.length,
        e.seq,
        'does not link to the entry before it',
      );
    }
    if (AuditEntry.hashOf(e.seq, e.at, e.kind, e.detail, e.prev) != e.hash) {
      return ChainCheck.broken(
        log.length,
        e.seq,
        'its contents were changed after it was written',
      );
    }
    prev = e.hash;
    expectSeq++;
  }
  return ChainCheck.intact(log.length, prev);
}

const List<String> auditCsvHeader = [
  'seq',
  'at',
  'kind',
  'detail',
  'prev',
  'hash',
];

/// The whole log as CSV, oldest first.
String auditCsv(List<AuditEntry> log) {
  final b = StringBuffer()..writeln(auditCsvHeader.join(','));
  for (final e in log) {
    b.writeln(
      csvRow([e.seq, formatStamp(e.at), e.kind, e.detail, e.prev, e.hash]),
    );
  }
  return b.toString();
}

/// Reads an exported audit CSV back, so a buyer or auditor can check it.
/// Throws [FormatException] naming the line that cannot be read.
List<AuditEntry> parseAuditCsv(String text) {
  final rows = parseCsv(text.trim());
  if (rows.isEmpty) throw const FormatException('The text is empty');
  var start = 0;
  if (rows.first.isNotEmpty && rows.first.first.trim() == 'seq') start = 1;
  final out = <AuditEntry>[];
  for (var i = start; i < rows.length; i++) {
    final r = rows[i];
    final line = i + 1;
    if (r.length != 6) {
      throw FormatException('Line $line has ${r.length} fields, not 6');
    }
    final seq = int.tryParse(r[0].trim());
    final at = parseStamp(r[1]);
    if (seq == null || at == null) {
      throw FormatException('Line $line: unreadable number or time');
    }
    out.add(
      AuditEntry(
        seq: seq,
        at: at,
        kind: r[2],
        detail: r[3],
        prev: r[4].trim(),
        hash: r[5].trim(),
      ),
    );
  }
  return out;
}
