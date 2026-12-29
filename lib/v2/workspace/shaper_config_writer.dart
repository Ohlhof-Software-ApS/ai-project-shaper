import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';

/// Micro Shaper v2.1: writes the anchor folder of a workspace — the
/// cross-project `.ai_shaper.json` (`@rw:<project>/<scope>` writable entries
/// plus one names-only read-only whole-project entry per project) and a
/// `summary.md` — and the gate strings into `v2_config.json`. The v1
/// ProjectConfigProvider stays untouched: the config is validated through
/// `ProjectConfig.fromJson` before it hits the disk (the core-risk check).
class ShaperConfigWriter {
  ShaperConfigWriter._();

  static const String configFileName = '.ai_shaper.json';
  static const String summaryFileName = 'summary.md';

  /// `projectKind` of every anchor config.
  static const String anchorProjectKind = 'workspace';

  /// The house instructions every call of the workspace receives
  /// (assumption a9: manifests read-only, declare packages, house env layer).
  static String houseInstructions(Workspace ws) {
    final n = ws.projects.length;
    final example = ws.projects.isEmpty ? '<project>' : ws.projects.first.folder;
    final sb = StringBuffer()
      ..writeln(
          'This is a workspace of $n project${n == 1 ? '' : 's'} living side by side under one anchor config. Every file path starts with the project folder (e.g. `$example/lib/...`); never output a path without it.')
      ..writeln('Projects:');
    if (ws.projects.isEmpty) {
      sb.writeln('- (none)');
    } else {
      for (final p in ws.projects) {
        sb.writeln(p.toContextLine());
      }
    }
    sb
      ..writeln()
      ..writeln(
          'Dependencies: pubspec.yaml and package.json are attached READ-ONLY. Never output changes to a manifest. Declare every package you need as a dependency (plan contract `dependencies`, executor `newDependencies`: project, package, scope) - the tool turns declarations into `dart pub add` / `flutter pub add` / `npm install` blocker tasks. Assume declared packages are installed when you write code.')
      ..writeln(
          'Environment layer: the web client uses the relative "/api" base (`src/api/client.ts`, proxied by `vite.config.ts` to the API); Flutter uses `Env.apiBase` from `lib/config/env.dart`; the API reads discrete DB_* variables from `.env`. Never invent hosts, ports or endpoints that are not in the spec or these seeds; never hardcode localhost URLs in web code.')
      ..writeln('Every public class, function, type or component gets a one-line doc comment.');
    return sb.toString().trim();
  }

  /// The anchor `.ai_shaper.json` as a map (pure; validated by [writeAnchor]):
  /// per project every writable scope as `@rw:<folder>/<scope>`, then the
  /// names-only read-only whole-project entry (skipped when the project has
  /// no read-only names — a names-only scope without names cannot resolve).
  static Map<String, dynamic> buildAnchorConfig(Workspace ws) {
    final extensions = <String>{'.md'};
    final entries = <dynamic>[];

    for (final p in ws.projects) {
      final folder = v2NormRel(p.folder);
      if (folder.isEmpty) continue;
      extensions.addAll(p.allowedExtensions.map(_normalizeExtension).where((e) => e.isNotEmpty));

      for (final s in p.writableScopes) {
        final rel = v2NormRel(s);
        if (rel.isEmpty) continue;
        entries.add('@rw:$folder/$rel');
      }

      final names = p.readOnlyFileNames.map((n) => n.trim()).where((n) => n.isNotEmpty).toList(growable: false);
      if (names.isNotEmpty) {
        entries.add(<String, dynamic>{
          'project': folder,
          'path': '',
          'readOnly': true,
          'allowedFileExtensions': <String>[],
          'allowedFileNames': names,
        });
      }
    }

    final sortedExtensions = extensions.toList()..sort();
    return <String, dynamic>{
      'projectName': ws.name,
      'projectKind': anchorProjectKind,
      'additionalAiInstructions': houseInstructions(ws),
      'allowedFileExtensions': sortedExtensions,
      'coreProjectFolderNames': entries,
    };
  }

  /// `summary.md` of the anchor folder.
  static String summaryMarkdown(Workspace ws) {
    final n = ws.projects.length;
    final sb = StringBuffer()
      ..writeln('### ${ws.name}')
      ..writeln()
      ..writeln(
          'Workspace of $n project${n == 1 ? '' : 's'}. This anchor folder holds only `$configFileName` and this summary; the projects are sibling folders under `${ws.workspaceRoot}`, all meta lives in the workspace meta store.')
      ..writeln()
      ..write(ws.toContextMarkdown());
    return sb.toString();
  }

  /// Creates the anchor folder, validates the config via `ProjectConfig.fromJson`
  /// (a [StateError] with the config message when invalid) and writes
  /// `.ai_shaper.json` + `summary.md`.
  static Future<void> writeAnchor(Workspace ws) async {
    final config = buildAnchorConfig(ws);
    try {
      ProjectConfig.fromJson(config);
    } on ProjectConfigException catch (e) {
      throw StateError('Anchor config for "${ws.name}" is invalid: ${e.message}');
    }

    final root = ws.anchorRoot.trim();
    if (root.isEmpty) throw StateError('Workspace "${ws.name}" has no anchor root.');

    await Directory(root).create(recursive: true);
    await File('$root/$configFileName').writeAsString('${v2Pretty.convert(config)}\n');
    await File('$root/$summaryFileName').writeAsString(summaryMarkdown(ws));
  }

  /// Writes every project's non-empty gate into `v2_config.json`
  /// (`projects.<folder>.verifyCommand`) and returns the saved config.
  static Future<V2Config> writeGates(Workspace ws) async {
    var config = await V2ConfigStore.load();
    for (final p in ws.projects) {
      final gate = p.gateCommand.trim();
      if (gate.isEmpty || p.folder.trim().isEmpty) continue;
      config = config.withCommand(p.folder.trim(), gate);
    }
    return V2ConfigStore.save(config);
  }

  static String _normalizeExtension(String raw) {
    var e = raw.trim().toLowerCase();
    if (e.isEmpty) return '';
    if (!e.startsWith('.')) e = '.$e';
    return e;
  }
}
