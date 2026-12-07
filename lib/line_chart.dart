part of 'main.dart';

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.labels,
    required this.values,
    required this.unit,
    required this.primary,
    required this.secondary,
    required this.grid,
    required this.text,
  });
  final List<String> labels;
  final List<List<double>> values;
  final String unit;
  final Color primary;
  final Color secondary;
  final Color grid;
  final Color text;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 42.0, right = 10.0, top = 12.0, bottom = 28.0;
    final width = size.width - left - right;
    final height = size.height - top - bottom;
    final all = values.expand((series) => series).toList();
    var minimum = all.reduce((a, b) => a < b ? a : b);
    var maximum = all.reduce((a, b) => a > b ? a : b);
    if (minimum == maximum) {
      minimum = 0;
      maximum = maximum == 0 ? 1 : maximum * 1.1;
    }
    final padding = (maximum - minimum) * .12;
    minimum = (minimum - padding).clamp(0, double.infinity);
    maximum += padding;
    final paint = Paint()..strokeWidth = 1;
    for (var index = 0; index < 4; index++) {
      final y = top + height * index / 3;
      paint.color = grid.withValues(alpha: .55);
      canvas.drawLine(Offset(left, y), Offset(left + width, y), paint);
      final value = maximum - (maximum - minimum) * index / 3;
      _text(
        canvas,
        '${_format(value)}${unit.isEmpty ? '' : ' $unit'}',
        Offset(0, y - 7),
        10,
      );
    }
    for (var index = 0; index < labels.length; index++) {
      final x = left + width * index / (labels.length - 1);
      _text(canvas, labels[index], Offset(x - 10, top + height + 8), 10);
    }
    final colors = [primary, secondary];
    for (var seriesIndex = 0; seriesIndex < values.length; seriesIndex++) {
      final series = values[seriesIndex];
      final line = Paint()
        ..color = colors[seriesIndex]
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var index = 0; index < series.length; index++) {
        final x = left + width * index / (series.length - 1);
        final y =
            top +
            height -
            ((series[index] - minimum) / (maximum - minimum)) * height;
        if (index == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(
          Offset(x, y),
          4,
          Paint()..color = colors[seriesIndex],
        );
      }
      canvas.drawPath(path, line);
    }
  }

  String _format(double value) {
    if (value >= 1000) return value.toStringAsFixed(0);
    if (value >= 10) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }

  void _text(Canvas canvas, String value, Offset offset, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(color: text, fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) =>
      old.values != values ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.grid != grid ||
      old.text != text;
}
