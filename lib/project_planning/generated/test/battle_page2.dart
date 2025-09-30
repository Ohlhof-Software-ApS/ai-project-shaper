import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class BattlefieldDemoPage extends StatefulWidget {
  const BattlefieldDemoPage({super.key});

  @override
  State<BattlefieldDemoPage> createState() => _BattlefieldDemoPageState();
}

class _BattlefieldDemoPageState extends State<BattlefieldDemoPage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _lastTickSeconds = 0;

  final Random _rng = Random();

  // Scene state
  final List<_Unit> _units = [];
  final List<_AttackVfx> _vfx = [];
  late _Tower _topTower;
  late _Tower _bottomTower;

  // Layout state
  Size _battleSize = Size.zero; // Logical battlefield size (portrait area)
  double _bfLeft = 0; // Horizontal offset when letterboxing
  bool _sceneInitialized = false;
  bool _pendingRestart = false;

  // UI controls
  bool _paused = false;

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

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    double dt = 0;
    if (_lastTickSeconds == 0) {
      _lastTickSeconds = now;
    } else {
      dt = (now - _lastTickSeconds).clamp(0, 0.05);
      _lastTickSeconds = now;
    }

    if (!_paused && _sceneInitialized) {
      _update(dt);
      setState(() {});
    }
  }

  void _ensureScene(Size screenSize) {
    final isLandscape = screenSize.width > screenSize.height;
    double battlefieldWidth = isLandscape
        ? screenSize.height * 9 / 16 // keep portrait aspect in landscape
        : screenSize.width;
    battlefieldWidth = min(battlefieldWidth, screenSize.width);
    final battlefieldHeight = screenSize.height;
    final left = (screenSize.width - battlefieldWidth) / 2;

    final newSize = Size(battlefieldWidth, battlefieldHeight);
    final changed = newSize != _battleSize || left != _bfLeft;
    _bfLeft = left;
    _battleSize = newSize;

    if (!_sceneInitialized || changed) {
      // Initialize or reinitialize scene after first layout or size change.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _restartGame();
      });
    }
  }

  void _restartGame() {
    _pendingRestart = false;
    _sceneInitialized = true;

    _units.clear();
    _vfx.clear();

    // Towers
    final towerSize = max(64.0, _battleSize.width * 0.18);
    _topTower = _Tower(
      team: Team.top,
      pos: Offset(_battleSize.width / 2, towerSize * 0.6 + 8),
      size: towerSize,
      borderColor: Colors.deepOrange,
    );
    _bottomTower = _Tower(
      team: Team.bottom,
      pos: Offset(_battleSize.width / 2, _battleSize.height - (towerSize * 0.6 + 8)),
      size: towerSize,
      borderColor: Colors.teal,
    );

    // Spawn units
    final unitSize = _unitSize;
    _spawnArmy(team: Team.top, count: 10, nearY: _topTower.pos.dy + towerSize * 0.5 + unitSize + 12);
    _spawnArmy(team: Team.bottom, count: 10, nearY: _bottomTower.pos.dy - towerSize * 0.5 - unitSize - 12);

    setState(() {});
  }

  double get _unitSize => (_battleSize.width * 0.15).clamp(40.0, 70.0);

  void _spawnArmy({required Team team, required int count, required double nearY}) {
    final size = _unitSize;
    for (int i = 0; i < count; i++) {
      final isMelee = _rng.nextBool();
      final artIndex = _rng.nextInt(10);
      final path = 'assets/prototype/test_artwork_${artIndex}.jpg';

      // Place along width with simple spacing
      final tries = 12;
      Offset pos = Offset(_rng.nextDouble() * (_battleSize.width - size) + size / 2, nearY);
      for (int t = 0; t < tries; t++) {
        final candidate = Offset(
          (_rng.nextDouble() * (_battleSize.width - size)) + size / 2,
          (nearY + (_rng.nextDouble() - 0.5) * size * 1.2).clamp(size, _battleSize.height - size),
        );
        if (_units.where((u) => (u.pos - candidate).distance < size * 0.9).isEmpty) {
          pos = candidate;
          break;
        }
      }

      final u = _Unit(
        id: _rng.nextInt(1 << 30),
        team: team,
        isMelee: isMelee,
        artPath: path,
        pos: pos,
        size: size,
        maxHp: isMelee ? 60 : 45,
        attackDamage: isMelee ? 10 : 8,
        moveSpeed: isMelee ? 65 : 50, // px/sec
        viewRadius: isMelee ? 120 : 180,
        attackRange: isMelee ? 28 : 120,
        attackCooldown: isMelee ? 0.9 : 1.4,
      );
      _units.add(u);
    }
  }

  void _update(double dt) {
    if (dt <= 0) return;

    // Update VFX
    for (final fx in _vfx) {
      fx.time += dt;
    }
    _vfx.removeWhere((fx) => fx.time >= fx.duration);

    // Units: target acquisition, movement, attacks
    for (final u in _units) {
      if (!u.alive) continue;
      u.cooldownRemaining = max(0, u.cooldownRemaining - dt);
      if (u.attackPulse > 0) {
        u.attackPulse = max(0, u.attackPulse - dt);
      }

      // Acquire or validate target
      _Unit? target = u.targetUnit;
      if (target == null || !target.alive || (u.pos - target.pos).distance > u.viewRadius * 1.15) {
        target = _findNearestEnemy(u, within: u.viewRadius);
        u.targetUnit = target;
      }

      // Decide movement target: enemy unit or enemy tower
      Offset desired;
      bool targetIsTower = false;
      if (target != null) {
        desired = target.pos;
      } else {
        final tower = u.team == Team.top ? _bottomTower : _topTower;
        desired = tower.pos;
        targetIsTower = true;
      }

      final toTarget = desired - u.pos;
      final dist = toTarget.distance;
      final dir = dist > 0 ? toTarget / dist : Offset.zero;

      final double effectiveRange = u.attackRange +
          u.size * 0.35 +
          (targetIsTower ? max(_topTower.size, _bottomTower.size) * 0.25 : _unitSize * 0.2);

      // Simple separation to reduce overlap (MOCK: lightweight avoidance instead of physics)
      Offset separation = Offset.zero; // MOCK
      for (final other in _units) {
        if (identical(u, other) || !other.alive) continue;
        final d = u.pos - other.pos;
        final dd = d.distance;
        if (dd > 0 && dd < u.size * 0.9) {
          separation += d / dd * (u.size * 0.9 - dd) * 0.6;
        }
      }

      // Movement when out of range
      if (dist > effectiveRange) {
        final move = (dir * u.moveSpeed * dt) + separation * 0.5;
        final next = u.pos + move;
        u.pos = _clampToBattlefield(next, pad: u.size * 0.5);
      } else {
        // In range -> try attack
        if (u.cooldownRemaining == 0) {
          u.cooldownRemaining = u.attackCooldown;
          u.attackPulse = 0.2; // small pulse

          if (targetIsTower) {
            final tower = u.team == Team.top ? _bottomTower : _topTower;
            _applyDamageToTower(tower, u.attackDamage);
            // VFX for tower hit
            _vfx.add(_AttackVfx(
              from: u.pos,
              to: tower.pos,
              color: u.team == Team.top ? Colors.deepOrangeAccent : Colors.tealAccent,
              duration: u.isMelee ? 0.12 : 0.2,
            )); // MOCK: instant hit instead of real projectile
          } else if (u.targetUnit != null && u.targetUnit!.alive) {
            final enemy = u.targetUnit!;
            enemy.hp -= u.attackDamage;
            if (!enemy.alive) {
              // Clear target when enemy dies
              u.targetUnit = null;
            }
            _vfx.add(_AttackVfx(
              from: u.pos,
              to: enemy.pos,
              color: u.team == Team.top ? Colors.deepOrangeAccent : Colors.tealAccent,
              duration: u.isMelee ? 0.12 : 0.2,
            )); // MOCK: instant hit instead of projectile
          }
        }
      }
    }

    // Remove dead units
    _units.removeWhere((u) => !u.alive);

    // Towers check
    if (_topTower.hp <= 0 || _bottomTower.hp <= 0) {
      if (!_pendingRestart) {
        _pendingRestart = true;
        // Restart after a short delay
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) _restartGame();
        });
      }
    }
  }

  _Unit? _findNearestEnemy(_Unit self, {required double within}) {
    _Unit? best;
    double bestDist = within;
    for (final u in _units) {
      if (!u.alive) continue;
      if (u.team == self.team) continue;
      final d = (u.pos - self.pos).distance;
      if (d < bestDist) {
        bestDist = d;
        best = u;
      }
    }
    return best;
  }

  Offset _clampToBattlefield(Offset p, {double pad = 0}) {
    return Offset(
      p.dx.clamp(pad, _battleSize.width - pad),
      p.dy.clamp(pad, _battleSize.height - pad),
    );
  }

  void _applyDamageToTower(_Tower tower, double dmg) {
    tower.hp = max(0, tower.hp - dmg);
    tower.hitPulse = 0.18;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenSize = Size(constraints.maxWidth, constraints.maxHeight);
        _ensureScene(screenSize);

        final extraSide = max(0.0, (screenSize.width - _battleSize.width) / 2);

        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              // Side backgrounds for landscape letterboxing
              if (extraSide > 0) ...[
                Positioned.fill(
                  child: Row(
                    children: [
                      Expanded(child: _sideBackground()),
                      SizedBox(width: _battleSize.width),
                      Expanded(child: _sideBackground()),
                    ],
                  ),
                ),
              ],

              // Center battlefield area
              Positioned(
                left: _bfLeft,
                top: 0,
                width: _battleSize.width,
                height: _battleSize.height,
                child: RepaintBoundary(
                  child: Stack(
                    children: [
                      _battlefieldBackground(),

                      // Towers
                      _towerWidget(_topTower, alignTop: true),
                      _towerWidget(_bottomTower, alignTop: false),

                      // Attack VFX overlay
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _VfxPainter(_vfx),
                          ),
                        ),
                      ),

                      // Units
                      ..._units.map(_unitWidget),

                      // Top HUD (pause/restart, status)
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Row(
                          children: [
                            _hudButton(
                              icon: _paused ? Icons.play_arrow : Icons.pause,
                              onTap: () => setState(() => _paused = !_paused),
                              tooltip: _paused ? 'Resume' : 'Pause',
                            ),
                            const SizedBox(width: 8),
                            _hudButton(
                              icon: Icons.refresh,
                              onTap: _restartGame,
                              tooltip: 'Restart',
                            ),
                            const Spacer(),
                            _statusChip(
                                '${_units.where((u) => u.team == Team.top).length} vs ${_units.where((u) => u.team == Team.bottom).length}')
                          ],
                        ),
                      ),

                      // Win/Lose banner
                      if (_topTower.hp <= 0 || _bottomTower.hp <= 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: false,
                            child: Container(
                              color: Colors.black.withOpacity(0.4),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _topTower.hp <= 0 ? 'Bottom Wins!' : 'Top Wins!',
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
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Developer helper: open prompt for implementing missing features
              Positioned(
                right: 8,
                bottom: 8,
                child: _hudButton(
                  icon: Icons.info_outline,
                  tooltip: 'Implementation prompt',
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.grey[900],
                      builder: (ctx) => DraggableScrollableSheet(
                        expand: false,
                        initialChildSize: 0.6,
                        maxChildSize: 0.95,
                        minChildSize: 0.4,
                        builder: (ctx, controller) => Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: SingleChildScrollView(
                            controller: controller,
                            child: Text(
                              _implementationPrompt,
                              style: const TextStyle(color: Colors.white70, height: 1.25),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _battlefieldBackground() {
    return Positioned.fill(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0B0E13), Color(0xFF111822)],
          ),
        ),
        child: CustomPaint(
          painter: _GridPainter(),
        ),
      ),
    );
  }

  Widget _sideBackground() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.blueGrey.shade900,
            Colors.blueGrey.shade800,
          ],
        ),
      ),
      child: Opacity(
        opacity: 0.07,
        child: CustomPaint(painter: _SidePatternPainter()),
      ),
    );
  }

  Widget _towerWidget(_Tower tower, {required bool alignTop}) {
    final hpPct = tower.hp / tower.maxHp;
    final color = tower.borderColor;
    return Positioned(
      left: tower.pos.dx - tower.size / 2,
      top: alignTop ? tower.pos.dy - tower.size / 2 : null,
      bottom: alignTop ? null : (_battleSize.height - tower.pos.dy) - tower.size / 2,
      width: tower.size,
      height: tower.size + 26,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Health bar
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            height: 6,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white12),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: hpPct.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          // Tower image
          AnimatedScale(
            duration: const Duration(milliseconds: 120),
            scale: tower.hitPulse > 0 ? 1.05 : 1.0,
            child: Container(
              width: tower.size,
              height: tower.size,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: color.withOpacity(0.25),
                    blurRadius: 8,
                    spreadRadius: 1,
                  )
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/prototype/tower.jpg',
                      fit: BoxFit.cover,
                    ),
                    if (tower.hitPulse > 0)
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: 0.5,
                        child: Container(color: color.withOpacity(0.2)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${tower.hp.toInt()} / ${tower.maxHp.toInt()}',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _unitWidget(_Unit u) {
    final left = u.pos.dx - u.size / 2;
    final top = u.pos.dy - u.size / 2;
    final teamColor = u.team == Team.top ? Colors.deepOrange : Colors.teal;

    return Positioned(
      left: left,
      top: top,
      width: u.size,
      height: u.size,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 100),
        scale: u.attackPulse > 0 ? 1.15 : 1.0,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: teamColor, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: teamColor.withOpacity(0.25),
                    blurRadius: 8,
                    spreadRadius: 1,
                  )
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(u.artPath, fit: BoxFit.cover), // MOCK: using generic artwork assets
                    // cooldown overlay
                    if (u.cooldownRemaining > 0)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withOpacity(0.15),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // HP bar
            Positioned(
              left: 4,
              right: 4,
              bottom: -6,
              child: Column(
                children: [
                  Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: (u.hp / u.maxHp).clamp(0.0, 1.0),
                        child: Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: u.team == Team.top ? Colors.deepOrangeAccent : Colors.tealAccent,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${u.hp.toInt()}',
                    style: const TextStyle(color: Colors.white70, fontSize: 10),
                  )
                ],
              ),
            ),
            // Range/melee tag
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  u.isMelee ? 'M' : 'R',
                  style: const TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hudButton({required IconData icon, required VoidCallback onTap, String? tooltip}) {
    final btn = InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip, child: btn);
  }

  Widget _statusChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white70)),
    );
  }
}

