import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'battlefield_models.dart';
import 'battlefield_services.dart';

// BattleEngine encapsulates the simulation state and logic. It delegates
// targeting, movement, combat, and VFX to injected services for testability
// and future replacement with production systems.

class BattleEngine {
  final GameConfigProvider configProvider;
  final UnitFactory unitFactory;
  final TargetSelector targetSelector;
  final MovementController movementController;
  final CombatResolver combatResolver;
  final VfxManager vfxManager;
  final Rng rng;

  Size _battleSize = Size.zero;

  final List<UnitModel> units = [];
  TowerModel? topTower;
  TowerModel? bottomTower;

  bool get isInitialized => _battleSize != Size.zero && topTower != null && bottomTower != null;
  bool get isGameOver => (topTower?.hp ?? 1) <= 0 || (bottomTower?.hp ?? 1) <= 0;

  BattleEngine({
    required this.configProvider,
    required this.unitFactory,
    required this.targetSelector,
    required this.movementController,
    required this.combatResolver,
    required this.vfxManager,
    required this.rng,
  });

  void setBattlefieldSize(Size size) {
    _battleSize = size;
  }

  List<AttackVfx> get vfx => vfxManager.effects;

  TowerModel? get topTowerRef => topTower;
  TowerModel? get bottomTowerRef => bottomTower;

  void restart() {
    if (_battleSize == Size.zero) return;

    units.clear();
    vfxManager.effects.clear();

    // Towers
    final towerSize = math.max(64.0, _battleSize.width * 0.18);
    topTower = TowerModel(
      team: Team.top,
      pos: Offset(_battleSize.width / 2, towerSize * 0.6 + 8),
      size: towerSize,
      borderColor: configProvider.config.topTowerColor,
      maxHp: configProvider.config.towerHp,
      hp: configProvider.config.towerHp,
      artPath: MockAssetRepository().getTowerArt(Team.top),
    );

    bottomTower = TowerModel(
      team: Team.bottom,
      pos: Offset(_battleSize.width / 2, _battleSize.height - (towerSize * 0.6 + 8)),
      size: towerSize,
      borderColor: configProvider.config.bottomTowerColor,
      maxHp: configProvider.config.towerHp,
      hp: configProvider.config.towerHp,
      artPath: MockAssetRepository().getTowerArt(Team.bottom),
    );

    // Spawn units (mock army)
    final unitSize = _unitSize;
    _spawnArmy(
        team: Team.top,
        count: configProvider.config.initialUnitCountPerTeam,
        nearY: topTower!.pos.dy + towerSize * 0.5 + unitSize + 12);
    _spawnArmy(
        team: Team.bottom,
        count: configProvider.config.initialUnitCountPerTeam,
        nearY: bottomTower!.pos.dy - towerSize * 0.5 - unitSize - 12);
  }

  double get _unitSize => (_battleSize.width * 0.15).clamp(40.0, 70.0);

  void _spawnArmy({required Team team, required int count, required double nearY}) {
    final size = _unitSize;
    for (int i = 0; i < count; i++) {
      final isMelee = rng.nextBool();
      final archetypeId = isMelee ? 'melee' : 'ranged';

      // Place along width with simple spacing
      final tries = 12;
      Offset pos = Offset(rng.nextDouble() * (_battleSize.width - size) + size / 2, nearY);
      for (int t = 0; t < tries; t++) {
        final candidate = Offset(
          (rng.nextDouble() * (_battleSize.width - size)) + size / 2,
          (nearY + (rng.nextDouble() - 0.5) * size * 1.2).clamp(size, _battleSize.height - size),
        );
        if (units.where((u) => (u.pos - candidate).distance < size * 0.9).isEmpty) {
          pos = candidate;
          break;
        }
      }

      final u = unitFactory.create(
        archetypeId: archetypeId,
        team: team,
        pos: pos,
        size: size,
      );
      units.add(u);
    }
  }

  void update(double dt) {
    if (!isInitialized || dt <= 0) return;

    // Update VFX and tower hit pulse
    vfxManager.update(dt);
    topTower!.hitPulse = math.max(0, topTower!.hitPulse - dt);
    bottomTower!.hitPulse = math.max(0, bottomTower!.hitPulse - dt);

    final world =
        BattleReadOnlyWorld(size: _battleSize, units: units, topTower: topTower!, bottomTower: bottomTower!);

    for (final u in units) {
      if (!u.alive) continue;
      u.cooldownRemaining = math.max(0, u.cooldownRemaining - dt);
      if (u.attackPulse > 0) {
        u.attackPulse = math.max(0, u.attackPulse - dt);
      }

      // Acquire or validate target
      UnitModel? target = u.targetUnitId == null
          ? null
          : units.firstWhere((x) => x.id == u.targetUnitId,
              orElse: () => UnitModel(
                    id: -1,
                    team: u.team,
                    isMelee: true,
                    archetypeId: 'void',
                    artPath: '',
                    pos: u.pos,
                    size: u.size,
                    maxHp: 1,
                    attackDamage: 0,
                    moveSpeed: 0,
                    viewRadius: 0,
                    attackRange: 0,
                    attackCooldown: 1,
                  ));
      if (target == null ||
          target.id == -1 ||
          !target.alive ||
          (u.pos - target.pos).distance > u.viewRadius * 1.15) {
        target = targetSelector.findTarget(u, units, within: u.viewRadius);
        u.targetUnitId = target?.id;
      }

      // Decide movement target: enemy unit or enemy tower
      Offset desired;
      bool targetIsTower = false;
      if (target != null) {
        desired = target.pos;
      } else {
        final tower = u.team == Team.top ? bottomTower! : topTower!;
        desired = tower.pos;
        targetIsTower = true;
      }

      final toTarget = desired - u.pos;
      final dist = toTarget.distance;
      final double effectiveRange = u.attackRange +
          u.size * 0.35 +
          (targetIsTower ? math.max(topTower!.size, bottomTower!.size) * 0.25 : _unitSize * 0.2);

      if (dist > effectiveRange) {
        final next = movementController.computeNextPosition(u, desired, world, dt);
        u.pos = next;
      } else {
        // In range -> try attack
        if (u.cooldownRemaining == 0) {
          u.cooldownRemaining = u.attackCooldown;
          u.attackPulse = 0.2;
          final ctx = CombatContext(
            vfx: vfxManager,
            onTowerDamaged: (tower, dmg) {
              tower.hp = math.max(0, tower.hp - dmg);
              tower.hitPulse = 0.18;
            },
          );
          if (targetIsTower) {
            final tower = u.team == Team.top ? bottomTower! : topTower!;
            combatResolver.performAttack(u, targetTower: tower, ctx: ctx);
          } else if (target != null && target.alive) {
            combatResolver.performAttack(u, targetUnit: target, ctx: ctx);
            if (!target.alive) {
              u.targetUnitId = null;
            }
          }
        }
      }
    }

    // Remove dead units
    units.removeWhere((u) => !u.alive);
  }

  // // Expose for UI
  // TowerModel? get topTower => topTowerRef;
  // TowerModel? get bottomTower => bottomTowerRef;
}
