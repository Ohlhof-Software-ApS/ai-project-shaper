import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/v2/models/workspace.dart';

/// Micro Shaper v2.1: what a project's manifest says is installed — main and
/// dev packages, the kind the manifest implies and the manifest path
/// (empty when none was found).
class InstalledDependencies {
  final Set<String> main;
  final Set<String> dev;

  /// `flutterApp` / `dartShelfApi` for a pubspec, `viteReactTs` for a
  /// package.json, null when no manifest exists.
  final ProjectKind? kind;
  final String manifestPath;

  const InstalledDependencies({
    this.main = const <String>{},
    this.dev = const <String>{},
    this.kind,
    this.manifestPath = '',
  });

  /// No manifest found.
  static const InstalledDependencies none = InstalledDependencies();

  bool get hasManifest => manifestPath.isNotEmpty;

  /// True when [pkg] is a main or dev dependency.
  bool has(String pkg) {
    final p = pkg.trim();
    return main.contains(p) || dev.contains(p);
  }

  /// Main and dev packages together.
  Set<String> get all => <String>{...main, ...dev};

  /// `pubspec.yaml · 4 main / 2 dev` or `no manifest`.
  String get label {
    if (!hasManifest) return 'no manifest';
    final name = manifestPath.replaceAll('\\', '/').split('/').last;
    return '$name · ${main.length} main / ${dev.length} dev';
  }
}

/// Micro Shaper v2.1: reads `pubspec.yaml` / `package.json` of a project
/// root (never throws) and builds the `dart pub add` / `flutter pub add` /
/// `npm install` commands the dependency blockers run — the model never
/// edits a manifest, commands do.
class ManifestReader {
  ManifestReader._();

  static final RegExp _pubspecEntryRe = RegExp(r'^  ([A-Za-z0-9_]+):');

  /// The installed dependencies of [projectRoot]: pubspec first, then
  /// package.json, else [InstalledDependencies.none]. Never throws.
  static Future<InstalledDependencies> read(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    if (root.isEmpty) return InstalledDependencies.none;
    try {
      final pubspec = File('$root/pubspec.yaml');
      if (await pubspec.exists()) {
        return parsePubspec(await pubspec.readAsString(), manifestPath: pubspec.path);
      }
      final pkg = File('$root/package.json');
      if (await pkg.exists()) {
        return parsePackageJson(await pkg.readAsString(), manifestPath: pkg.path);
      }
    } catch (_) {
      // Unreadable manifests count as absent — the reconciler then emits no blockers.
    }
    return InstalledDependencies.none;
  }

  /// Line parser: `dependencies:` / `dev_dependencies:` at column 0 open a
  /// section, entries are `  name:` lines (exactly two spaces), `sdk` is
  /// ignored; a `flutter:` dependency makes the kind `flutterApp`.
  static InstalledDependencies parsePubspec(String content, {String manifestPath = ''}) {
    final main = <String>{};
    final dev = <String>{};
    String? section;
    var isFlutter = false;

    for (final raw in content.split('\n')) {
      final line = raw.replaceAll('\r', '');
      if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;

      if (!line.startsWith(' ') && !line.startsWith('\t')) {
        final head = line.trim();
        if (head == 'dependencies:') {
          section = 'main';
        } else if (head == 'dev_dependencies:') {
          section = 'dev';
        } else {
          section = null;
        }
        continue;
      }

      if (section == null) continue;
      final m = _pubspecEntryRe.firstMatch(line);
      if (m == null) continue;
      final name = m.group(1)!;
      if (name == 'sdk') continue;

      if (section == 'main') {
        main.add(name);
        if (name == 'flutter') isFlutter = true;
      } else {
        dev.add(name);
      }
    }

    return InstalledDependencies(
      main: Set.unmodifiable(main),
      dev: Set.unmodifiable(dev),
      kind: isFlutter ? ProjectKind.flutterApp : ProjectKind.dartShelfApi,
      manifestPath: manifestPath,
    );
  }

  /// `dependencies` / `devDependencies` keys of a package.json; kind
  /// `viteReactTs`. Broken JSON yields empty sets (manifest path kept).
  static InstalledDependencies parsePackageJson(String content, {String manifestPath = ''}) {
    final main = <String>{};
    final dev = <String>{};
    try {
      final decoded = jsonDecode(content);
      if (decoded is Map) {
        final deps = decoded['dependencies'];
        if (deps is Map) main.addAll(deps.keys.map((k) => k.toString().trim()).where((k) => k.isNotEmpty));
        final devDeps = decoded['devDependencies'];
        if (devDeps is Map) {
          dev.addAll(devDeps.keys.map((k) => k.toString().trim()).where((k) => k.isNotEmpty));
        }
      }
    } catch (_) {
      // Broken package.json: no packages known.
    }
    return InstalledDependencies(
      main: Set.unmodifiable(main),
      dev: Set.unmodifiable(dev),
      kind: ProjectKind.viteReactTs,
      manifestPath: manifestPath,
    );
  }

  /// The one command that installs [main] + [dev] for [kind]:
  /// `dart pub add a b dev:c`, `flutter pub add a dev:c`,
  /// `npm install a b && npm install -D c d` (empty halves omitted);
  /// '' for `other` or when nothing is to add.
  static String addCommand(ProjectKind kind, Iterable<String> main, Iterable<String> dev) {
    final m = _clean(main);
    final d = _clean(dev).where((p) => !m.contains(p)).toList(growable: false);

    switch (kind) {
      case ProjectKind.dartShelfApi:
        return _pubAdd('dart', m, d);
      case ProjectKind.flutterApp:
        return _pubAdd('flutter', m, d);
      case ProjectKind.viteReactTs:
        final parts = <String>[
          if (m.isNotEmpty) 'npm install ${m.join(' ')}',
          if (d.isNotEmpty) 'npm install -D ${d.join(' ')}',
        ];
        return parts.join(' && ');
      case ProjectKind.other:
        return '';
    }
  }

  static String _pubAdd(String tool, List<String> m, List<String> d) {
    final args = <String>[...m, ...d.map((p) => 'dev:$p')];
    if (args.isEmpty) return '';
    return '$tool pub add ${args.join(' ')}';
  }

  static List<String> _clean(Iterable<String> raw) {
    final out = <String>[];
    for (final r in raw) {
      final p = r.trim();
      if (p.isEmpty || out.contains(p)) continue;
      out.add(p);
    }
    return out;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
