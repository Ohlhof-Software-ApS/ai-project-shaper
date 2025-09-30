// asset_provider.dart
import 'battle_models.dart';
import 'game_config.dart';
import 'rng.dart';

abstract class IArtProvider {
  String towerAsset(Team team);
  String unitAssetForArchetype(String archetypeId, SeededRng rng);
}

class MockArtProvider implements IArtProvider {
  final GameConfig config;
  MockArtProvider({required this.config});

  final List<String> _unitArts = List.generate(10, (i) => 'assets/prototype/test_artwork_${i}.jpg');

  @override
  String towerAsset(Team team) => 'assets/prototype/tower.jpg';

  @override
  String unitAssetForArchetype(String archetypeId, SeededRng rng) {
    return _unitArts[rng.nextInt(_unitArts.length)];
  }
}
