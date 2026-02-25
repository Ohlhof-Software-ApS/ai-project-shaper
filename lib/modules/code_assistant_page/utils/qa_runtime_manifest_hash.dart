import 'dart:convert';
import 'dart:io';

/// Deterministic, dependency-light hashing helpers for runtime manifests.
///
/// Uses FNV-1a 64-bit for predictable local hashing without extra packages.
class QaRuntimeManifestHash {
  QaRuntimeManifestHash._();

  static const int _fnvOffset = 0xcbf29ce484222325;
  static const int _fnvPrime = 0x100000001b3;
  static const int _mask64 = 0xFFFFFFFFFFFFFFFF;

  static String hashString(String input) => hashBytes(utf8.encode(input));

  static String hashBytes(List<int> bytes) {
    int hash = _fnvOffset;
    for (final b in bytes) {
      hash ^= (b & 0xFF);
      hash = (hash * _fnvPrime) & _mask64;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static Future<String> hashFile(File file) async {
    int hash = _fnvOffset;
    await for (final chunk in file.openRead()) {
      for (final b in chunk) {
        hash ^= (b & 0xFF);
        hash = (hash * _fnvPrime) & _mask64;
      }
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  /// Builds a deterministic digest from a relative-path -> fileHash map.
  static String digestFromPathToHash(
    Map<String, String> pathToHash, {
    String seed = '',
  }) {
    final sortedKeys = pathToHash.keys.toList()..sort((a, b) => a.compareTo(b));
    final sb = StringBuffer();
    if (seed.trim().isNotEmpty) {
      sb.writeln('seed:${seed.trim()}');
    }
    for (final key in sortedKeys) {
      sb.writeln('$key=${pathToHash[key] ?? ''}');
    }
    return hashString(sb.toString());
  }
}
