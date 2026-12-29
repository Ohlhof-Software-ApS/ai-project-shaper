import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/v2/context/surface_extractor.dart';
import 'package:ai_project_shaper/v2/models/surface_map.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Micro Shaper v2: resolves import specifiers to scoped snapshot paths.
///
/// Paths are effective-root relative as delivered by ProjectSnapshotBuilder
/// (`lib/x.dart` in single-project configs, `project/lib/x.dart` in workspace
/// mode). Only files that exist in the snapshot resolve; everything else
/// (SDK, node_modules, files outside the scopes) is null.
///
/// Dart: relative specifiers against the importing file's folder;
/// `package:<pkg>/rest` → the scoped file whose path ends with `lib/rest`,
/// preferring a project folder named like the package, then the importing
/// file's own project (first path segment). TS/JS: relative, `@/` and `~/`
/// → the `src/` of the importing file's project; `.ts .tsx .js .jsx .mjs` and
/// `/index.*` are tried.
class ImportResolver {
  final Map<String, String> _content;
  final Map<String, List<String>> _imports = <String, List<String>>{};

  ImportResolver(List<ProjectFile> snapshot, {SurfaceMap? map})
      : _content = <String, String>{for (final f in snapshot) v2NormRel(f.filePath): f.content} {
    if (map != null) {
      for (final e in map.entries) {
        _imports[v2NormRel(e.path)] = e.imports;
      }
    }
  }

  static const List<String> _tsExtensions = ['.ts', '.tsx', '.js', '.jsx', '.mjs', '.d.ts'];
  static const List<String> _tsIndexFiles = ['/index.ts', '/index.tsx', '/index.js', '/index.jsx'];

  Set<String> get paths => _content.keys.toSet();

  bool exists(String path) => _content.containsKey(v2NormRel(path));

  /// Raw specifiers of a scoped file (from the surface map when given,
  /// extracted on demand otherwise); empty for unknown files.
  List<String> importsOf(String path) {
    final p = v2NormRel(path);
    final cached = _imports[p];
    if (cached != null) return cached;
    final content = _content[p];
    if (content == null) return const <String>[];
    final list = SurfaceExtractor.extractImports(p, content);
    _imports[p] = list;
    return list;
  }

  /// Scoped path for [specifier] as seen from [fromPath], or null.
  String? resolve(String fromPath, String specifier) {
    final from = v2NormRel(fromPath);
    final spec = specifier.trim();
    if (spec.isEmpty) return null;

    switch (SurfaceExtractor.languageOf(from)) {
      case 'dart':
        return _resolveDart(from, spec);
      case 'ts':
        return _resolveTs(from, spec);
      default:
        return null;
    }
  }

  /// Transitive imports of [seeds] up to [depth] hops. Only paths that exist
  /// in the snapshot, never the seeds themselves.
  Set<String> closure(Iterable<String> seeds, {int depth = 1}) {
    final seedSet = seeds.map(v2NormRel).where((p) => p.isNotEmpty).toSet();
    var frontier = seedSet.where(_content.containsKey).toSet();
    final out = <String>{};

    for (var d = 0; d < depth && frontier.isNotEmpty; d++) {
      final next = <String>{};
      for (final p in frontier) {
        for (final spec in importsOf(p)) {
          final r = resolve(p, spec);
          if (r == null || seedSet.contains(r) || out.contains(r)) continue;
          next.add(r);
        }
      }
      out.addAll(next);
      frontier = next;
    }

    return out;
  }

  // ---------------------------------------------------------------------
  // Dart
  // ---------------------------------------------------------------------

  String? _resolveDart(String from, String spec) {
    if (spec.startsWith('dart:')) return null;

    if (spec.startsWith('package:')) {
      final body = spec.substring('package:'.length);
      final slash = body.indexOf('/');
      if (slash <= 0) return null;
      final pkg = body.substring(0, slash);
      final rest = body.substring(slash + 1);
      final target = 'lib/$rest';

      final candidates = _content.keys.where((p) => p == target || p.endsWith('/$target')).toList()..sort();
      if (candidates.isEmpty) return null;

      // (a) a project folder named like the package (workspace mode),
      // (b) the importing file's own project (single-project snapshots where
      //     the pubspec name is not a folder), (c) the first candidate.
      for (final c in candidates) {
        if (_firstSegment(c) == pkg) return c;
      }
      final fromFirst = _firstSegment(from);
      for (final c in candidates) {
        if (_firstSegment(c) == fromFirst) return c;
      }
      return candidates.first;
    }

    final joined = _join(_dirname(from), spec);
    if (joined == null) return null;
    return _content.containsKey(joined) ? joined : null;
  }

  // ---------------------------------------------------------------------
  // TS / JS
  // ---------------------------------------------------------------------

  String? _resolveTs(String from, String spec) {
    String? base;
    if (spec == '.' || spec == '..' || spec.startsWith('./') || spec.startsWith('../')) {
      base = _join(_dirname(from), spec);
    } else if (spec.startsWith('@/') || spec.startsWith('~/')) {
      final src = _srcPrefix(from);
      if (src == null) return null;
      base = _join(src, spec.substring(2));
    } else {
      return null;
    }
    if (base == null || base.isEmpty) return null;
    return _tryTs(base);
  }

  String? _tryTs(String base) {
    if (_content.containsKey(base)) return base;

    for (final ext in const ['.js', '.jsx', '.mjs']) {
      if (base.endsWith(ext)) {
        final stem = base.substring(0, base.length - ext.length);
        for (final alt in const ['.ts', '.tsx']) {
          if (_content.containsKey('$stem$alt')) return '$stem$alt';
        }
      }
    }

    for (final ext in _tsExtensions) {
      if (_content.containsKey('$base$ext')) return '$base$ext';
    }
    for (final idx in _tsIndexFiles) {
      if (_content.containsKey('$base$idx')) return '$base$idx';
    }
    return null;
  }

  static String? _srcPrefix(String path) {
    final segs = path.split('/');
    final idx = segs.indexOf('src');
    if (idx == -1) return null;
    return segs.sublist(0, idx + 1).join('/');
  }

  // ---------------------------------------------------------------------
  // Path math
  // ---------------------------------------------------------------------

  static String _dirname(String p) {
    final idx = p.lastIndexOf('/');
    return idx == -1 ? '' : p.substring(0, idx);
  }

  static String _firstSegment(String p) {
    final idx = p.indexOf('/');
    return idx == -1 ? p : p.substring(0, idx);
  }

  /// Joins [rel] onto [dir] resolving `.` and `..`; null when `..` escapes the
  /// effective root.
  static String? _join(String dir, String rel) {
    final parts = <String>[];
    if (dir.isNotEmpty) parts.addAll(dir.split('/').where((s) => s.isNotEmpty));
    for (final seg in rel.replaceAll('\\', '/').split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
        continue;
      }
      parts.add(seg);
    }
    return parts.join('/');
  }
}
