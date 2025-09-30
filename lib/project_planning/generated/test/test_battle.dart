import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class BattlefieldPage extends StatefulWidget {
  const BattlefieldPage({super.key});

  @override
  State<BattlefieldPage> createState() => _BattlefieldPageState();
}

class _BattlefieldPageState extends State<BattlefieldPage> with SingleTickerProviderStateMixin {
  late Ticker _ticker;
  double _accumulatedTime = 0; // seconds
  double _gameTime = 0; // seconds
  bool _gameOver = false;
  String _winnerText = '';
  Timer? _autoRestartTimer;

  final Random _rng = Random();

  // World / battlefield config (computed in layout, but keep defaults for logic)
  double fieldWidth = 360;
  double fieldHeight = 640;
  int laneCount = 5;

  // Entities
  int _nextUnitId = 1;
  final List<_Unit> _units = [];
  late _Tower _topTower;
  late _Tower _bottomTower;

  @override
  void initState() {
    super.initState();
    _initGame();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _autoRestartTimer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  void _initGame() {
    _gameOver = false;
    _winnerText = '';
    _autoRestartTimer?.cancel();
    _gameTime = 0;
    _accumulatedTime = 0;
    _nextUnitId = 1;
    _units.clear();

    // Towers will get positioned during first layout pass; initialize health now
    _topTower = _Tower(isTop: true, health: 100);
    _bottomTower = _Tower(isTop: false, health: 100);

    // Units will be spawned after first layout when we know positions
    // but we can generate their types and art now and place once we have size.
    // We'll delay to next frame where layout has happened.
    WidgetsBinding.instance.addPostFrameCallback((_) => _spawnInitialUnits());
  }

  void _spawnInitialUnits() {
    if (!mounted) return;
    // Use current field size to place units in lanes
    final positions = _computeLaneCenters(fieldWidth, laneCount);

    // Unit visuals sizing (relative to field width)
    final unitW = min(76.0, fieldWidth * 0.18);
    final unitH = unitW * 1.1;

    // Tower placement (centers)
    final towerSize = min(120.0, fieldWidth * 0.26);
    final topTowerCenter = Offset(fieldWidth / 2, towerSize / 2 + 12);
    final bottomTowerCenter = Offset(fieldWidth / 2, fieldHeight - towerSize / 2 - 12);
    _topTower
      ..pos = topTowerCenter
      ..size = towerSize;
    _bottomTower
      ..pos = bottomTowerCenter
      ..size = towerSize;

    // spawn 10 units per side, distributed across lanes (2 per lane)
    int totalPerSide = 10;
    int perLane = (totalPerSide / laneCount).ceil();

    for (int lane = 0; lane < laneCount; lane++) {
      for (int i = 0; i < perLane; i++) {
        if ((lane * perLane + i) >= totalPerSide) break;
        // Top side (goes downward)
        _createUnit(
          isTop: true,
          lane: lane,
          laneX: positions[lane],
          centerY: topTowerCenter.dy + (towerSize / 2) + 28 + i * (unitH + 6),
          unitW: unitW,
          unitH: unitH,
        );
      }
    }

    for (int lane = 0; lane < laneCount; lane++) {
      for (int i = 0; i < perLane; i++) {
        if ((lane * perLane + i) >= totalPerSide) break;
        // Bottom side (goes upward)
        _createUnit(
          isTop: false,
          lane: lane,
          laneX: positions[lane],
          centerY: bottomTowerCenter.dy - (towerSize / 2) - 28 - i * (unitH + 6),
          unitW: unitW,
          unitH: unitH,
        );
      }
    }
    setState(() {});
  }

  void _createUnit({
    required bool isTop,
    required int lane,
    required double laneX,
    required double centerY,
    required double unitW,
    required double unitH,
  }) {
    final bool isMelee = _rng.nextBool();
    final int art = _rng.nextInt(10);
    final double viewRadius = isMelee ? 220 : 280;
    final double range = isMelee ? 44 : 160;
    final double speed = isMelee ? 42 : 36; // px per second
    final double hp = isMelee ? 50 : 36;
    final double atk = isMelee ? 8 : 6;
    final double cd = isMelee ? 0.8 : 1.0; // seconds

    _units.add(
      _Unit(
        id: _nextUnitId++,
        isTop: isTop,
        lane: lane,
        type: isMelee ? UnitType.melee : UnitType.ranged,
        artIndex: art,
        pos: Offset(laneX, centerY),
        width: unitW,
        height: unitH,
        viewRadius: viewRadius,
        attackRange: range,
        speed: speed,
        health: hp,
        maxHealth: hp,
        attackPower: atk,
        attackCooldown: cd,
      ),
    );
  }

  void _onTick(Duration elapsed) {
    // Update game time with a fixed maximum dt to avoid big jumps (background -> foreground)
    final double dt = ((elapsed.inMicroseconds / 1e6) - _accumulatedTime).clamp(0.0, 1 / 15);
    _accumulatedTime = elapsed.inMicroseconds / 1e6;
    if (dt <= 0) return;

    if (_gameOver) return; // Freeze logic on game over

    _gameTime += dt;
    _stepWorld(dt);
    if (mounted) setState(() {});
  }

  void _stepWorld(double dt) {
    // Remove dead units
    _units.removeWhere((u) => u.health <= 0);

    // Check victory
    if (_topTower.health <= 0 || _bottomTower.health <= 0) {
      _triggerGameOver(_topTower.health <= 0 ? 'Bottom wins!' : 'Top wins!');
      return;
    }

    // For quick lookup by id
    final Map<int, _Unit> idMap = {for (final u in _units) u.id: u};

    // Choose targets and act per unit
    for (final u in _units) {
      if (u.health <= 0) continue;

      // Decay attack pulse
      if (u.pulse > 0) {
        u.pulse = max(0, u.pulse - dt * 3.0);
      }

      // Validate current target
      _Unit? target;
      if (u.targetUnitId != null) {
        final t = idMap[u.targetUnitId!];
        if (t != null && t.health > 0 && _isInFrontSameLane(u, t) && _distY(u, t) <= u.viewRadius) {
          target = t;
        } else {
          u.targetUnitId = null;
        }
      }

      // Acquire target if none
      target ??= _acquireTarget(u);

      // Decide whether to attack tower instead
      final _Tower enemyTower = u.isTop ? _bottomTower : _topTower;
      final double dyToTower = (enemyTower.pos.dy - u.pos.dy) * (u.isTop ? 1 : -1);
      final bool towerInFront = dyToTower > 0;
      final bool towerInRange = (dyToTower - (enemyTower.size / 2) - (u.height / 2)) <= u.attackRange;

      bool didAttack = false;

      if (target != null) {
        final double dy = _distY(u, target);
        final bool inRange = dy - (target.height / 2) - (u.height / 2) <= u.attackRange;
        if (inRange) {
          didAttack = _tryAttack(u, target);
        }

        if (!didAttack) {
          _advanceTowards(u, target.pos.dy, dt);
        }
      } else {
        // Move towards enemy tower or attack it if in range
        if (towerInFront && towerInRange) {
          _tryAttackTower(u, enemyTower);
          didAttack = true;
        }
        if (!didAttack) {
          _advanceTowards(u, enemyTower.pos.dy, dt);
        }
      }
    }
  }

  double _distY(_Unit a, _Unit b) => (b.pos.dy - a.pos.dy).abs();

  bool _isInFrontSameLane(_Unit self, _Unit enemy) {
    if (self.lane != enemy.lane) return false;
    return self.isTop ? (enemy.pos.dy > self.pos.dy) : (enemy.pos.dy < self.pos.dy);
  }

  _Unit? _acquireTarget(_Unit u) {
    _Unit? best;
    double bestDy = double.infinity;
    for (final e in _units) {
      if (e.isTop == u.isTop) continue; // opposing only
      if (!_isInFrontSameLane(u, e)) continue;
      final double dy = _distY(u, e);
      if (dy <= u.viewRadius && dy < bestDy) {
        best = e;
        bestDy = dy;
      }
    }
    if (best != null) u.targetUnitId = best.id;
    return best;
  }

  void _advanceTowards(_Unit u, double targetY, double dt) {
    final double dir = (u.isTop ? 1.0 : -1.0);
    final double desiredDelta = (targetY - u.pos.dy) * dir; // positive if in front
    if (desiredDelta <= 0) return; // already past

    final double step = u.speed * dt;
    final double move = min(step, desiredDelta);
    u.pos = Offset(u.pos.dx, u.pos.dy + move * dir);
  }

  bool _tryAttack(_Unit attacker, _Unit target) {
    if ((_gameTime - attacker.lastAttackTime) < attacker.attackCooldown) return false;
    attacker.lastAttackTime = _gameTime;
    attacker.pulse = 1.0;

    // Apply damage
    target.health -= attacker.attackPower;

    // Small knock feedback (visual only, no real physics) - mocked
    // MOCK: Visual shake/impact is approximated by pulse-based scaling.

    return true;
  }

  void _tryAttackTower(_Unit attacker, _Tower tower) {
    if ((_gameTime - attacker.lastAttackTime) < attacker.attackCooldown) return;
    attacker.lastAttackTime = _gameTime;
    attacker.pulse = 1.0;
    tower.health -= attacker.attackPower;
    if (tower.health < 0) tower.health = 0;
  }

  void _triggerGameOver(String winner) {
    if (_gameOver) return;
    _gameOver = true;
    _winnerText = winner;
    // Auto-restart after short delay
    _autoRestartTimer = Timer(const Duration(seconds: 2, milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _initGame();
      });
    });
  }

  List<double> _computeLaneCenters(double width, int lanes) {
    final List<double> xs = [];
    for (int i = 0; i < lanes; i++) {
      xs.add((i + 1) * width / (lanes + 1));
    }
    return xs;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final maxH = constraints.maxHeight;
            // Maintain a portrait-oriented central field with side backgrounds on wide screens
            final portraitAspect = 9 / 16;
            final targetFieldW = min(maxW, maxH * portraitAspect);
            fieldWidth = targetFieldW;
            fieldHeight = maxH;

            return Row(
              children: [
                if (maxW > targetFieldW) Expanded(child: _sideBackground(context, left: true)),
                SizedBox(
                  width: targetFieldW,
                  height: maxH,
                  child: _buildBattlefield(context),
                ),
                if (maxW > targetFieldW) Expanded(child: _sideBackground(context, left: false)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sideBackground(BuildContext context, {required bool left}) {
    // Decorative side panels for landscape or wide screens
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: left ? Alignment.centerRight : Alignment.centerLeft,
          end: left ? Alignment.centerLeft : Alignment.centerRight,
          colors: [
            Colors.blueGrey.shade900.withOpacity(0.7),
            Colors.black,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: left ? Alignment.bottomLeft : Alignment.topRight,
            child: Opacity(
              opacity: 0.06,
              child: Image.asset(
                'assets/prototype/test_artwork_${_rng.nextInt(10)}.jpg',
                // MOCK: loose decorative background picks a random art each rebuild
                fit: BoxFit.cover,
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: RotatedBox(
                quarterTurns: left ? 3 : 1,
                child: Text(
                  'BATTLEFIELD',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.05),
                    fontSize: 64,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 8,
                  ),
                ),
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildBattlefield(BuildContext context) {
    // Ensure towers are positioned based on current field size
    final towerSize = min(120.0, fieldWidth * 0.26);
    _topTower
      ..pos = Offset(fieldWidth / 2, towerSize / 2 + 12)
      ..size = towerSize;
    _bottomTower
      ..pos = Offset(fieldWidth / 2, fieldHeight - towerSize / 2 - 12)
      ..size = towerSize;

    return Stack(
      children: [
        _backgroundFloor(),
        // Midline
        Positioned(
          top: fieldHeight / 2,
          left: 0,
          right: 0,
          child: Opacity(
            opacity: 0.2,
            child: Container(height: 2, color: Colors.white24),
          ),
        ),
        // Lanes subtle markers
        ..._laneMarkers(),

        // Towers
        Positioned(
          left: _topTower.pos.dx - _topTower.size / 2,
          top: _topTower.pos.dy - _topTower.size / 2,
          child: _towerWidget(_topTower, borderColor: Colors.deepOrange),
        ),
        Positioned(
          left: _bottomTower.pos.dx - _bottomTower.size / 2,
          top: _bottomTower.pos.dy - _bottomTower.size / 2,
          child: _towerWidget(_bottomTower, borderColor: Colors.teal),
        ),

        // Units
        ..._units.map(_unitWidget),

        // HUD: tower health bars
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: Row(
            children: [
              Expanded(
                child: _healthBar(
                  label: 'Top Tower',
                  value: _topTower.health / 100.0,
                  color: Colors.deepOrange,
                  alignRight: false,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 8,
          left: 12,
          right: 12,
          child: Row(
            children: [
              Expanded(
                child: _healthBar(
                  label: 'Bottom Tower',
                  value: _bottomTower.health / 100.0,
                  color: Colors.teal,
                  alignRight: true,
                ),
              ),
            ],
          ),
        ),

        // Game over overlay
        if (_gameOver)
          Positioned.fill(
            child: GestureDetector(
              onTap: () {
                // Allow manual restart while waiting
                if (_gameOver) setState(_initGame);
              },
              child: Container(
                color: Colors.black.withOpacity(0.6),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _winnerText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Restarting...',
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Text(
                          'Tap to restart now',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _backgroundFloor() {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF0F172A),
              const Color(0xFF0B1223),
            ],
          ),
        ),
        child: CustomPaint(
          painter: _GridPainter(lanes: laneCount),
        ),
      ),
    );
  }

  List<Widget> _laneMarkers() {
    final xs = _computeLaneCenters(fieldWidth, laneCount);
    return [
      for (final x in xs)
        Positioned(
          top: 0,
          bottom: 0,
          left: x - 1,
          child: Opacity(
            opacity: 0.05,
            child: Container(width: 2, color: Colors.white),
          ),
        ),
    ];
  }

  Widget _towerWidget(_Tower t, {required Color borderColor}) {
    return Column(
      children: [
        Container(
          width: t.size,
          height: t.size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor, width: 4),
            boxShadow: [
              BoxShadow(color: borderColor.withOpacity(0.2), blurRadius: 10),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/prototype/tower.jpg',
                fit: BoxFit.cover,
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    t.health.toStringAsFixed(0),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _healthBar({
    required String label,
    required double value,
    required Color color,
    required bool alignRight,
  }) {
    value = value.clamp(0.0, 1.0);
    return Row(
      mainAxisAlignment: alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!alignRight)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        SizedBox(
          width: fieldWidth * 0.5,
          height: 10,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              children: [
                Container(color: Colors.white12),
                FractionallySizedBox(
                  widthFactor: value,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [color.withOpacity(0.8), color],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (alignRight)
          Padding(
            padding: const EdgeInsets.only(left: 8.0),
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
      ],
    );
  }

  Widget _unitWidget(_Unit u) {
    final teamColor = u.isTop ? Colors.deepOrange : Colors.teal;
    final scale = 1.0 + 0.18 * Curves.easeOut.transform(u.pulse.clamp(0, 1));
    return Positioned(
      left: u.pos.dx - u.width / 2,
      top: u.pos.dy - u.height / 2,
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: u.width,
              height: u.height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: teamColor, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: teamColor.withOpacity(u.pulse * 0.5),
                    blurRadius: 24,
                    spreadRadius: 1,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/prototype/test_artwork_${u.artIndex}.jpg',
                    fit: BoxFit.cover,
                  ),
                  // Type badge (mocked simple iconography)
                  Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            u.type == UnitType.melee ? Icons.gavel : Icons.bolt,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            u.type == UnitType.melee ? 'M' : 'R',
                            style: const TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Health value overlay
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        max(0, u.health).toStringAsFixed(0),
                        style:
                            const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // Small health bar
            SizedBox(
              width: u.width,
              height: 6,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(
                  children: [
                    Container(color: Colors.white12),
                    FractionallySizedBox(
                      widthFactor: (u.health / u.maxHealth).clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [teamColor.withOpacity(0.8), teamColor],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// DATA MODELS

enum UnitType { melee, ranged }

class _Unit {
  final int id;
  final bool isTop; // true: starts at top and moves down
  final int lane; // 0..laneCount-1
  final UnitType type;

  final int artIndex; // 0..9

  Offset pos; // center position in field coordinates
  final double width;
  final double height;

  final double viewRadius; // detection radius (y distance within same lane)
  final double attackRange; // y-distance for attack (accounting for sizes at runtime)
  final double speed; // px/sec along lane

  double health;
  final double maxHealth;
  final double attackPower;
  final double attackCooldown;

  int? targetUnitId;

  double lastAttackTime = -9999; // seconds since start

  // Visual pulse for attack feedback (0..1)
  double pulse = 0;

  _Unit({
    required this.id,
    required this.isTop,
    required this.lane,
    required this.type,
    required this.artIndex,
    required this.pos,
    required this.width,
    required this.height,
    required this.viewRadius,
    required this.attackRange,
    required this.speed,
    required this.health,
    required this.maxHealth,
    required this.attackPower,
    required this.attackCooldown,
  });
}

class _Tower {
  final bool isTop;
  double health;
  late Offset pos;
  late double size;

  _Tower({required this.isTop, required this.health});
}

// Decorative painter for subtle grid and glow
class _GridPainter extends CustomPainter {
  final int lanes;
  _GridPainter({required this.lanes});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF1E293B).withOpacity(0.3), Colors.transparent],
        stops: const [0.0, 1.0],
      ).createShader(
          Rect.fromCircle(center: Offset(size.width / 2, size.height / 2), radius: size.shortestSide));
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Horizontal guide lines
    final hPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1;

    for (int i = 1; i < 12; i++) {
      final y = size.height * i / 12;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), hPaint);
    }

    // Subtle vignette
    final vignette = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.black.withOpacity(0.35),
          Colors.transparent,
          Colors.transparent,
          Colors.black.withOpacity(0.35)
        ],
        stops: const [0.0, 0.06, 0.94, 1.0],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}

/*
INSTRUCTION PROMPT FOR ANOTHER AI TO IMPLEMENT MISSING/ADVANCED FUNCTIONALITY

Context:
This is a single-file Flutter prototype of a 2D portrait-oriented RTS battlefield with card-like units. It mocks movement, targeting, and combat loops for 20 units (10 per side) and two towers. Visuals use static images. Game loop runs via Ticker. No back-end, no audio, no advanced pathfinding/physics.

Your tasks (replace mocks with production-ready systems while keeping API-compatible behavior):

1) Animation System
- Replace the simple pulse-based attack feedback with a proper animation system: per-unit animated sprites, directional attack, hit effects, muzzle flashes for ranged, trails/projectiles with travel time and impact.
- Create a tween/sequence-driven animation timeline per action (move, attack, hit, death) with cancellable states and blending.

2) Targeting, Pathfinding, and Collision
- Implement lane-aware formation and local avoidance to reduce unit overlap. Units should respect personal space, queue behind allies, and try to overtake within lane bounds when possible.
- Add A* or flow-field pathfinding hooks for obstacles and variable lane widths. Keep current lane model as a fallback.
- Include line-of-sight checks and optional fog-of-war integration. View radius should account for obstacles.

3) Combat Model
- Support damage types, armor, crits, and status effects (stun, slow, burn, shield). Introduce projectile speeds and on-hit callbacks with prediction for moving targets.
- Implement server-authoritative tick with reconciliation hooks. Keep local prediction to maintain responsiveness.

4) Networking Hooks (MOCKED currently)
- Define interfaces for joining a match, syncing state, and authoritative commands (spawn, move, cast, concede).
- Add deterministic lockstep option with seed sync. Provide rollback facilities when mismatch detected.

5) Content Pipeline
- Replace placeholder assets with a data-driven unit catalog (JSON/remote): art, stats, behaviors, and abilities. Hot-reload content where possible.
- Integrate sprite atlas/texture packing for performance. Add device-class-driven LODs.

6) UX/UI Enhancements
- Add pinch-zoom/pan of the battlefield, contextual tooltips, and ability cards with cooldowns and costs.
- Provide accessibility (color-blind palettes, scalable UI) and haptics/audio feedback.

7) Performance & Tech
- Migrate to a fixed-step simulation with interpolation renderer (e.g., 30 Hz sim, 60 Hz render).
- Pool objects for projectiles/effects. Implement frame pacing, and profile on mid/low phones.

Constraints:
- Keep this as a single Page (single Dart file) surface API but you may internally refactor via classes/mixins.
- Preserve existing visual layout contract: central portrait battlefield with side backgrounds for landscape.
- Adhere to Flutter best practices; ensure smooth 60 FPS where possible.
*/
