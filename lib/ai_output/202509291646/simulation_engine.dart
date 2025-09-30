// simulation_engine.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'battle_models.dart';
import 'battle_world.dart';
import 'game_config.dart';
import 'targeting_system.dart';
import 'navigation_system.dart';
import 'combat_system.dart';

class SimulationEngine {
  final GameConfig config;
  final ITargetingSystem targeting;
  final INavigationSystem navigation;
  final ICombatSystem combat;

  SimulationEngine({required this.config, required this.targeting, required this.navigation, required this.combat});

  void update(double dt, WorldState world) {
    if (dt <= 0 || world.outcome.isOver) return;

    // Tick VFX
    for (final fx in world.vfx) {
      fx.time += dt;
    }
    world.vfx.removeWhere((fx) => fx.time >= fx.duration);

    // Tick tower pulses
    world.topTower.tick(dt);
    world.bottomTower.tick(dt);

    for (final u in world.units) {
      if (!u.alive) continue;
      u.cooldownRemaining = max(0, u.cooldownRemaining - dt);
      if (u.attackPulse > 0) {
        u.attackPulse = max(0, u.attackPulse - dt);
      }

      // Acquire or validate target
      BattleUnit? target = u.targetUnit;
      if (target == null || !target.alive || (u.pos - target.pos).distance > u.viewRadius * 1.15) {
        target = targeting.findNearestEnemy(u, world, within: u.viewRadius);
        u.targetUnit = target;
      }

      // Decide movement target: enemy unit or enemy tower
      Offset desired;
      bool targetIsTower = false;
      if (target != null) {
        desired = target.pos;
      } else {
        final tower = u.team == Team.top ? world.bottomTower : world.topTower;
        desired = tower.pos;
        targetIsTower = true;
      }

      final toTarget = desired - u.pos;
      final dist = toTarget.distance;

      final double effectiveRange = u.attackRange + u.size * 0.35 + (targetIsTower ? max(world.topTower.size, world.bottomTower.size) * 0.25 : world.units.isNotEmpty ? world.units.first.size * 0.2 : 10);

      if (dist > effectiveRange) {
        final next = navigation.computeNextPosition(u, desired, dt, world);
        u.pos = next;
      } else {
        if (u.cooldownRemaining == 0) {
          if (targetIsTower) {
            final tower = u.team == Team.top ? world.bottomTower : world.topTower;
            combat.tryAttack(u, targetTower: tower, world: world);
          } else if (u.targetUnit != null && u.targetUnit!.alive) {
            combat.tryAttack(u, targetUnit: u.targetUnit!, world: world);
          }
        }
      }
    }

    world.units.removeWhere((u) => !u.alive);

    if (world.topTower.hp <= 0 || world.bottomTower.hp <= 0) {
      world.outcome = GameOutcome.over(world.topTower.hp <= 0 ? Team.bottom : Team.top);
    }
  }
}
