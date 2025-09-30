// unit_archetypes.dart
class UnitArchetype {
  final String id;
  final String displayName;
  final bool isMelee;
  final double maxHp;
  final double attackDamage;
  final double moveSpeed;
  final double viewRadius;
  final double attackRange;
  final double attackCooldown;

  const UnitArchetype({
    required this.id,
    required this.displayName,
    required this.isMelee,
    required this.maxHp,
    required this.attackDamage,
    required this.moveSpeed,
    required this.viewRadius,
    required this.attackRange,
    required this.attackCooldown,
  });
}

abstract class IUnitArchetypeRepository {
  UnitArchetype getById(String id);
  List<UnitArchetype> all();
}

class MockArchetypeRepository implements IUnitArchetypeRepository {
  final Map<String, UnitArchetype> _data = const {
    'melee': UnitArchetype(
      id: 'melee',
      displayName: 'Grunt',
      isMelee: true,
      maxHp: 60,
      attackDamage: 10,
      moveSpeed: 65,
      viewRadius: 120,
      attackRange: 28,
      attackCooldown: 0.9,
    ),
    'ranged': UnitArchetype(
      id: 'ranged',
      displayName: 'Archer',
      isMelee: false,
      maxHp: 45,
      attackDamage: 8,
      moveSpeed: 50,
      viewRadius: 180,
      attackRange: 120,
      attackCooldown: 1.4,
    ),
  };

  @override
  UnitArchetype getById(String id) => _data[id] ?? _data.values.first;

  @override
  List<UnitArchetype> all() => _data.values.toList();
}