class _GridPainter extends CustomPainter {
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

class _SidePatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white;
    final rnd = Random(42);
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

class _VfxPainter extends CustomPainter {
  final List<_AttackVfx> vfx;
  _VfxPainter(this.vfx);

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
        ..strokeWidth = lerpDouble(4, 1, t)!;

      // Slight bend for ranged to suggest projectile trail (MOCK)
      final path = Path();
      final mid =
          Offset.lerp(fx.from, fx.to, 0.5)! + Offset(0, (fx.from.dy < fx.to.dy ? 1 : -1) * 12 * (1 - t));
      path.moveTo(fx.from.dx, fx.from.dy);
      path.quadraticBezierTo(mid.dx, mid.dy, fx.to.dx, fx.to.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VfxPainter oldDelegate) => true;
}

class _AttackVfx {
  Offset from;
  Offset to;
  Color color;
  double time;
  double duration;
  _AttackVfx(
      {required this.from, required this.to, required this.color, this.time = 0, this.duration = 0.18});
}

enum Team { top, bottom }

class _Unit {
  final int id;
  final Team team;
  final bool isMelee;
  final String artPath;
  Offset pos;
  final double size;
  final double maxHp;
  double hp;
  final double attackDamage;
  final double moveSpeed;
  final double viewRadius;
  final double attackRange;
  final double attackCooldown;

