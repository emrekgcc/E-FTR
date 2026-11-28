import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../domain/models.dart';
import 'theme.dart';

class MeasurementChart extends StatelessWidget {
  const MeasurementChart({
    super.key,
    required this.points,
    required this.unit,
    this.minimum,
    this.maximum,
    this.height = 240,
  });
  final List<MeasurementPoint> points;
  final String unit;
  final double? minimum, maximum;
  final double height;
  @override
  Widget build(BuildContext context) {
    if (points.every((p) => p.value == null)) {
      return const EmptyState(
        'Bu yöntemle ölçüm yok.',
        'Yeni muayeneler kaydedildiğinde grafik oluşacak.',
        icon: Icons.show_chart,
      );
    }
    return Semantics(
      label: points
          .map(
            (p) =>
                '${DateFormat('d MMM', 'tr').format(p.date)}: ${numberLabel(p.value)} $unit',
          )
          .join('; '),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _MeasurementPainter(
            points,
            unit,
            MediaQuery.textScalerOf(context),
            minimum,
            maximum,
          ),
        ),
      ),
    );
  }
}

class _MeasurementPainter extends CustomPainter {
  _MeasurementPainter(
    this.points,
    this.unit,
    this.scaler,
    this.minimum,
    this.maximum,
  );
  final List<MeasurementPoint> points;
  final String unit;
  final TextScaler scaler;
  final double? minimum, maximum;
  void label(Canvas canvas, String value, Offset at, {bool right = false}) {
    final text = TextPainter(
      text: TextSpan(
        text: value,
        style: const TextStyle(color: muted, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    text.paint(canvas, Offset(right ? at.dx - text.width : at.dx, at.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final values = points
        .where((p) => p.value != null)
        .map((p) => p.value!)
        .toList();
    if (values.isEmpty) return;
    var low = values.reduce(min), high = values.reduce(max);
    if (low == high) {
      final padding = max(high.abs() * .05, 1.0);
      low -= padding;
      high += padding;
    }
    final roughStep = (high - low) / 4;
    final magnitude = pow(10, (log(roughStep) / ln10).floor()).toDouble();
    final normalized = roughStep / magnitude;
    final step =
        (normalized <= 1
            ? 1
            : normalized <= 2
            ? 2
            : normalized <= 2.5
            ? 2.5
            : normalized <= 5
            ? 5
            : 10) *
        magnitude;
    low = (low / step).floor() * step;
    high = (high / step).ceil() * step;
    low = minimum ?? low;
    high = maximum ?? high;
    final chart = Rect.fromLTRB(52, 18, size.width - 16, size.height - 38);
    final duration = max(
      1,
      points.last.date.millisecondsSinceEpoch -
          points.first.date.millisecondsSinceEpoch,
    );
    Offset position(MeasurementPoint p) => Offset(
      chart.left +
          (points.length == 1
                  ? .5
                  : (p.date.millisecondsSinceEpoch -
                            points.first.date.millisecondsSinceEpoch) /
                        duration) *
              chart.width,
      chart.bottom - ((p.value! - low) / (high - low)) * chart.height,
    );
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    final intervals = minimum == 0 && maximum == 10
        ? 5
        : max(1, ((high - low) / step).round());
    for (int i = 0; i <= intervals; i++) {
      final y = chart.top + chart.height * i / intervals;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
      label(
        canvas,
        numberLabel(high - (high - low) * i / intervals),
        Offset(chart.left - 8, y - 8),
        right: true,
      );
    }
    final stroke = Paint()
      ..color = accent
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    for (final p in points) {
      if (p.value == null) {
        previous = null;
        continue;
      }
      final pos = position(p);
      if (previous != null) canvas.drawLine(previous, pos, stroke);
      canvas.drawCircle(pos, 5, Paint()..color = Colors.white);
      canvas.drawCircle(pos, 4, Paint()..color = accent);
      previous = pos;
    }
    label(
      canvas,
      DateFormat('d MMM', 'tr').format(points.first.date),
      Offset(chart.left, chart.bottom + 14),
    );
    if (points.length > 1) {
      label(
        canvas,
        DateFormat('d MMM', 'tr').format(points.last.date),
        Offset(chart.right, chart.bottom + 14),
        right: true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MeasurementPainter old) =>
      old.points != points ||
      old.unit != unit ||
      old.scaler != scaler ||
      old.minimum != minimum ||
      old.maximum != maximum;
}
