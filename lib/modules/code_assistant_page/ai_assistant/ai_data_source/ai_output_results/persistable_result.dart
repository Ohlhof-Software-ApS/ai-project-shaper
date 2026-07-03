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
  /// - output path must explicitly be inside one selected scope.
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
  }) async {
    final outDir = Directory(basePath);
    final files = filesToPersistWithRaw();
    final skipped = <_SkippedPersistedOutput>[];

    for (final entry in files.entries) {
      if (treatBaseAsProjectRoot) {
        await _persistProjectRootEntry(
          outDir: outDir,
          basePath: basePath,
          rawPath: entry.key,
          contents: entry.value,
          scopeFolderPaths: scopeFolderPaths,
          skipped: skipped,
        );
      } else {
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          scopeFolderPaths: scopeFolderPaths,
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
    required List<_SkippedPersistedOutput> skipped,
  }) async {
    final hasScopes = scopeFolderPaths != null && scopeFolderPaths.isNotEmpty;
    final strict = hasScopes && shouldPersistUsingStrictSelectedScopes(rawPath);

    String resolvedRelPath;
    String? extensionScopeFolderPath;

    if (strict) {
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
          ) ??
          ProjectConfigProvider.getCurrentScopeFolderPath(basePath);
    }

    final bypassGate = _shouldBypassExtensionGate(resolvedRelPath);

    final allowed = bypassGate
        ? true
        : await ProjectConfigProvider.isAllowedExtension(
            basePath,
            resolvedRelPath,
            scopeFolderPath: extensionScopeFolderPath,
          );

    if (!allowed) {
      skipped.add(
        _SkippedPersistedOutput(
          rawPath: rawPath,
          normalizedPath: resolvedRelPath,
          reason:
              'File extension is not allowed for the matching scope/config. Matching scope: ${extensionScopeFolderPath ?? '(none)'}',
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
      ..writeln('This is intentional fail-closed behavior to avoid accidental writes into the wrong folder.')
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
//TODO Extend `PersistableResult.saveToDisk` and related persistence helpers to accept an optional `ProjectConfigSnapshot`. For generated code output, strict selected-folder validation and extension gating must use the snapshot’s folder list and per-folder allowed extensions. Remove fallback to `ProjectConfigProvider.getCurrentScopeFolderPath` or current active config during persistence. Metadata/result artifacts may still route to `_ai_planning_meta_files`, but actual generated code files must be explicitly inside a configured folder and pass extension policy. Update overriding subclasses (`ImageResult`, `MarketingAssistantResult`, `ScreenshotReviewResult`) to preserve signature compatibility; image/marketing special output can continue using their existing asset folders where appropriate, but code-result persistence must be fail-closed.
