// navigation_system.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'battle_models.dart';
import 'battle_world.dart';

abstract class INavigationSystem {
  Offset computeNextPosition(BattleUnit u, Offset desired, double dt, WorldState world);
}

class SimpleNavigationSystem implements INavigationSystem {
  @override
  Offset computeNextPosition(BattleUnit u, Offset desired, double dt, WorldState world) {
    final toTarget = desired - u.pos;
    final dist = toTarget.distance;
    final dir = dist > 0 ? toTarget / dist : Offset.zero;

    // Simple separation (mock)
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
    final next = u.pos + move;
    return Offset(
      next.dx.clamp(u.size * 0.5, world.battleSize.width - u.size * 0.5),
      next.dy.clamp(u.size * 0.5, world.battleSize.height - u.size * 0.5),
    );
  }
}
