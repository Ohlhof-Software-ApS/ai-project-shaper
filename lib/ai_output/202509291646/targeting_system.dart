// targeting_system.dart
import 'dart:math';
import 'battle_models.dart';
import 'battle_world.dart';

abstract class ITargetingSystem {
  BattleUnit? findNearestEnemy(BattleUnit self, WorldState world, {required double within});
}

class SimpleTargetingSystem implements ITargetingSystem {
  @override
  BattleUnit? findNearestEnemy(BattleUnit self, WorldState world, {required double within}) {
    BattleUnit? best;
    double bestDist = within;
    for (final u in world.units) {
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
