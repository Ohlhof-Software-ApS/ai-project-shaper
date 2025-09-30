// spawner.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'battle_models.dart';
import 'battle_world.dart';
import 'game_config.dart';
import 'unit_factory.dart';

abstract class ISpawnerController {
  void spawnInitial(WorldState world, {required double defaultUnitSize});
}

class DemoAutoSpawner implements ISpawnerController {
  final GameConfig config;
  final IUnitFactory unitFactory;
  DemoAutoSpawner({required this.config, required this.unitFactory});

  @override
  void spawnInitial(WorldState world, {required double defaultUnitSize}) {
    world.units.clear();
    world.vfx.clear();

    final topCount = config.initialCountForTeam(Team.top);
    final bottomCount = config.initialCountForTeam(Team.bottom);

    _spawnArmy(
      world: world,
      team: Team.top,
      count: topCount,
      nearY: world.topTower.pos.dy + world.topTower.size * 0.5 + defaultUnitSize + 12,
      defaultUnitSize: defaultUnitSize,
    );
    _spawnArmy(
      world: world,
      team: Team.bottom,
      count: bottomCount,
      nearY: world.bottomTower.pos.dy - world.bottomTower.size * 0.5 - defaultUnitSize - 12,
      defaultUnitSize: defaultUnitSize,
    );
  }

  void _spawnArmy({required WorldState world, required Team team, required int count, required double nearY, required double defaultUnitSize}) {
    final size = defaultUnitSize;
    final archetypePool = config.initialArchetypePool(team);
    for (int i = 0; i < count; i++) {
      final archetypeId = archetypePool[world.rng.nextInt(archetypePool.length)];

      // Place along width with simple spacing
      final tries = 12;
      Offset pos = Offset(world.rng.nextDouble() * (world.battleSize.width - size) + size / 2, nearY);
      for (int t = 0; t < tries; t++) {
        final candidate = Offset(
          (world.rng.nextDouble() * (world.battleSize.width - size)) + size / 2,
          (nearY + (world.rng.nextDouble() - 0.5) * size * 1.2).clamp(size, world.battleSize.height - size),
        );
        if (world.units.where((u) => (u.pos - candidate).distance < size * 0.9).isEmpty) {
          pos = candidate;
          break;
        }
      }

      final u = unitFactory.create(archetypeId: archetypeId, team: team, pos: pos, size: size);
      world.units.add(u);
    }
  }
}
