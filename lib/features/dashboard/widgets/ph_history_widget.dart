import 'dart:math';
import 'package:flutter/material.dart';
import '../../bluetooth/models/ph_reading.dart';

class PhHistoryWidget extends StatelessWidget {
  final List<PhReading> readings;

  const PhHistoryWidget({super.key, required this.readings});

  @override
  Widget build(BuildContext context) {
    if (readings.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        child: Text('No data yet', style: TextStyle(color: Colors.grey[600])),
      );
    }

    return SizedBox(
      height: 120,
      child: CustomPaint(
        size: const Size(double.infinity, 120),
        painter: _HistoryPainter(readings: readings),
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  final List<PhReading> readings;

  _HistoryPainter({required this.readings});

  Color _phColor(double ph) {
    if (ph < 4) return const Color(0xFFFF1744);
    if (ph < 6) return const Color(0xFFFF6D00);
    if (ph < 6.5) return const Color(0xFFFFD600);
    if (ph <= 7.5) return const Color(0xFF00E676);
    if (ph <= 9) return const Color(0xFF40C4FF);
    if (ph <= 11) return const Color(0xFF7C4DFF);
    return const Color(0xFF6200EA);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (readings.isEmpty) return;

    final values = readings.map((r) => r.calibratedValue).toList();
    final minV = values.reduce(min).clamp(0.0, 14.0);
    final maxV = values.reduce(max).clamp(0.0, 14.0);
    final range = max(maxV - minV, 1.0);

    final path = Path();
    final linePaint = Paint()
      ..color = const Color(0xFF00BFA5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (int i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1).clamp(1, 9999);
      final y = size.height - (size.height - 16) * ((values[i] - minV) / range) - 8;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    // Fill gradient under line
    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFF00BFA5).withValues(alpha: 0.3),
            Colors.transparent,
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(path, linePaint);

    // Dot for last reading
    final lastX = size.width;
    final lastY = size.height -
        (size.height - 16) * ((values.last - minV) / range) - 8;
    canvas.drawCircle(
        Offset(lastX, lastY), 5, Paint()..color = _phColor(values.last));
  }

  @override
  bool shouldRepaint(_HistoryPainter old) => old.readings != readings;
}
