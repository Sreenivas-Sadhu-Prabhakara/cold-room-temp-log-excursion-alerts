import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/audit.dart';
import '../domain/clock.dart';
import '../domain/model.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

/// The hash-chained log: is it intact, what is the seal to hand over, and
/// a checker for a log someone else exported.
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final _pasted = TextEditingController();
  final _seal = TextEditingController();
  String? _result;
  bool _resultOk = false;

  @override
  void dispose() {
    _pasted.dispose();
    _seal.dispose();
    super.dispose();
  }

  void _check() {
    final List<AuditEntry> log;
    try {
      log = parseAuditCsv(_pasted.text);
    } on FormatException catch (e) {
      return setState(() {
        _result = 'Cannot read it: ${e.message}';
        _resultOk = false;
      });
    }
    final chain = verifyChain(log);
    final seal = _seal.text.trim().toLowerCase();
    final at = seal.isEmpty
        ? null
        : log.where((e) => e.hash == seal).firstOrNull;
    setState(() {
      if (!chain.ok) {
        _result =
            'BROKEN at entry ${chain.brokenAt}: ${chain.reason}. '
            'This copy has been changed.';
        _resultOk = false;
      } else if (seal.isNotEmpty && at == null) {
        _result =
            'The chain of ${chain.entries} entries is consistent, but your seal '
            'is not in it: the log was rebuilt or is from another device.';
        _resultOk = false;
      } else {
        _result =
            'INTACT: ${chain.entries} entries, ending in ${chain.seal}'
            '${at == null ? '' : '. Your seal is entry ${at.seq}: nothing up to it was changed.'}';
        _resultOk = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final chain = verifyChain(book.log);
    final problems = verifyBook(book);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final good = chain.ok && problems.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Tag(
            good ? 'RECORD INTACT' : 'RECORD CHANGED',
            good
                ? AppTheme.verdictColor(Verdict.inControl, scheme)
                : AppTheme.outColor(scheme),
          ),
          const SizedBox(height: 8),
          Text(
            '${chain.entries} entries. Every reading, void, corrective action '
            'and limit change is chained to the one before by SHA-256.',
          ),
          for (final p in problems) FindingTile(Finding(Severity.breach, p)),
          if (chain.ok && chain.entries > 0) ...[
            const Heading('Seal'),
            SelectableText(chain.seal!, style: text.bodyMedium),
            const SizedBox(height: 6),
            const Text(
              'Send the seal to your buyer or auditor at the end of each day '
              '(a message is enough). Any later copy of the log that does not '
              'pass through this hash has been changed.',
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => copyText(context, chain.seal!, 'Seal'),
              child: const Text('Copy seal'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => shareText(
                context,
                auditCsv(book.log),
                'Audit log · ${book.site} · sealed ${chain.seal!.substring(0, 12)}',
              ),
              child: const Text('Share audit log CSV'),
            ),
          ],
          const Heading('Check an exported log'),
          Field(_pasted, 'Paste the audit log CSV', lines: 6),
          Field(_seal, 'Seal you were given (optional)'),
          FilledButton(onPressed: _check, child: const Text('Check')),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _resultOk
                  ? Text(
                      _result!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    )
                  : Notice(_result!),
            ),
          const Heading('Latest entries'),
          for (final e in book.log.reversed.take(100))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('#${e.seq} ${e.kind} · ${formatStamp(e.at)}'),
              subtitle: Text('${e.detail}\n${e.hash.substring(0, 16)}...'),
              isThreeLine: true,
            ),
          if (book.log.isEmpty) const Text('Nothing recorded yet.'),
        ],
      ),
    );
  }
}
