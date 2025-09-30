import 'dart:ui';

// Core game types and data models used by the battlefield scene.

enum Team { top, bottom }

class UnitStats {
  final double maxHp;
  final double attackDamage;
  final double moveSpeed;
  final double viewRadius;
  final double attackRange;
  final double attackCooldown;

  const UnitStats({
    required this.maxHp,
    required this.attackDamage,
    required this.moveSpeed,
    required this.viewRadius,
    required this.attackRange,
    required this.attackCooldown,
  });
}

class UnitArchetype {
  final String id;
  final bool isMelee;
  final UnitStats stats;
  const UnitArchetype({required this.id, required this.isMelee, required this.stats});
}

class UnitModel {
  final int id;
  final Team team;
  final bool isMelee;
  final String archetypeId;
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
  int? targetUnitId;

  UnitModel({
    required this.id,
    required this.team,
    required this.isMelee,
    required this.archetypeId,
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

class TowerModel {
  final Team team;
  Offset pos;
  final double size;
  final Color borderColor;
  final double maxHp;
  double hp;
  double hitPulse;
  final String artPath;

  TowerModel({
    required this.team,
    required this.pos,
    required this.size,
    required this.borderColor,
    required this.maxHp,
    required this.hp,
    required this.artPath,
    this.hitPulse = 0,
  });
}

class AttackVfx {
  Offset from;
  Offset to;
  Color color;
  double time;
  double duration;
  AttackVfx({
    required this.from,
    required this.to,
    required this.color,
    this.time = 0,
    this.duration = 0.18,
  });
}

// Read-only snapshot of the world needed by services (movement/targeting/etc.).
class BattleReadOnlyWorld {
  final Size size;
  final List<UnitModel> units; // same references, consumer must not mutate
  final TowerModel topTower;
  final TowerModel bottomTower;

  const BattleReadOnlyWorld({
    required this.size,
    required this.units,
    required this.topTower,
    required this.bottomTower,
  });
}
