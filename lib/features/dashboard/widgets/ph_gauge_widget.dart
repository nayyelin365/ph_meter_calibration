import 'dart:math';
import 'package:flutter/material.dart';

class PhGaugeWidget extends StatelessWidget {
  final double phValue;
  final double size;

  const PhGaugeWidget({super.key, required this.phValue, this.size = 260});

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
  Widget build(BuildContext context) {
    final color = _phColor(phValue);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GaugePainter(phValue: phValue, color: color),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 24),
              Text(
                phValue.toStringAsFixed(2),
                style: TextStyle(
                  color: color,
                  fontSize: size * 0.22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -2,
                ),
              ),
              Text(
                'pH',
                style: TextStyle(
                  color: Colors.grey[400],
                  fontSize: size * 0.07,
                  letterSpacing: 4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double phValue;
  final Color color;

  _GaugePainter({required this.phValue, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2 - 12;

    const startAngle = pi * 0.75;
    const sweepAngle = pi * 1.5;

    // Track background
    final trackPaint = Paint()
      ..color = const Color(0xFF1A2F44)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      startAngle,
      sweepAngle,
      false,
      trackPaint,
    );

    // pH gradient arc
    final t = (phValue / 14.0).clamp(0.0, 1.0);
    final valuePaint = Paint()
      ..shader = SweepGradient(
        colors: const [
          Color(0xFFFF1744),
          Color(0xFFFF6D00),
          Color(0xFFFFD600),
          Color(0xFF00E676),
          Color(0xFF40C4FF),
          Color(0xFF7C4DFF),
        ],
        startAngle: startAngle,
        endAngle: startAngle + sweepAngle,
        tileMode: TileMode.clamp,
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      startAngle,
      sweepAngle * t,
      false,
      valuePaint,
    );

    // Needle dot at current position
    final needleAngle = startAngle + sweepAngle * t;
    final dotX = cx + radius * cos(needleAngle);
    final dotY = cy + radius * sin(needleAngle);
    canvas.drawCircle(
      Offset(dotX, dotY),
      10,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(dotX, dotY),
      7,
      Paint()..color = color,
    );

    // pH scale labels
    final labelPaint = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i <= 14; i += 2) {
      final angle = startAngle + sweepAngle * (i / 14.0);
      final lx = cx + (radius + 26) * cos(angle);
      final ly = cy + (radius + 26) * sin(angle);
      labelPaint
        ..text = TextSpan(
          text: '$i',
          style: TextStyle(
            color: Colors.grey[500],
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        )
        ..layout();
      labelPaint.paint(
        canvas,
        Offset(lx - labelPaint.width / 2, ly - labelPaint.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.phValue != phValue || old.color != color;
}
