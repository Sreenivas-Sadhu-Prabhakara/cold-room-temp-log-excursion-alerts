import 'package:flutter/material.dart';

import '../domain/model.dart';
import '../domain/temperature.dart';
import 'app_scope.dart';
import 'common.dart';

/// Adds a chamber, or edits one when [chamberId] is given. New limits only
/// apply to readings logged after the change.
class ChamberForm extends StatefulWidget {
  const ChamberForm({this.chamberId, super.key});

  final String? chamberId;

  @override
  State<ChamberForm> createState() => _ChamberFormState();
}

class _ChamberFormState extends State<ChamberForm> {
  late final Chamber? _old = widget.chamberId == null
      ? null
      : BookScope.read(context).book.chamber(widget.chamberId!);
  late ChamberKind _kind = _old?.kind ?? ChamberKind.chiller;
  late final _name = TextEditingController(text: _old?.name ?? '');
  late final _min = TextEditingController(
    text: formatCenti(_old?.minCenti ?? _kind.defaultMin),
  );
  late final _max = TextEditingController(
    text: formatCenti(_old?.maxCenti ?? _kind.defaultMax),
  );
  late final _interval = TextEditingController(
    text: '${_old?.intervalMinutes ?? 240}',
  );
  late final _tolerance = TextEditingController(
    text: '${_old?.toleranceMinutes ?? 30}',
  );

  @override
  void dispose() {
    for (final c in [_name, _min, _max, _interval, _tolerance]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickKind(ChamberKind k) {
    setState(() {
      _kind = k;
      if (_old == null) {
        _min.text = formatCenti(k.defaultMin);
        _max.text = formatCenti(k.defaultMax);
      }
    });
  }

  Future<void> _save() async {
    final min = parseCenti(_min.text);
    final max = parseCenti(_max.text);
    final interval = int.tryParse(_interval.text.trim());
    final tolerance = int.tryParse(_tolerance.text.trim());
    if (min == null || max == null || interval == null || tolerance == null) {
      return showMessage(context, 'Fill in every field with a number');
    }
    final store = BookScope.read(context);
    final c = Chamber(
      id: _old?.id ?? store.newId('ch'),
      name: _name.text.trim(),
      kind: _kind,
      minCenti: min,
      maxCenti: max,
      intervalMinutes: interval,
      toleranceMinutes: tolerance,
    );
    final error = await store.apply(
      (b, now) => _old == null ? b.addChamber(c, now) : b.updateChamber(c, now),
    );
    if (!mounted) return;
    if (error != null) return showMessage(context, error);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_old == null ? 'New chamber' : 'Edit ${_old.name}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Field(
            _name,
            'Chamber name *',
            hint: 'e.g. Cold room 1, KA-01-AB-1234',
          ),
          Text('Type', style: text.bodySmall),
          const SizedBox(height: 6),
          DropdownButtonFormField<ChamberKind>(
            isExpanded: true,
            initialValue: _kind,
            items: [
              for (final k in ChamberKind.values)
                DropdownMenuItem(value: k, child: Text(k.label)),
            ],
            onChanged: (k) => k == null ? null : _pickKind(k),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Field(_min, 'Lowest °C *', number: true)),
              const SizedBox(width: 12),
              Expanded(child: Field(_max, 'Highest °C *', number: true)),
            ],
          ),
          Text(
            'The type only fills in starting limits. Set the real band from '
            'the product\'s storage condition, your buyer\'s spec and your '
            'HACCP plan — check current rules.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 14),
          Field(
            _interval,
            'Reading due every (minutes) *',
            number: true,
            helper:
                'e.g. 240 for a hand reading every 4 hours, 15 for a data '
                'logger. Silence longer than one and a half times this is a gap in the record.',
          ),
          Field(
            _tolerance,
            'Out-of-range tolerance, minutes *',
            number: true,
            helper:
                'How long it may be outside the band (door opening, '
                'defrost) before it is an excursion. From your HACCP plan.',
          ),
          if (_old != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                'Readings already logged keep the limits they were logged '
                'with. The change is written to the audit log.',
                style: text.bodySmall,
              ),
            ),
          FilledButton(
            onPressed: _save,
            child: Text(_old == null ? 'Add chamber' : 'Save changes'),
          ),
        ],
      ),
    );
  }
}
