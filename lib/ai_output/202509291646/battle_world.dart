// battle_world.dart
import 'package:flutter/material.dart';
import 'battle_models.dart';
import 'rng.dart';

class GameOutcome {
  final bool isOver;
  final Team? winner;
  const GameOutcome.over(this.winner) : isOver = true;
  const GameOutcome.inProgress()
      : isOver = false,
        winner = null;
}

class WorldState {
  Size battleSize;
  List<BattleUnit> units;
  List<AttackVfx> vfx;
  Tower topTower;
  Tower bottomTower;
  final SeededRng rng;
  GameOutcome outcome;

  WorldState({
    required this.battleSize,
    required this.units,
    required this.vfx,
    required this.topTower,
    required this.bottomTower,
    required this.rng,
    this.outcome = const GameOutcome.inProgress(),
  });

  WorldState.empty(SeededRng rng)
      : battleSize = Size.zero,
        units = <BattleUnit>[],
        vfx = <AttackVfx>[],
        topTower = Tower(team: Team.top, pos: Offset.zero, size: 0, borderColor: const Color(0x00000000), maxHp: 1),
        bottomTower = Tower(team: Team.bottom, pos: Offset.zero, size: 0, borderColor: const Color(0x00000000), maxHp: 1),
        outcome = const GameOutcome.inProgress(),
        rng = rng;
}
