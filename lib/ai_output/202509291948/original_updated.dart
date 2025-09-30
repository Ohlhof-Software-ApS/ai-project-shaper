import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// Externalized engine, models, services, renderers
import 'battlefield_engine.dart';
import 'battlefield_models.dart';
import 'battlefield_services.dart';
import 'battlefield_render.dart';

class BattlefieldDemoPage extends StatefulWidget {
  const BattlefieldDemoPage({super.key});

  @override
  State<BattlefieldDemoPage> createState() => _BattlefieldDemoPageState();
}

class _BattlefieldDemoPageState extends State<BattlefieldDemoPage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _lastTickSeconds = 0;

  // Engine and services
  late final BattleEngine _engine;
  late final Rng _rng;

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
    // Seeded RNG via config to allow determinism, can be changed per session
    final config = InMemoryGameConfigProvider(
      GameConfig(
        rngSeed: DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
        initialUnitCountPerTeam: 100,
        towerHp: 100,
        topTowerColor: Colors.deepOrange,
        bottomTowerColor: Colors.teal,
        archetypes: [
          UnitArchetype(
            id: 'melee',
            isMelee: true,
            stats: UnitStats(
              maxHp: 60,
              attackDamage: 10,
              moveSpeed: 65,
              viewRadius: 120,
              attackRange: 28,
              attackCooldown: 0.9,
            ),
          ),
          UnitArchetype(
            id: 'ranged',
            isMelee: false,
            stats: UnitStats(
              maxHp: 45,
              attackDamage: 8,
              moveSpeed: 50,
              viewRadius: 180,
              attackRange: 120,
              attackCooldown: 1.4,
            ),
          ),
        ],
      ),
    );

    _rng = SeededRng(seed: config.config.rngSeed);

    _engine = BattleEngine(
      configProvider: config,
      unitFactory: DefaultUnitFactory(
        assets: MockAssetRepository(),
        rng: _rng,
      ),
      targetSelector: NearestTargetSelector(),
      movementController: SimpleSeparationMovement(),
      combatResolver: SimpleCombatResolver(),
      vfxManager: SimpleVfxManager(),
      rng: _rng,
    );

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
      _engine.update(dt);
      setState(() {});

      // Restart flow if game over
      if (_engine.isGameOver && !_pendingRestart) {
        _pendingRestart = true;
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            _engine.restart();
            setState(() {
              _pendingRestart = false;
            });
          }
        });
      }
    }
  }

  void _ensureScene(Size screenSize) {
    final isLandscape = screenSize.width > screenSize.height;
    double battlefieldWidth = isLandscape
        ? screenSize.height * 9 / 16 // keep portrait aspect in landscape
        : screenSize.width;
    battlefieldWidth = math.min(battlefieldWidth, screenSize.width);
    final battlefieldHeight = screenSize.height;
    final left = (screenSize.width - battlefieldWidth) / 2;

    final newSize = Size(battlefieldWidth, battlefieldHeight);
    final changed = newSize != _battleSize || left != _bfLeft;
    _bfLeft = left;
    _battleSize = newSize;

    if (!_sceneInitialized || changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initializeOrRestart();
      });
    }
  }

  void _initializeOrRestart() {
    _sceneInitialized = true;
    _engine.setBattlefieldSize(_battleSize);
    _engine.restart();
    _pendingRestart = false;
    setState(() {});
  }

  double get _unitSize => (_battleSize.width * 0.15).clamp(40.0, 70.0);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenSize = Size(constraints.maxWidth, constraints.maxHeight);
        _ensureScene(screenSize);

        final extraSide = math.max(0.0, (screenSize.width - _battleSize.width) / 2);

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
                      if (_engine.topTower != null) _towerWidget(_engine.topTower!, alignTop: true),
                      if (_engine.bottomTower != null) _towerWidget(_engine.bottomTower!, alignTop: false),

                      // Attack VFX overlay
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: VfxPainter(_engine.vfx),
                          ),
                        ),
                      ),

                      // Units
                      ..._engine.units.map(_unitWidget),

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
                              onTap: _initializeOrRestart,
                              tooltip: 'Restart',
                            ),
                            const Spacer(),
                            _statusChip(
                                '${_engine.units.where((u) => u.team == Team.top).length} vs ${_engine.units.where((u) => u.team == Team.bottom).length}')
                          ],
                        ),
                      ),

                      // Win/Lose banner
                      if (_engine.isGameOver)
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: false,
                            child: Container(
                              color: Colors.black.withOpacity(0.4),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Text(
                                    'Match Over',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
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
                            child: const Text(
                              _implementationPrompt,
                              style: TextStyle(color: Colors.white70, height: 1.25),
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
          painter: GridPainter(),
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
        child: CustomPaint(painter: SidePatternPainter()),
      ),
    );
  }

  Widget _towerWidget(TowerModel tower, {required bool alignTop}) {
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
                      tower.artPath,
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

  Widget _unitWidget(UnitModel u) {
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
                    Image.asset(u.artPath, fit: BoxFit.cover),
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
    '- Engine.update(dt): replace targeting/movement/attack logic with your FSM and pathfinding.\n'
    '- VfxPainter/AttackVfx: replace with projectile system and impact FX manager.\n'
    '- UnitFactory.spawn(): swap to card-driven spawns and configurable unit factories.\n'
    '- Unit model: extend with armor, speed multipliers, effects, status ailments, and animation states.\n'
    '- Replace letterbox side background with world-space or blurred battlefield extension.\n\n'
    'Constraints:\n'
    '- Keep this as a single Page for now. Avoid new packages unless justified. Design APIs so it can be extracted into modules later.\n\n'
    'Deliverables:\n'
    '- Updated page with production-ready simulation loop, projectile system, and expanded UI.\n'
    '- A minimal interface for external systems (cards, networking) with mocks and TODOs.\n\n'
    'Testing:\n'
    '- Provide a debug overlay toggling hitboxes, path grid, and unit states.\n'
    '- Add seeded RNG for reproducibility and goldens for critical UI components.';
