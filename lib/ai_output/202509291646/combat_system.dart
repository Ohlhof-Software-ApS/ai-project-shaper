// combat_system.dart
import 'package:flutter/material.dart';
import 'dart:math';
import 'battle_models.dart';
import 'battle_world.dart';
import 'game_config.dart';

abstract class ICombatSystem {
  void tryAttack(BattleUnit attacker, {BattleUnit? targetUnit, Tower? targetTower, required WorldState world});
}

class SimpleCombatSystem implements ICombatSystem {
  final GameConfig config;
  SimpleCombatSystem({required this.config});

  @override
  void tryAttack(BattleUnit attacker, {BattleUnit? targetUnit, Tower? targetTower, required WorldState world}) {
    attacker.cooldownRemaining = attacker.attackCooldown;
    attacker.attackPulse = 0.2;

    if (targetTower != null) {
      targetTower.applyDamage(attacker.attackDamage);
      world.vfx.add(AttackVfx(
        from: attacker.pos,
        to: targetTower.pos,
        color: config.teamColor(attacker.team) == Colors.deepOrange ? Colors.deepOrangeAccent : Colors.tealAccent,
        duration: attacker.isMelee ? 0.12 : 0.2,
      ));
    } else if (targetUnit != null && targetUnit.alive) {
      targetUnit.hp = max(0, targetUnit.hp - attacker.attackDamage);
      if (!targetUnit.alive) {
        attacker.targetUnit = null;
      }
      world.vfx.add(AttackVfx(
        from: attacker.pos,
        to: targetUnit.pos,
        color: config.teamColor(attacker.team) == Colors.deepOrange ? Colors.deepOrangeAccent : Colors.tealAccent,
        duration: attacker.isMelee ? 0.12 : 0.2,
      ));
    }
  }
}
