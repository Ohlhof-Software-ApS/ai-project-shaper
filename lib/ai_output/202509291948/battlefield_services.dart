import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'battlefield_models.dart';

// Interfaces and mocked services that the engine depends on. These can be
// swapped out for production implementations later.

abstract class Rng {
  int nextInt(int max);
  double nextDouble();
  bool nextBool();
}

class SeededRng implements Rng {
  final math.Random _rng;
  SeededRng({required int seed}) : _rng = math.Random(seed);
  @override
  int nextInt(int max) => _rng.nextInt(max);
  @override
  double nextDouble() => _rng.nextDouble();
  @override
  bool nextBool() => _rng.nextBool();
}

class GameConfig {
  final int rngSeed;
  final int initialUnitCountPerTeam;
  final double towerHp;
  final Color topTowerColor;
  final Color bottomTowerColor;
  final List<UnitArchetype> archetypes;
  const GameConfig({
    required this.rngSeed,
    required this.initialUnitCountPerTeam,
    required this.towerHp,
    required this.topTowerColor,
    required this.bottomTowerColor,
    required this.archetypes,
  });
}

abstract class GameConfigProvider {
  GameConfig get config;
  UnitArchetype getArchetypeById(String id);
}

class InMemoryGameConfigProvider implements GameConfigProvider {
  final GameConfig _config;
  const InMemoryGameConfigProvider(this._config);
  @override
  GameConfig get config => _config;
  @override
  UnitArchetype getArchetypeById(String id) =>
      _config.archetypes.firstWhere((a) => a.id == id, orElse: () => _config.archetypes.first);
}

abstract class AssetRepository {
  String getTowerArt(Team team);
  String getUnitArt(String archetypeId, Rng rng);
}

class MockAssetRepository implements AssetRepository {
  @override
  String getTowerArt(Team team) => 'assets/prototype/tower.jpg';
  @override
  String getUnitArt(String archetypeId, Rng rng) {
    final artIndex = rng.nextInt(10);
    return 'assets/prototype/test_artwork_${artIndex}.jpg';
  }
}

abstract class UnitFactory {
  UnitModel create({
    required String archetypeId,
    required Team team,
    required Offset pos,
    required double size,
  });
}

class DefaultUnitFactory implements UnitFactory {
  final AssetRepository assets;
  final Rng rng;
  DefaultUnitFactory({required this.assets, required this.rng});

  @override
  UnitModel create({required String archetypeId, required Team team, required Offset pos, required double size}) {
    // Resolve archetype via external config? For now archetypeId conveys melee/ranged intent
    final isMelee = archetypeId == 'melee';
    // Mock stats tuned in GameConfig (consumers should pass correct archetype via engine)
    final stats = isMelee
        ? const UnitStats(
            maxHp: 60,
            attackDamage: 10,
            moveSpeed: 65,
            viewRadius: 120,
            attackRange: 28,
            attackCooldown: 0.9,
          )
        : const UnitStats(
            maxHp: 45,
            attackDamage: 8,
            moveSpeed: 50,
            viewRadius: 180,
            attackRange: 120,
            attackCooldown: 1.4,
          );

    return UnitModel(
      id: rng.nextInt(1 << 30),
      team: team,
      isMelee: isMelee,
      archetypeId: archetypeId,
      artPath: assets.getUnitArt(archetypeId, rng),
      pos: pos,
      size: size,
      maxHp: stats.maxHp,
      attackDamage: stats.attackDamage,
      moveSpeed: stats.moveSpeed,
      viewRadius: stats.viewRadius,
      attackRange: stats.attackRange,
      attackCooldown: stats.attackCooldown,
    );
  }
}

abstract class TargetSelector {
  UnitModel? findTarget(UnitModel self, Iterable<UnitModel> candidates, {required double within});
}

class NearestTargetSelector implements TargetSelector {
  @override
  UnitModel? findTarget(UnitModel self, Iterable<UnitModel> candidates, {required double within}) {
    UnitModel? best;
    double bestDist = within;
    for (final u in candidates) {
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
}

abstract class MovementController {
  Offset computeNextPosition(UnitModel u, Offset desired, BattleReadOnlyWorld world, double dt);
}

class SimpleSeparationMovement implements MovementController {
  @override
  Offset computeNextPosition(UnitModel u, Offset desired, BattleReadOnlyWorld world, double dt) {
    final toTarget = desired - u.pos;
    final dist = toTarget.distance;
    final dir = dist > 0 ? toTarget / dist : Offset.zero;

    // Lightweight separation
    Offset separation = Offset.zero;
    for (final other in world.units) {
      if (identical(u, other) || !other.alive) continue;
      final d = u.pos - other.pos;
      final dd = d.distance;
      if (dd > 0 && dd < u.size * 0.9) {
        separation += d / dd * (u.size * 0.9 - dd) * 0.6;
      }
    }

    final move = (dir * u.moveSpeed * dt) + separation * 0.5;
    var next = u.pos + move;

    final pad = u.size * 0.5;
    next = Offset(
      next.dx.clamp(pad, world.size.width - pad),
      next.dy.clamp(pad, world.size.height - pad),
    );
    return next;
  }
}

class CombatContext {
  final VfxManager vfx;
  final void Function(TowerModel tower, double dmg) onTowerDamaged;
  CombatContext({required this.vfx, required this.onTowerDamaged});
}

abstract class CombatResolver {
  void performAttack(UnitModel attacker, {UnitModel? targetUnit, TowerModel? targetTower, required CombatContext ctx});
}

class SimpleCombatResolver implements CombatResolver {
  @override
  void performAttack(UnitModel attacker, {UnitModel? targetUnit, TowerModel? targetTower, required CombatContext ctx}) {
    if (targetTower != null) {
      ctx.onTowerDamaged(targetTower, attacker.attackDamage);
      ctx.vfx.add(AttackVfx(
        from: attacker.pos,
        to: targetTower.pos,
        color: attacker.team == Team.top ? Colors.deepOrangeAccent : Colors.tealAccent,
        duration: attacker.isMelee ? 0.12 : 0.2,
      ));
      return;
    }

    if (targetUnit != null && targetUnit.alive) {
      targetUnit.hp -= attacker.attackDamage;
      ctx.vfx.add(AttackVfx(
        from: attacker.pos,
        to: targetUnit.pos,
        color: attacker.team == Team.top ? Colors.deepOrangeAccent : Colors.tealAccent,
        duration: attacker.isMelee ? 0.12 : 0.2,
      ));
      return;
    }
  }
}

abstract class VfxManager {
  void add(AttackVfx fx);
  void update(double dt);
  List<AttackVfx> get effects;
}

class SimpleVfxManager implements VfxManager {
  final List<AttackVfx> _vfx = [];
  @override
  void add(AttackVfx fx) => _vfx.add(fx);
  @override
  void update(double dt) {
    for (final fx in _vfx) {
      fx.time += dt;
    }
    _vfx.removeWhere((fx) => fx.time >= fx.duration);
  }

  @override
  List<AttackVfx> get effects => _vfx;
}
