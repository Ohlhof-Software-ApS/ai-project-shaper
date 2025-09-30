// unit_factory.dart
import 'package:flutter/material.dart';
import 'battle_models.dart';
import 'rng.dart';
import 'asset_provider.dart';
import 'unit_archetypes.dart';

abstract class IUnitFactory {
  BattleUnit create({required String archetypeId, required Team team, required Offset pos, required double size});
}

class UnitFactory implements IUnitFactory {
  final SeededRng rng;
  final IUnitArchetypeRepository archetypes;
  final IArtProvider art;
  UnitFactory({required this.rng, required this.archetypes, required this.art});

  @override
  BattleUnit create({required String archetypeId, required Team team, required Offset pos, required double size}) {
    final a = archetypes.getById(archetypeId);
    return BattleUnit(
      id: rng.nextInt(1 << 30),
      team: team,
      isMelee: a.isMelee,
      archetypeId: a.id,
      artAssetPath: art.unitAssetForArchetype(a.id, rng),
      pos: pos,
      size: size,
      maxHp: a.maxHp,
      attackDamage: a.attackDamage,
      moveSpeed: a.moveSpeed,
      viewRadius: a.viewRadius,
      attackRange: a.attackRange,
      attackCooldown: a.attackCooldown,
    );
  }
}
