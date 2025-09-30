// game_config.dart
import 'package:flutter/material.dart';
import 'battle_models.dart';

abstract class GameConfig {
  int get seed;
  double get portraitAspect; // width/height in landscape to keep portrait framing

  // Towers
  double get towerHp;
  double get towerSizeWidthFactor; // portion of width

  // Units
  double get minUnitSize;
  double get maxUnitSize;
  double get unitSizeWidthFactor;

  // Spawner
  int initialCountForTeam(Team team);
  List<String> initialArchetypePool(Team team);

  // Assets and theming
  Color teamColor(Team team);
}

class DemoGameConfig implements GameConfig {
  @override
  int get seed => 1337;

  @override
  double get portraitAspect => 9 / 16;

  @override
  double get towerHp => 200;

  @override
  double get towerSizeWidthFactor => 0.18;

  @override
  double get minUnitSize => 40;

  @override
  double get maxUnitSize => 70;

  @override
  double get unitSizeWidthFactor => 0.15;

  @override
  int initialCountForTeam(Team team) => 10;

  @override
  List<String> initialArchetypePool(Team team) => const ['melee', 'ranged'];

  @override
  Color teamColor(Team team) => team == Team.top ? Colors.deepOrange : Colors.teal;

  double unitSizeForWidth(double width) => (width * unitSizeWidthFactor).clamp(minUnitSize, maxUnitSize);
}
