import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/clock.dart';
import '../domain/model.dart';
import '../domain/temperature.dart';
import 'action_dialog.dart';
import 'app_scope.dart';
import 'common.dart';

/// Logs one temperature reading by hand. Warns before saving when it is out
/// of range or will be marked as a late entry, and raises the alert after.
class ReadingForm extends StatefulWidget {
  const ReadingForm({required this.chamberId, super.key});

  final String chamberId;

  @override
  State<ReadingForm> createState() => _ReadingFormState();
}

class _ReadingFormState extends State<ReadingForm> {
  late final _store = BookScope.read(context);
  late final _at = TextEditingController(text: formatStamp(_store.now()));
  final _temp = TextEditingController();
  late final _by = TextEditingController(text: _store.book.operator);
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [_at, _temp, _by, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(Chamber c, int at, int centi) async {
    final error = await _store.apply(
      (b, now) => b.addReading(
        Reading(
          id: _store.newId('rd'),
          chamberId: c.id,
          at: at,
          centi: centi,
          minCenti: c.minCenti,
          maxCenti: c.maxCenti,
          enteredAt: now,
          by: _by.text.trim(),
          note: _note.text.trim(),
        ),
        now,
      ),
    );
    if (!mounted) return;
    if (error != null) return showMessage(context, error);
    final status = statusOf(c, _store.book.readingsOf(c.id), _store.now());
    if (status.kind == StatusKind.alarm && status.last?.at == at) {
      final act = await confirm(
        context,
        title: 'OUT OF RANGE — ${c.name}',
        body:
            '${rangeWarning(c, centi)}. Out of range since '
            '${formatStamp(status.since!)}. Check the unit and the product, '
            'then record what was done.',
        action: 'Record action now',
      );
      if (act && mounted) await recordAction(context, c.id, status.since!);
    } else {
      showMessage(context, 'Reading logged');
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final c = store.book.chamber(widget.chamberId);
    if (c == null) return const Scaffold(body: Center(child: Text('Gone')));
    final now = store.now();
    final at = parseStamp(_at.text);
    final centi = parseCenti(_temp.text);
    final warning = centi == null ? null : rangeWarning(c, centi);
    final lateBy = at == null ? 0 : now - at;
    final atError = _at.text.isEmpty
        ? null
        : at == null
        ? 'Use yyyy-mm-dd hh:mm, e.g. ${formatStamp(now)}'
        : at > now + 5
        ? 'That is in the future'
        : null;
    final ready = at != null && atError == null && centi != null;

    return Scaffold(
      appBar: AppBar(title: Text('Log reading · ${c.name}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Limits ${c.band}'),
          const SizedBox(height: 12),
          Field(
            _temp,
            'Temperature °C *',
            number: true,
            hint: 'e.g. 3.5 or -18.2',
            error: _temp.text.isNotEmpty && centi == null
                ? 'A number, e.g. 3.5'
                : null,
            onChanged: (_) => setState(() {}),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TextField(
              controller: _at,
              decoration: InputDecoration(
                labelText: 'Read at *',
                hintText: 'yyyy-mm-dd hh:mm',
                errorText: atError,
                suffixIcon: TextButton(
                  onPressed: () =>
                      setState(() => _at.text = formatStamp(store.now())),
                  child: const Text('Now'),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Field(_by, 'Read by'),
          Field(_note, 'Note', lines: 3, hint: 'e.g. after loading, defrost'),
          if (warning != null) Notice('OUT OF RANGE: $warning'),
          if (lateBy > store.book.lateMinutes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Entered ${duration(lateBy)} after it was read: the record '
                'will show this as a late entry.',
              ),
            ),
          FilledButton(
            onPressed: ready ? () => _save(c, at, centi) : null,
            child: const Text('Save reading'),
          ),
        ],
      ),
    );
  }
}
