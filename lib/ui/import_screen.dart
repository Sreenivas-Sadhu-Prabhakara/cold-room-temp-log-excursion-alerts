import 'package:flutter/material.dart';

import '../domain/clock.dart';
import '../domain/model.dart';
import '../domain/sensor_import.dart';
import '../domain/temperature.dart';
import 'app_scope.dart';
import 'common.dart';

/// Pastes the CSV a data logger's own app exports and adds its readings.
class ImportScreen extends StatefulWidget {
  const ImportScreen({required this.chamberId, super.key});

  final String chamberId;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _csv = TextEditingController();
  final _logger = TextEditingController();
  bool _fahrenheit = false;
  DateOrder _order = DateOrder.dmy;

  @override
  void dispose() {
    _csv.dispose();
    _logger.dispose();
    super.dispose();
  }

  SensorImport get _parsed =>
      parseSensorCsv(_csv.text, fahrenheit: _fahrenheit, order: _order);

  Future<void> _import(Chamber c, SensorImport parsed) async {
    final store = BookScope.read(context);
    var added = 0, skipped = 0;
    final error = await store.apply((b, now) {
      final batch = [
        for (final p in parsed.points.where((p) => p.at <= now))
          Reading(
            id: store.newId('rd'),
            chamberId: c.id,
            at: p.at,
            centi: p.centi,
            minCenti: c.minCenti,
            maxCenti: c.maxCenti,
            enteredAt: now,
            source: ReadingSource.sensor,
            note: _logger.text.trim(),
          ),
      ];
      final (next, dup) = b.importReadings(batch, now);
      skipped = dup + parsed.points.length - batch.length;
      added = batch.length - dup;
      return next;
    });
    if (!mounted) return;
    if (error != null) return showMessage(context, error);
    showMessage(
      context,
      'Imported $added readings'
      '${skipped > 0 ? '; $skipped already logged or in the future' : ''}',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = BookScope.of(context).book.chamber(widget.chamberId);
    if (c == null) return const Scaffold(body: Center(child: Text('Gone')));
    final text = Theme.of(context).textTheme;
    final parsed = _parsed;
    final pts = parsed.points;
    final outs = pts.where((p) => p.centi < c.minCenti || p.centi > c.maxCenti);

    return Scaffold(
      appBar: AppBar(title: Text('Import · ${c.name}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Export the readings from your data logger\'s own app as CSV, '
            'copy the text and paste it here. Each row needs a date and time '
            'followed by the temperature; other columns are ignored.',
          ),
          const SizedBox(height: 12),
          Field(
            _csv,
            'Logger CSV *',
            lines: 8,
            hint: '2026-12-07 03:00,4.8\n2026-12-07 03:15,6.5',
            onChanged: (_) => setState(() {}),
          ),
          Field(_logger, 'Logger name or serial (kept with each reading)'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('°C')),
              ButtonSegment(value: true, label: Text('°F')),
            ],
            selected: {_fahrenheit},
            onSelectionChanged: (v) => setState(() => _fahrenheit = v.first),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<DateOrder>(
            isExpanded: true,
            initialValue: _order,
            decoration: const InputDecoration(
              labelText: 'Dates like 08/12/2026',
            ),
            items: [
              for (final o in DateOrder.values)
                DropdownMenuItem(value: o, child: Text(o.label)),
            ],
            onChanged: (o) => setState(() => _order = o ?? _order),
          ),
          const SizedBox(height: 16),
          if (_csv.text.trim().isNotEmpty) ...[
            Text('${pts.length} readings found', style: text.titleMedium),
            if (pts.isNotEmpty)
              Text(
                '${formatStamp(pts.first.at)} to ${formatStamp(pts.last.at)} · '
                '${outs.length} out of ${c.band} · first '
                '${degrees(pts.first.centi)}',
              ),
            for (final (line, why) in parsed.skipped.take(5))
              Text('Line $line skipped: $why', style: text.bodySmall),
            if (parsed.skipped.length > 5)
              Text(
                'and ${parsed.skipped.length - 5} more lines skipped',
                style: text.bodySmall,
              ),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: pts.isEmpty ? null : () => _import(c, parsed),
            child: Text('Import ${pts.length} readings'),
          ),
        ],
      ),
    );
  }
}