  double cooldownRemaining = 0;
  double attackPulse = 0;
  _Unit? targetUnit;

  _Unit({
    required this.id,
    required this.team,
    required this.isMelee,
    required this.artPath,
    required this.pos,
    required this.size,
    required this.maxHp,
    required this.attackDamage,
    required this.moveSpeed,
    required this.viewRadius,
    required this.attackRange,
    required this.attackCooldown,
  }) : hp = maxHp;

  bool get alive => hp > 0;
}

class _Tower {
  final Team team;
  Offset pos;
  final double size;
  final Color borderColor;
  final double maxHp = 100;
  double hp = 100;
  double hitPulse = 0;

  _Tower({required this.team, required this.pos, required this.size, required this.borderColor});
}

// MOCK: Ticks for tower pulse fade (driven by outer ticker via setState)
extension on _Tower {
  void tick(double dt) {
    hitPulse = max(0, hitPulse - dt);
  }
}

// Utility: linear interpolation helper
double? lerpDouble(num a, num b, double t) {
  return (a + (b - a) * t).toDouble();
}

// Instruction prompt for another AI to implement the missing functionality (shown via info button)
const String _implementationPrompt =
    'You are taking over to evolve this prototype battlefield into a production-ready RTS/card battler scene.\n\n'
    'Scope and replacements:\n'
    '- Replace MOCK movement/avoidance with proper flocking/pathfinding. Implement obstacle-aware navigation, lane reservations, and formation logic.\n'
    '- Replace instant-hit ranged attacks with real projectiles (pooled), including travel time, accuracy, and on-hit effects (damage, slow, splash).\n'
    '- Add proper collision volumes and separation so units cannot overlap. Include simple push/resolve and navigation grid.\n'
    '- Implement per-unit finite state machine (Idle, Seek, Chase, Attack, Flee, Die) with transitions and timers.\n'
    '- Introduce unit archetypes and balance data from JSON (melee, ranged, tank, support), with stats, attack types, and abilities.\n'
    '- Integrate a card-hand UI to spawn units and abilities on the battlefield (drag to lanes, cost system, cooldowns).\n'
    '- Add targeting priorities (closest to tower, lowest HP, threat level) configurable per unit type.\n'
    '- Implement tower AI (e.g., periodic attacks, auras) and defeat/victory flow with UI.\n'
    '- Network-ready simulation: deterministic tick with input buffering; add a sim clock and rollback hooks.\n'
    '- Visual polish: hit flashes, damage numbers, death animations, spawn FX, trails, screen shake on tower hits, shaders for range indicators.\n'
    '- Audio: SFX for attacks/hits/deaths, ambient loop, and simple mixer with categories.\n'
    '- Performance: object pooling, render layers, culling, and selective repaint. Ensure <2ms/frame on mid devices.\n\n'
    'Key integration points in this file:\n'
    '- _update(dt): replace targeting/movement/attack logic with your FSM and pathfinding.\n'
    '- _VfxPainter/_AttackVfx: replace with projectile system and impact FX manager.\n'
    '- _spawnArmy(): swap to card-driven spawns and configurable unit factories.\n'
    '- _Unit model: extend with armor, speed multipliers, effects, status ailments, and animation states.\n'
    '- Replace letterbox side background with world-space or blurred battlefield extension.\n\n'
    'Constraints:\n'
    '- Keep this as a single Page for now. Avoid new packages unless justified. Design APIs so it can be extracted into modules later.\n\n'
    'Deliverables:\n'
    '- Updated page with production-ready simulation loop, projectile system, and expanded UI.\n'
    '- A minimal interface for external systems (cards, networking) with mocks and TODOs.\n\n'
    'Testing:\n'
    '- Provide a debug overlay toggling hitboxes, path grid, and unit states.\n'
    '- Add seeded RNG for reproducibility and goldens for critical UI components.';
