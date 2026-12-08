import 'package:flutter/material.dart';

import '../domain/clock.dart';
import '../domain/model.dart';
import 'app_scope.dart';
import 'common.dart';

/// Asks what was done about the excursion that started at [start] and
/// writes it to the record (HACCP principle 5: corrective action).
Future<void> recordAction(
  BuildContext context,
  String chamberId,
  int start,
) async {
  final store = BookScope.read(context);
  final values = await promptFields(
    context,
    title: 'Corrective action',
    intro: 'For the excursion from ${formatStamp(start)}',
    fields: [
      (
        label: 'What was done *',
        initial: '',
        lines: 4,
        hint: 'e.g. door closed, unit reset, product checked or held',
      ),
      (label: 'Done by', initial: store.book.operator, lines: 1, hint: null),
    ],
    action: 'Save action',
  );
  if (values == null) return;
  final error = await store.apply(
    (b, now) => b.addAction(
      CorrectiveAction(
        id: store.newId('act'),
        chamberId: chamberId,
        excursionStart: start,
        text: values[0].trim(),
        by: values[1].trim(),
        at: now,
      ),
      now,
    ),
  );
  if (context.mounted) {
    showMessage(context, error ?? 'Corrective action recorded');
  }
}
