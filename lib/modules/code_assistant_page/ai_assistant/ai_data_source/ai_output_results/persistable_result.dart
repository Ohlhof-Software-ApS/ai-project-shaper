import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';

/// Shaper 2.0 / WP3: results persist META ONLY.
///
/// Every file of [filesToPersistWithRaw] is written into the workspace meta
/// store of the anchor project (`{workspace}/_ai_planning_meta_files/<project>/`).
/// A leading `_ai_planning_meta_files/` prefix in a key is tolerated and
/// stripped. Nothing here ever targets code scopes — generated code reaches
/// disk exclusively through WorkPlanFileApplier.
///
/// ImageResult overrides [saveToDisk] to write into the anchor project's
/// asset area.
abstract class PersistableResult {
  final String commitMessage;
  String? rawJson;

  PersistableResult({
    required this.commitMessage,
    this.rawJson,
  });

  Map<String, String> filesToPersist();

  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());

    final raw = rawJson;
    if (raw != null && raw.trim().isNotEmpty) {
      map[rawFileNameFor(map.keys)] = raw;
    }

    return map;
  }

  /// `_raw.json` next to the first persisted file (or at the meta root).
  static String rawFileNameFor(Iterable<String> keys) {
    if (keys.isEmpty) return '_raw.json';
    final first = keys.first.replaceAll('\\', '/');
    final idx = first.lastIndexOf('/');
    if (idx <= 0) return '_raw.json';
    return '${first.substring(0, idx)}/_raw.json';
  }

  /// [basePath] is the ANCHOR project root (meta-store key).
  /// Returns the meta root directory the files were written to.
  Future<String> saveToDisk({required String basePath}) async {
    final files = filesToPersistWithRaw();

    for (final entry in files.entries) {
      final rel = MetaStore.stripPlanningMetaPrefix(entry.key);
      if (rel.trim().isEmpty) continue;
      await MetaStore.writeMetaFile(basePath, rel, entry.value);
    }

    final out = MetaStore.metaRootFor(basePath);
    print('output dir (meta): $out');
    return out;
  }
}
