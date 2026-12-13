import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'apple_components.dart';

class AttendanceGauge extends StatelessWidget {
  const AttendanceGauge({
    super.key,
    required this.percentage,
    required this.targetPercentage,
    this.size = 126,
  });

  final double percentage;
  final double targetPercentage;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.statusColorForPercentage(percentage, targetPercentage);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final clampedPct = percentage.clamp(0.0, 100.0);

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clampedPct),
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 480),
        curve: Curves.easeOutCubic,
        builder: (context, animatedPct, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(size, size),
                painter: _GaugePainter(
                  percentage: animatedPct,
                  targetPercentage: targetPercentage.clamp(0.0, 100.0),
                  accentColor: accent,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedNumeral(
                    value: percentage,
                    formatter: (v) => '${v.toStringAsFixed(1)}%',
                    style: AppTheme.pixel(
                      fontSize: size * 0.142,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'MIN ${targetPercentage.toStringAsFixed(0)}%',
                    style: AppTheme.pixel(
                      fontSize: 9.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.percentage,
    required this.targetPercentage,
    required this.accentColor,
  });

  final double percentage;
  final double targetPercentage;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 9;
    const startAngle = -math.pi * 0.5;

    final trackPaint = Paint()
      ..color = AppTheme.surfaceFill
      ..strokeWidth = 8.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    final sweep = (percentage / 100.0) * 2 * math.pi;
    final arcPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 8.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    if (sweep > 0.01) {
      canvas.drawArc(rect, startAngle, sweep, false, arcPaint);
    }

    // Crisp white threshold marker
    final targetAngle = startAngle + (targetPercentage / 100.0) * 2 * math.pi;
    final inner = Offset(
      center.dx + (radius - 5.5) * math.cos(targetAngle),
      center.dy + (radius - 5.5) * math.sin(targetAngle),
    );
    final outer = Offset(
      center.dx + (radius + 5.5) * math.cos(targetAngle),
      center.dy + (radius + 5.5) * math.sin(targetAngle),
    );
    final tickPaint = Paint()
      ..color = AppTheme.inkWhite
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(inner, outer, tickPaint);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) {
    return oldDelegate.percentage != percentage ||
        oldDelegate.targetPercentage != targetPercentage ||
        oldDelegate.accentColor != accentColor;
  }
}
