import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/clock.dart';
import '../domain/model.dart';
import '../domain/report.dart';
import '../domain/temperature.dart';
import 'action_dialog.dart';
import 'app_scope.dart';
import 'chamber_form.dart';
import 'common.dart';
import 'import_screen.dart';
import 'reading_form.dart';
import 'temp_chart.dart';
import 'theme.dart';

enum _Window {
  day('24 h', minutesPerDay),
  week('7 days', 7 * minutesPerDay),
  month('30 days', 30 * minutesPerDay);

  const _Window(this.label, this.minutes);
  final String label;
  final int minutes;
}

/// One chamber over a period: chart, figures, what an auditor would flag,
/// excursions with their corrective actions, and every reading.
class ChamberScreen extends StatefulWidget {
  const ChamberScreen({required this.chamberId, super.key});

  final String chamberId;

  @override
  State<ChamberScreen> createState() => _ChamberScreenState();
}

class _ChamberScreenState extends State<ChamberScreen> {
  _Window _window = _Window.day;

  Future<void> _void(Reading r) async {
    final store = BookScope.read(context);
    final values = await promptFields(
      context,
      title: 'Void ${degrees(r.centi)} at ${formatStamp(r.at)}?',
      intro:
          'It stays in the record, struck out, with your reason. Use this '
          'for a probe fault or a typing mistake, then log the right value.',
      fields: [(label: 'Reason *', initial: '', lines: 1, hint: null)],
      action: 'Void reading',
    );
    if (values == null) return;
    final error = await store.apply(
      (b, now) => b.voidReading(r.id, values.single, now),
    );
    if (mounted) showMessage(context, error ?? 'Reading voided');
  }

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final book = store.book;
    final c = book.chamber(widget.chamberId);
    if (c == null) return const Scaffold(body: Center(child: Text('Gone')));
    final now = store.now();
    final to = now + 1;
    final from = to - _window.minutes;
    final rv = review(book, c.id, from, to, now);
    final status = statusOf(c, book.readingsOf(c.id), now);
    final live = rv.readings.where((r) => !r.isVoid).toList();
    final s = rv.stats;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final period = '${dayOf(from)} to ${dayOf(to)}';

    return Scaffold(
      appBar: AppBar(
        title: Text(c.name),
        actions: [
          IconButton(
            tooltip: 'Edit chamber',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => push(context, ChamberForm(chamberId: c.id)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(status.kind),
              Text('${c.kind.label} · limits ${c.band}'),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => push(context, ReadingForm(chamberId: c.id)),
            icon: const Icon(Icons.thermostat),
            label: const Text('Log reading'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => push(context, ImportScreen(chamberId: c.id)),
            icon: const Icon(Icons.upload_file),
            label: const Text('Import data-logger CSV'),
          ),
          const SizedBox(height: 16),
          SegmentedButton<_Window>(
            segments: [
              for (final w in _Window.values)
                ButtonSegment(value: w, label: Text(w.label)),
            ],
            selected: {_window},
            onSelectionChanged: (w) => setState(() => _window = w.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('Last ${_window.label}', style: text.titleMedium),
              ),
              VerdictBadge(rv.verdict),
            ],
          ),
          const SizedBox(height: 8),
          TempChart(chamber: c, readings: live, from: from, to: to),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              Figure('Readings', '${s.count}'),
              Figure(
                'Out of range',
                '${s.outCount}',
                color: s.outCount > 0 ? AppTheme.outColor(scheme) : null,
              ),
              if (s.count > 0) ...[
                Figure('Lowest', degrees(s.minCenti!)),
                Figure('Highest', degrees(s.maxCenti!)),
                Figure('Mean', degrees(s.meanCenti!)),
              ],
              if (s.inRangePermille != null)
                Figure('Time in range', permille(s.inRangePermille!)),
            ],
          ),
          if (rv.findings.isNotEmpty) ...[
            const Heading('To look at'),
            for (final f in rv.findings) FindingTile(f),
          ],
          Heading('Excursions (${rv.excursions.length})'),
          if (rv.excursions.isEmpty) const Text('None in this period.'),
          for (final e in rv.excursions)
            _ExcursionCard(book: book, rv: rv, excursion: e),
          const Heading('Share'),
          OutlinedButton.icon(
            onPressed: () => shareText(
              context,
              chamberReport(book, rv),
              'Temperature record · ${c.name} · $period',
            ),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Share report'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => shareText(
              context,
              readingsCsv(rv),
              'Readings CSV · ${c.name} · $period',
            ),
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Share readings CSV'),
          ),
          Heading('Readings (${rv.readings.length})'),
          if (rv.readings.isEmpty) const Text('No readings in this period.'),
          for (final r in rv.readings.reversed) _ReadingTile(r, onVoid: _void),
        ],
      ),
    );
  }
}

class _ExcursionCard extends StatelessWidget {
  const _ExcursionCard({
    required this.book,
    required this.rv,
    required this.excursion,
  });

  final Book book;
  final ChamberReview rv;
  final Excursion excursion;

  @override
  Widget build(BuildContext context) {
    final cls = rv.classOf(excursion);
    final acts = book.actionsFor(rv.chamber.id, excursion.start);
    final scheme = Theme.of(context).colorScheme;
    final color = cls == ExcursionClass.brief
        ? AppTheme.verdictColor(Verdict.check, scheme)
        : AppTheme.outColor(scheme);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tag(cls.label.toUpperCase(), color),
            const SizedBox(height: 6),
            Text(excursion.describe(rv.now)),
            for (final a in acts)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Action ${formatStamp(a.at)}'
                  '${a.by.isEmpty ? '' : ' by ${a.by}'}: ${a.text}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () =>
                  recordAction(context, rv.chamber.id, excursion.start),
              child: Text(
                acts.isEmpty
                    ? 'Record corrective action'
                    : 'Add another action',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingTile extends StatelessWidget {
  const _ReadingTile(this.r, {required this.onVoid});

  final Reading r;
  final ValueChanged<Reading> onVoid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final details = [
      r.source.label,
      if (r.by.isNotEmpty) r.by,
      if (r.note.isNotEmpty) r.note,
      if (r.isVoid) 'VOID: ${r.voidReason}',
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        '${degrees(r.centi)}  ${readingStatus(r)}',
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: !r.isVoid && r.outOfRange ? AppTheme.outColor(scheme) : null,
          decoration: r.isVoid ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text('${formatStamp(r.at)} · $details'),
      trailing: r.isVoid
          ? null
          : IconButton(
              tooltip: 'Void this reading',
              icon: const Icon(Icons.block),
              onPressed: () => onVoid(r),
            ),
    );
  }
}
