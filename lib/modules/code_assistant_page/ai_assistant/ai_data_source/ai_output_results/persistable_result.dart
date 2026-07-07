import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

import '../../../utils/project_config.dart';
import 'persistant_file_helper.dart';

class _SkippedPersistedOutput {
  final String rawPath;
  final String normalizedPath;
  final String reason;

  const _SkippedPersistedOutput({
    required this.rawPath,
    required this.normalizedPath,
    required this.reason,
  });
}

abstract class PersistableResult {
  final String commitMessage;
  String? rawJson;

  PersistableResult({
    required this.commitMessage,
    this.rawJson,
  });

  Map<String, String> filesToPersist();

  /// Override in subclasses whose files represent actual generated code output.
  ///
  /// For those files, persistence is fail-closed:
  /// - no fallback to first selected scope,
  /// - no out_of_scope metadata rerouting,
  /// - output path must explicitly be inside one selected scope,
  /// - a captured [ProjectConfigSnapshot] must be provided so extension policy
  ///   cannot drift if the user changes the active config while a job runs.
  bool shouldPersistUsingStrictSelectedScopes(String relativePath) => false;

  /// Result/report artifacts like `result.md`, `tasks.md`, `_raw.json`, etc.
  /// should be stored under [_ai_planning_meta_files] when they are not already
  /// scoped. This avoids accidental writes like `bin/result.md`.
  bool get routeUnscopedResultArtifactsToPlanningMeta => true;

  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());

    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['_raw.json'] = rawJson!;
    }

    return map;
  }

  Future<String> saveToDisk({
    required String basePath,
    bool treatBaseAsProjectRoot = true,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final outDir = Directory(basePath);
    final files = filesToPersistWithRaw();

    final strictOutputPaths =
        files.keys.where((path) => shouldPersistUsingStrictSelectedScopes(path)).toList(growable: false);

    final effectiveScopeFolderPaths = scopeFolderPaths ?? configSnapshot?.activeFolderAbsPaths;

    if (strictOutputPaths.isNotEmpty) {
      if (configSnapshot == null) {
        throw const ProjectConfigException(
          'Generated code output requires a captured ProjectConfigSnapshot at persistence time, '
          'but none was provided. Refusing to save generated code because extension and folder policy '
          'would otherwise depend on mutable active config state.',
        );
      }

      if (configSnapshot.folderPolicies.isEmpty) {
        throw ProjectConfigException(
          'Generated code output requires a config snapshot with folder policies, '
          'but snapshot "${configSnapshot.configName}" has none.',
        );
      }

      if (effectiveScopeFolderPaths == null || effectiveScopeFolderPaths.isEmpty) {
        throw ProjectConfigException(
          'Generated code output requires selected config scope folders, '
          'but snapshot "${configSnapshot.configName}" has no active folders.',
        );
      }
    }

    final skipped = <_SkippedPersistedOutput>[];

    for (final entry in files.entries) {
      if (treatBaseAsProjectRoot) {
        await _persistProjectRootEntry(
          outDir: outDir,
          basePath: basePath,
          rawPath: entry.key,
          contents: entry.value,
          scopeFolderPaths: effectiveScopeFolderPaths,
          configSnapshot: configSnapshot,
          skipped: skipped,
        );
      } else {
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          scopeFolderPaths: effectiveScopeFolderPaths,
        );
      }
    }

    if (treatBaseAsProjectRoot && skipped.isNotEmpty) {
      await _writeSkippedOutputsReport(
        outDir: outDir,
        skipped: skipped,
      );
    }

    print('output dir: ${outDir.path}');
    return outDir.path;
  }

  Future<void> _persistProjectRootEntry({
    required Directory outDir,
    required String basePath,
    required String rawPath,
    required String contents,
    required List<String>? scopeFolderPaths,
    required ProjectConfigSnapshot? configSnapshot,
    required List<_SkippedPersistedOutput> skipped,
  }) async {
    final requiresStrict = shouldPersistUsingStrictSelectedScopes(rawPath);

    String resolvedRelPath;
    String? extensionScopeFolderPath;

    if (requiresStrict) {
      if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) {
        skipped.add(
          _SkippedPersistedOutput(
            rawPath: rawPath,
            normalizedPath: '',
            reason: 'Generated code output requires selected config scope folders, but none were provided.',
          ),
        );
        return;
      }

      final decision = PersistantFileHelper.inspectStrictInsideScopes(
        rawPath,
        projectRoot: basePath,
        scopeFolderPaths: scopeFolderPaths,
        allowPlanningMetaFiles: false,
      );

      if (!decision.isAllowed) {
        skipped.add(
          _SkippedPersistedOutput(
            rawPath: rawPath,
            normalizedPath: decision.normalizedRelativePath,
            reason: decision.reason,
          ),
        );
        return;
      }

      resolvedRelPath = decision.normalizedRelativePath;
      extensionScopeFolderPath = decision.matchingScopeFolderPath;
    } else {
      if (routeUnscopedResultArtifactsToPlanningMeta &&
          PersistantFileHelper.looksLikeUnscopedResultArtifact(rawPath)) {
        resolvedRelPath = PersistantFileHelper.resolvePlanningMetaPath(rawPath);
      } else {
        resolvedRelPath = PersistantFileHelper.resolveProjectPath(
          rawPath,
          projectRoot: basePath,
          scopeFolderPaths: scopeFolderPaths,
        );
      }

      extensionScopeFolderPath = PersistantFileHelper.matchingScopeFolderPathForRelativePath(
        resolvedRelPath,
        projectRoot: basePath,
        scopeFolderPaths: scopeFolderPaths,
      );
    }

    final bypassGate = _shouldBypassExtensionGate(resolvedRelPath);

    final allowed = bypassGate
        ? true
        : await ProjectConfigProvider.isAllowedExtension(
            basePath,
            resolvedRelPath,
            scopeFolderPath: extensionScopeFolderPath,
            snapshot: configSnapshot,
          );

    if (!allowed) {
      skipped.add(
        _SkippedPersistedOutput(
          rawPath: rawPath,
          normalizedPath: resolvedRelPath,
          reason: 'File extension is not allowed for the matching captured config scope. '
              'Matching scope: ${extensionScopeFolderPath ?? '(none)'}. '
              'Config snapshot: ${configSnapshot?.configName ?? '(none)'}.',
        ),
      );
      return;
    }

    await PersistantFileHelper.writeProjectRelativeFile(
      outDir,
      resolvedRelPath,
      contents,
    );
  }

  bool _shouldBypassExtensionGate(String resolvedRelPath) {
    if (PersistantFileHelper.isPlanningMetaPath(resolvedRelPath)) return true;

    final lower = resolvedRelPath.trim().toLowerCase();

    if (lower == '_raw.json') return true;
    if (lower.endsWith('/_raw.json')) return true;

    return false;
  }

  Future<void> _writeSkippedOutputsReport({
    required Directory outDir,
    required List<_SkippedPersistedOutput> skipped,
  }) async {
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final reportPath = '$kPlanningMetaDir/skipped_outputs_$ts.md';

    final sb = StringBuffer()
      ..writeln('# Skipped AI output files')
      ..writeln()
      ..writeln(
        'The following generated result files were not written because they violated scoped write policy or extension policy.',
      )
      ..writeln()
      ..writeln(
        'This is intentional fail-closed behavior to avoid accidental writes into the wrong folder.',
      )
      ..writeln();

    for (final item in skipped) {
      final normalized = item.normalizedPath.trim().isEmpty ? '(empty)' : item.normalizedPath;
      sb.writeln('- Raw path: `${item.rawPath}`');
      sb.writeln('  - Normalized: `$normalized`');
      sb.writeln('  - Reason: ${item.reason}');
    }

    await PersistantFileHelper.writeProjectRelativeFile(
      outDir,
      reportPath,
      sb.toString(),
    );
  }
}
