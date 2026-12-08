import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/analysis.dart';
import 'theme.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Copies [text] and says so.
Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showMessage(context, '$what copied');
}

/// Hands [text] to the system share sheet — the user picks the app (email,
/// WhatsApp, a printer app). This app sends nothing itself.
Future<void> shareText(
  BuildContext context,
  String text,
  String subject,
) async {
  try {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  } on Exception {
    if (context.mounted) {
      await copyText(context, text, 'Sharing is not available here, so it was');
    }
  }
}

Future<void> push(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

/// A short label in a coloured outline: a verdict or a chamber status.
class Tag extends StatelessWidget {
  const Tag(this.label, this.color, {super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(8)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class VerdictBadge extends StatelessWidget {
  const VerdictBadge(this.verdict, {super.key});

  final Verdict verdict;

  @override
  Widget build(BuildContext context) => Tag(
    verdict.label,
    AppTheme.verdictColor(verdict, Theme.of(context).colorScheme),
  );
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final StatusKind status;

  @override
  Widget build(BuildContext context) => Tag(
    status.label,
    AppTheme.statusColor(status, Theme.of(context).colorScheme),
  );
}

/// A finding, coloured by how serious it is.
class FindingTile extends StatelessWidget {
  const FindingTile(this.finding, {super.key});

  final Finding finding;

  @override
  Widget build(BuildContext context) {
    final breach = finding.severity == Severity.breach;
    final color = AppTheme.verdictColor(
      breach ? Verdict.excursion : Verdict.check,
      Theme.of(context).colorScheme,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            breach ? Icons.block : Icons.warning_amber_rounded,
            color: color,
            size: 20,
            semanticLabel: breach ? 'Breach' : 'Check',
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(finding.message)),
        ],
      ),
    );
  }
}

/// A red card for something the user must know before trusting the screen.
class Notice extends StatelessWidget {
  const Notice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(message, style: TextStyle(color: scheme.onErrorContainer)),
      ),
    );
  }
}

/// A plain text field with a label; [error] shown under it when not null.
class Field extends StatelessWidget {
  const Field(
    this.controller,
    this.label, {
    this.onChanged,
    this.error,
    this.helper,
    this.number = false,
    this.hint,
    this.lines = 1,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final String? error;
  final String? helper;
  final bool number;
  final String? hint;
  final int lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          helperText: helper,
          helperMaxLines: 3,
        ),
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : null,
        minLines: 1,
        maxLines: lines,
        onChanged: onChanged,
      ),
    );
  }
}

/// A labelled figure in a summary card.
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {this.color, super.key});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.bodySmall),
        Text(value, style: text.titleLarge?.copyWith(color: color)),
      ],
    );
  }
}

/// Section heading inside a list.
class Heading extends StatelessWidget {
  const Heading(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleLarge),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// One text field in a [promptFields] dialog.
typedef PromptField = ({String label, String initial, int lines, String? hint});

/// A dialog of text fields; returns their values, or null on Cancel. The
/// dialog owns its controllers, so they outlive the closing animation.
Future<List<String>?> promptFields(
  BuildContext context, {
  required String title,
  required String intro,
  required List<PromptField> fields,
  required String action,
}) => showDialog<List<String>>(
  context: context,
  builder: (_) =>
      _PromptDialog(title: title, intro: intro, fields: fields, action: action),
);

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.intro,
    required this.fields,
    required this.action,
  });

  final String title;
  final String intro;
  final List<PromptField> fields;
  final String action;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final List<TextEditingController> _controllers = [
    for (final f in widget.fields) TextEditingController(text: f.initial),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.intro),
            const SizedBox(height: 12),
            for (var i = 0; i < widget.fields.length; i++)
              Field(
                _controllers[i],
                widget.fields[i].label,
                lines: widget.fields[i].lines,
                hint: widget.fields[i].hint,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, [for (final c in _controllers) c.text]),
          child: Text(widget.action),
        ),
      ],
    );
  }
}
