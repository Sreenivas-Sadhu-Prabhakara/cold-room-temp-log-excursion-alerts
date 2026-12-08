import 'package:flutter/material.dart';

import '../domain/model.dart';
import 'app_scope.dart';
import 'common.dart';

/// Business name and licence number for reports, the default "read by"
/// name, the late-entry threshold, and the way to wipe the device.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Book _book = BookScope.read(context).book;
  late final _site = TextEditingController(text: _book.site);
  late final _licence = TextEditingController(text: _book.licence);
  late final _operator = TextEditingController(text: _book.operator);
  late final _late = TextEditingController(text: '${_book.lateMinutes}');

  @override
  void dispose() {
    for (final c in [_site, _licence, _operator, _late]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final late = int.tryParse(_late.text.trim());
    if (late == null) {
      return showMessage(context, 'Late-entry threshold must be a number');
    }
    final error = await BookScope.read(context).apply(
      (b, now) => b.withSettings(
        site: _site.text,
        licence: _licence.text,
        operator: _operator.text,
        lateMinutes: late,
        now: now,
      ),
    );
    if (!mounted) return;
    if (error != null) return showMessage(context, error);
    Navigator.pop(context);
  }

  Future<void> _deleteAll() async {
    final store = BookScope.read(context);
    final ok = await confirm(
      context,
      title: 'Delete everything?',
      body:
          'Every chamber, reading, corrective action and the audit log on '
          'this device are removed. Share the audit log CSV first if you '
          'need to keep the record. This cannot be undone.',
      action: 'Delete everything',
    );
    if (!ok) return;
    await store.deleteEverything();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Field(_site, 'Business / cold store name (printed on reports)'),
          Field(
            _licence,
            'Licence or registration no.',
            helper:
                'e.g. FSSAI licence / registration no., or FDA-PH LTO no. — '
                'printed as declared, never checked',
          ),
          Field(_operator, 'Read by (filled in on new readings)'),
          Field(
            _late,
            'Late entry after (minutes)',
            number: true,
            helper:
                'A hand reading typed in longer than this after it was '
                'taken is marked late in the report.',
          ),
          FilledButton(onPressed: _save, child: const Text('Save')),
          const SizedBox(height: 32),
          Text(
            'Everything stays on this device: no account, no server, no '
            'sync. Share reports and the audit log CSV to keep a copy '
            'elsewhere.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _deleteAll,
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
  }
}
