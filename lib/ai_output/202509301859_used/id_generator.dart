// id_generator.dart

import 'dart:math';

class IdGenerator {
  static final _rand = Random();
  static String newId() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final r = _rand.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    return '$ts-$r';
  }
}
