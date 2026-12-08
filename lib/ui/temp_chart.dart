import 'package:flutter/material.dart';

import '../domain/clock.dart';
import '../domain/model.dart';
import '../domain/temperature.dart';
import 'theme.dart';

/// Temperature over the period: the allowed band shaded, out-of-range
/// readings in red, a silence longer than the gap allowance left blank.
class TempChart extends StatelessWidget {
  const TempChart({
    required this.chamber,
    required this.readings,
    required this.from,
    required this.to,
    super.key,
  });

  final Chamber chamber;

  /// Live (not void) readings in the period, oldest first.
  final List<Reading> readings;
  final int from;
  final int to;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme.bodySmall!;
    final outs = readings.where((r) => r.outOfRange).length;
    return Semantics(
      label:
          'Temperature chart, ${formatStamp(from)} to ${formatStamp(to)}: '
          '${readings.length} readings, $outs out of range',
      child: SizedBox(
        height: 200,
        child: CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(
            chamber: chamber,
            readings: readings,
            from: from,
            to: to,
            line: scheme.primary,
            band: scheme.primary.withValues(alpha: 0.12),
            out: AppTheme.outColor(scheme),
            grid: scheme.outlineVariant,
            label: text,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.chamber,
    required this.readings,
    required this.from,
    required this.to,
    required this.line,
    required this.band,
    required this.out,
    required this.grid,
    required this.label,
  });

  final Chamber chamber;
  final List<Reading> readings;
  final int from;
  final int to;
  final Color line;
  final Color band;
  final Color out;
  final Color grid;
  final TextStyle label;

  static const double _left = 44;
  static const double _bottom = 20;

  void _text(Canvas canvas, String s, Offset at, {bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: label),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, right ? at - Offset(tp.width, tp.height / 2) : at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    var lo = chamber.minCenti, hi = chamber.maxCenti;
    for (final r in readings) {
      if (r.centi < lo) lo = r.centi;
      if (r.centi > hi) hi = r.centi;
    }
    final pad = (hi - lo) ~/ 8 + 50;
    lo -= pad;
    hi += pad;
    final w = size.width - _left;
    final h = size.height - _bottom;
    final span = to - from < 1 ? 1 : to - from;
    double x(int t) => _left + w * (t - from) / span;
    double y(int c) => h - h * (c - lo) / (hi - lo);

    canvas.drawRect(
      Rect.fromLTRB(
        _left,
        y(chamber.maxCenti),
        size.width,
        y(chamber.minCenti),
      ),
      Paint()..color = band,
    );
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final c in [chamber.minCenti, chamber.maxCenti]) {
      canvas.drawLine(Offset(_left, y(c)), Offset(size.width, y(c)), gridPaint);
      _text(canvas, formatCenti(c), Offset(_left - 4, y(c)), right: true);
    }
    canvas.drawLine(Offset(_left, h), Offset(size.width, h), gridPaint);
    _text(canvas, formatStamp(from), Offset(_left, h + 3));
    final end = formatStamp(to);
    _text(canvas, end, Offset(size.width - end.length * 6.2, h + 3));

    final path = Path();
    final linePaint = Paint()
      ..color = line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < readings.length; i++) {
      final p = Offset(x(readings[i].at), y(readings[i].centi));
      final broken =
          i == 0 || readings[i].at - readings[i - 1].at > chamber.gapMinutes;
      broken ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, linePaint);
    for (final r in readings) {
      canvas.drawCircle(
        Offset(x(r.at), y(r.centi)),
        r.outOfRange ? 4 : 2.5,
        Paint()..color = r.outOfRange ? out : line,
      );
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.readings != readings ||
      old.from != from ||
      old.to != to ||
      old.line != line;
}
