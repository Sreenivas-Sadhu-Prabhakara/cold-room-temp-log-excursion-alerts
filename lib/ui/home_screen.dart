import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/clock.dart';
import '../domain/model.dart';
import '../domain/temperature.dart';
import 'app_scope.dart';
import 'audit_screen.dart';
import 'chamber_form.dart';
import 'chamber_screen.dart';
import 'common.dart';
import 'reading_form.dart';
import 'settings_screen.dart';
import 'theme.dart';

/// Every chamber with its state right now: OK, out of range, or a reading
/// overdue. Re-checked every minute while open.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final book = store.book;
    final now = store.now();
    final text = Theme.of(context).textTheme;
    final statuses = {
      for (final c in book.chambers)
        c.id: statusOf(c, book.readingsOf(c.id), now),
    };
    final alarms = book.chambers
        .where((c) => statuses[c.id]!.kind == StatusKind.alarm)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cold-room log'),
        actions: [
          IconButton(
            tooltip: 'Audit log',
            icon: const Icon(Icons.verified_outlined),
            onPressed: () => push(context, const AuditScreen()),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => push(context, const SettingsScreen()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!store.isPersistent)
            const Notice(
              'This device gave the app no storage: readings are checked '
              'but not kept. Share each report before closing.',
            ),
          if (store.saveError != null) Notice(store.saveError!),
          for (final c in alarms)
            Notice(
              'ALERT: ${c.name} is out of range — '
              '${rangeWarning(c, statuses[c.id]!.last!.centi)}, since '
              '${formatStamp(statuses[c.id]!.since!)}. Act, then record '
              'what was done.',
            ),
          if (book.site.isNotEmpty) Text(book.site, style: text.titleMedium),
          Heading(
            'Chambers',
            trailing: TextButton.icon(
              onPressed: () => push(context, const ChamberForm()),
              icon: const Icon(Icons.add),
              label: const Text('Add chamber'),
            ),
          ),
          if (book.chambers.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No chambers yet.', style: text.titleMedium),
                    const SizedBox(height: 6),
                    const Text(
                      'Add each cold room, freezer or reefer van with its '
                      'temperature limits, then log readings by hand or '
                      'import a data logger\'s CSV.',
                    ),
                  ],
                ),
              ),
            ),
          for (final c in book.chambers)
            _ChamberCard(chamber: c, status: statuses[c.id]!, now: now),
        ],
      ),
    );
  }
}

class _ChamberCard extends StatelessWidget {
  const _ChamberCard({
    required this.chamber,
    required this.status,
    required this.now,
  });

  final Chamber chamber;
  final ChamberStatus status;
  final int now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final last = status.last;
    return Card(
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        onTap: () => push(context, ChamberScreen(chamberId: chamber.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(chamber.name, style: text.titleLarge)),
                  StatusBadge(status.kind),
                ],
              ),
              const SizedBox(height: 4),
              Text('${chamber.kind.label} · limits ${chamber.band}'),
              const SizedBox(height: 8),
              if (last == null)
                const Text('No readings yet.')
              else
                Text(
                  'Last ${degrees(last.centi)} at ${formatStamp(last.at)} '
                  '(${duration(now - last.at)} ago)',
                  style: TextStyle(
                    color: last.outOfRange ? AppTheme.outColor(scheme) : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (status.dueAt != null)
                Text(
                  status.dueAt! < now
                      ? 'Reading was due ${formatStamp(status.dueAt!)}'
                      : 'Next reading due ${timeOf(status.dueAt!)}',
                  style: text.bodySmall,
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    push(context, ReadingForm(chamberId: chamber.id)),
                icon: const Icon(Icons.thermostat),
                label: Text('Log reading · ${chamber.name}'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
