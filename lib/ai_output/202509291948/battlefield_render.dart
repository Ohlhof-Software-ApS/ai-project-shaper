import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'battlefield_models.dart';

// Painters extracted for reuse and testability.

class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0x1111FF99), Color(0x110099FF)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final gridPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1;

    const hGap = 64.0;
    for (double x = 0; x <= size.width; x += hGap) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    const vGap = 72.0;
    for (double y = 0; y <= size.height; y += vGap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SidePatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white;
    final rnd = math.Random(42);
    for (int i = 0; i < 200; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final r = rnd.nextDouble() * 2 + 0.5;
      p.color = Colors.white.withOpacity(0.07 + rnd.nextDouble() * 0.05);
      canvas.drawCircle(Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class VfxPainter extends CustomPainter {
  final List<AttackVfx> vfx;
  VfxPainter(this.vfx);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final fx in vfx) {
      final t = (fx.time / fx.duration).clamp(0.0, 1.0);
      final alpha = (1.0 - t);
      paint
        ..color = fx.color.withOpacity(alpha)
        ..strokeWidth = ui.lerpDouble(4, 1, t)!;

      // Slight bend for ranged to suggest projectile trail (mock)
      final path = Path();
      final mid = Offset.lerp(fx.from, fx.to, 0.5)! + Offset(0, (fx.from.dy < fx.to.dy ? 1 : -1) * 12 * (1 - t));
      path.moveTo(fx.from.dx, fx.from.dy);
      path.quadraticBezierTo(mid.dx, mid.dy, fx.to.dx, fx.to.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant VfxPainter oldDelegate) => true;
}
