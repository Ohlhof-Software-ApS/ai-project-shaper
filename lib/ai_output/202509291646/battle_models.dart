// battle_models.dart
import 'dart:math';
import 'package:flutter/material.dart';

enum Team { top, bottom }

class AttackVfx {
  Offset from;
  Offset to;
  Color color;
  double time;
  double duration;
  AttackVfx({required this.from, required this.to, required this.color, this.time = 0, this.duration = 0.18});
}

class BattleUnit {
  final int id;
  final Team team;
  final bool isMelee;
  final String archetypeId;
  final String artAssetPath;
  Offset pos;
  final double size;
  final double maxHp;
  double hp;
  final double attackDamage;
  final double moveSpeed; // px/sec
  final double viewRadius;
  final double attackRange;
  final double attackCooldown;

  double cooldownRemaining = 0;
  double attackPulse = 0;
  BattleUnit? targetUnit;

  BattleUnit({
    required this.id,
    required this.team,
    required this.isMelee,
    required this.archetypeId,
    required this.artAssetPath,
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

class Tower {
  final Team team;
  Offset pos;
  final double size;
  final Color borderColor;
  final double maxHp;
  double hp;
  double hitPulse = 0;

  Tower({
    required this.team,
    required this.pos,
    required this.size,
    required this.borderColor,
    required this.maxHp,
  }) : hp = maxHp;

  bool get alive => hp > 0;

  void tick(double dt) {
    hitPulse = max(0, hitPulse - dt);
  }

  void applyDamage(double dmg) {
    hp = max(0, hp - dmg);
    hitPulse = 0.18;
  }
}
