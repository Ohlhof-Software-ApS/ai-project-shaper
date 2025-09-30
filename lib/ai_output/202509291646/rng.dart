// rng.dart
import 'dart:math';

class SeededRng {
  final int seed;
  late Random _rng;
  SeededRng(this.seed) {
    _rng = Random(seed);
  }
  bool nextBool() => _rng.nextBool();
  double nextDouble() => _rng.nextDouble();
  int nextInt(int max) => _rng.nextInt(max);
  T pick<T>(List<T> items) => items[_rng.nextInt(items.length)];
  void shuffle<T>(List<T> list) => list.shuffle(_rng);
}
