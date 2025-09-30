import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class FloatingBouncingObjectsPage extends StatefulWidget {
  const FloatingBouncingObjectsPage({super.key});

  @override
  State<FloatingBouncingObjectsPage> createState() => _FloatingBouncingObjectsPageState();
}

class _FloatingBouncingObjectsPageState extends State<FloatingBouncingObjectsPage>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration? _lastTs;

  final Random _rng = Random();
  final List<_FloatingShape> _shapes = [];

  // Tunables
  static const int initialCount = 10;
  static const double maxSizeScreenHeightFraction = 0.10; // 10%
  static const double minSizeScreenHeightFraction = 0.04; // 4% (to avoid tiny starting shapes)
  static const double shrinkFactorPerBounce = 0.90; // shrink 10% per bounce
  static const double minRemovalSizePx = 2.0; // remove when size <= this
  static const double minSpeed = 25.0; // px/s
  static const double maxSpeed = 60.0; // px/s
  static const double minAngularVel = -1.0; // rad/s
  static const double maxAngularVel = 1.0; // rad/s

  Size? _lastSize;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureShapes(Size size) {
    if (_shapes.isEmpty) {
      _spawnShapes(size);
    }
  }

  void _spawnShapes(Size size) {
    _shapes.clear();
    final double h = size.height;
    final double minSize = h * minSizeScreenHeightFraction;
    final double maxSize = h * maxSizeScreenHeightFraction;

    for (int i = 0; i < initialCount; i++) {
      final double sz = _lerp(minSize, maxSize, _rng.nextDouble());
      final double r = sz / 2;

      // Place fully inside the screen
      final double x = _lerp(r, size.width - r, _rng.nextDouble());
      final double y = _lerp(r, size.height - r, _rng.nextDouble());

      // Velocity: random direction with speed in [minSpeed, maxSpeed]
      final double speed = _lerp(minSpeed, maxSpeed, _rng.nextDouble());
      final double angle = _rng.nextDouble() * 2 * pi;
      final Offset vel = Offset(cos(angle), sin(angle)) * speed;

      final double angVel = _lerp(minAngularVel, maxAngularVel, _rng.nextDouble());

      _shapes.add(
        _FloatingShape(
          position: Offset(x, y),
          velocity: vel,
          size: sz,
          color: _randomNiceColor(_rng),
          shape: _randomShape(_rng),
          rotation: _rng.nextDouble() * 2 * pi,
          angularVelocity: angVel,
        ),
      );
    }
  }

  static Color _randomNiceColor(Random rng) {
    // Vivid but balanced colors
    final double h = rng.nextDouble() * 360.0;
    return HSVColor.fromAHSV(1.0, h, 0.65 + rng.nextDouble() * 0.30, 0.85).toColor();
  }

  static _ShapeType _randomShape(Random rng) {
    const values = _ShapeType.values;
    return values[rng.nextInt(values.length)];
  }

  void _onTick(Duration elapsed) {
    if (_lastTs == null) {
      _lastTs = elapsed;
      return;
    }
    final double dt = (elapsed - _lastTs!).inMicroseconds / 1e6;
    _lastTs = elapsed;

    if (_lastSize == null || _shapes.isEmpty) {
      // Nothing to animate yet (or to be respawned in build via _ensureShapes)
      setState(() {});
      return;
    }

    // Cap dt to avoid tunneling on frame hiccups
    final double step = dt.clamp(0.0, 1 / 30);
    final Size bounds = _lastSize!;

    bool anyRemoved = false;

    for (final s in _shapes) {
      // Integrate motion
      s.position += s.velocity * step;
      s.rotation += s.angularVelocity * step;

      // Collision with bounds (axis-aligned), reflect velocity components
      final double r = s.size / 2;
      bool collided = false;

      // X-axis walls
      if (s.position.dx - r < 0) {
        s.position = Offset(r, s.position.dy);
        s.velocity = Offset(-s.velocity.dx, s.velocity.dy);
        collided = true;
      } else if (s.position.dx + r > bounds.width) {
        s.position = Offset(bounds.width - r, s.position.dy);
        s.velocity = Offset(-s.velocity.dx, s.velocity.dy);
        collided = true;
      }

      // Y-axis walls
      if (s.position.dy - r < 0) {
        s.position = Offset(s.position.dx, r);
        s.velocity = Offset(s.velocity.dx, -s.velocity.dy);
        collided = true;
      } else if (s.position.dy + r > bounds.height) {
        s.position = Offset(s.position.dx, bounds.height - r);
        s.velocity = Offset(s.velocity.dx, -s.velocity.dy);
        collided = true;
      }

      if (collided) {
        // Shrink on bounce
        final double newSize = s.size * shrinkFactorPerBounce;
        s.size = newSize;
      }
    }

    // Remove tiny shapes
    _shapes.removeWhere((s) => s.size <= minRemovalSizePx);
    if (_shapes.isEmpty) {
      anyRemoved = true;
    }

    if (mounted) {
      setState(() {
        if (anyRemoved) {
          // Will respawn on next build when size is known
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final Size size = Size(constraints.maxWidth, constraints.maxHeight);
        _lastSize = size;
        _ensureShapes(size);

        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Subtle background gradient for richness
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0F1020), Color(0xFF0B0C18)],
                  ),
                ),
              ),
              CustomPaint(
                painter: _ShapesPainter(shapes: _shapes),
                child: const SizedBox.expand(),
              ),
              // Optional overlay text
              if (_shapes.isEmpty)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'All gone! Restarting…',
                        style: TextStyle(color: Colors.white70),
                      )
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ShapesPainter extends CustomPainter {
  final List<_FloatingShape> shapes;
  _ShapesPainter({required this.shapes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in shapes) {
      final Paint paint = Paint()
        ..color = s.color
        ..style = PaintingStyle.fill;

      final double r = s.size / 2;

      canvas.save();
      canvas.translate(s.position.dx, s.position.dy);
      canvas.rotate(s.rotation);

      switch (s.shape) {
        case _ShapeType.circle:
          canvas.drawCircle(Offset.zero, r, paint);
          break;
        case _ShapeType.square:
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: s.size, height: s.size), paint);
          break;
        case _ShapeType.roundedRect:
          final RRect rr = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: s.size, height: s.size * 0.75),
            Radius.circular(s.size * 0.2),
          );
          canvas.drawRRect(rr, paint);
          break;
        case _ShapeType.triangle:
          canvas.drawPath(_regularPolygonPath(sides: 3, radius: r), paint);
          break;
        case _ShapeType.pentagon:
          canvas.drawPath(_regularPolygonPath(sides: 5, radius: r), paint);
          break;
        case _ShapeType.star:
          canvas.drawPath(_starPath(points: 5, outerRadius: r, innerRadius: r * 0.5), paint);
          break;
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ShapesPainter oldDelegate) => true;

  Path _regularPolygonPath({required int sides, required double radius}) {
    final Path path = Path();
    final double step = 2 * pi / sides;
    for (int i = 0; i < sides; i++) {
      final double a = -pi / 2 + i * step; // start at top
      final Offset p = Offset(cos(a) * radius, sin(a) * radius);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }

  Path _starPath({required int points, required double outerRadius, required double innerRadius}) {
    final Path path = Path();
    final int total = points * 2;
    final double step = pi / points; // 180/points degrees
    for (int i = 0; i < total; i++) {
      final double rad = (i.isEven) ? outerRadius : innerRadius;
      final double a = -pi / 2 + i * step; // start at top
      final Offset p = Offset(cos(a) * rad, sin(a) * rad);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    return path;
  }
}

class _FloatingShape {
  Offset position;
  Offset velocity; // px/s
  double size; // px, interpreted as bounding box size (or diameter)
  final Color color;
  final _ShapeType shape;
  double rotation; // radians
  double angularVelocity; // rad/s

  _FloatingShape({
    required this.position,
    required this.velocity,
    required this.size,
    required this.color,
    required this.shape,
    required this.rotation,
    required this.angularVelocity,
  });
}

enum _ShapeType { circle, square, roundedRect, triangle, pentagon, star }

// Utilities

double _lerp(double a, double b, double t) => a + (b - a) * t;

/*
Mocked content notice:
- Physics is simplified: axis-aligned boundary collisions use ideal, perfectly elastic reflections
  without a physics engine. This is intentional to provide a working prototype level Page.
- Shape collisions between objects are NOT implemented (only wall bounces as requested).
- Shrink on bounce uses a constant factor per bounce and removes objects when very small.
*/

// Instruction prompt for another AI to implement missing/advanced functionality.
// Paste the following prompt into your AI/codegen tool:
const String nextAiImplementationPrompt = """
You are given a single-file Flutter page that renders multiple animated shapes that bounce off screen edges and shrink on each bounce. The current implementation mocks physics and uses simple axis-aligned boundary reflections. Upgrade this to production-quality with the following enhancements while keeping the public API (page class name) intact:

1) Physics accuracy
- Replace ad-hoc reflections with a small, deterministic physics integrator.
- Keep specular reflection off walls but add a configurable coefficient of restitution and (optional) tangential friction.
- Make timestep handling robust: fixed time step with accumulator to avoid frame-time variance issues.

2) Collision handling (optional extension)
- Implement shape–shape collision detection using bounding circles or SAT for convex polygons.
- Resolve collisions with impulse-based response and support angular momentum (torque from off-center impacts).

3) Shrink behavior
- Convert shrink-on-bounce to be energy- or impulse-proportional instead of a constant factor.
- Ensure minimum visual size is clamped and remove objects when area (not just diameter) approaches zero.

4) Spawning & layout
- Prevent initial overlaps by sampling positions via Poisson disk or iterative relaxation.
- Scale initial sizes relative to the shorter screen dimension, and re-seed on orientation changes.

5) Visual polish
- Add subtle motion blur or shadow based on velocity.
- Smoothly fade-out objects as they approach removal.

6) Performance and tests
- Minimize allocations per frame (avoid Paint/Path churn).
- Add unit tests for collision response and bounce count leading to removal.

Deliver a single self-contained Dart file that can replace the existing page. Preserve public names, keep functionality working on low-end devices, and document any new knobs at the top as constants.
""";
