import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_install_report.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_manifest_hash.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_template_registry.dart';

class QaRuntimeInstaller {
  final String templateProjectRoot;

  static const String _appMainImportMarker = '__AI_SHAPER_APP_MAIN_IMPORT__';

  QaRuntimeInstaller({String? templateProjectRoot})
      : templateProjectRoot = (templateProjectRoot != null && templateProjectRoot.trim().isNotEmpty)
            ? templateProjectRoot.trim()
            : kAiShaperProjectRootPath;

  Future<QaRuntimeInstallReport> installRuntime({required String targetProjectRoot}) async {
    final startedAt = DateTime.now();
    final runId = startedAt.microsecondsSinceEpoch.toString();
    final entries = <QaRuntimeInstallEntry>[];

    final targetRootDir = Directory(targetProjectRoot).absolute;
    if (!await targetRootDir.exists()) {
      throw FileSystemException('Target root does not exist', targetRootDir.path);
    }

    final sourceRoot = await _resolveSourceRoot();
    await _validateTemplateSources(sourceRoot);

    final pathToHash = <String, String>{};

    for (final spec in QaRuntimeTemplateRegistry.templates()) {
      final targetRel = _sanitizeRelative(spec.targetRelativePath);
      final targetAbs = File('${targetRootDir.path}/$targetRel').absolute.path;

      if (!_isInsideRoot(targetAbs, targetRootDir.path)) {
        entries.add(QaRuntimeInstallEntry(
          targetRelativePath: targetRel,
          sourceDescriptor: spec.isInline
              ? 'inline:${spec.targetRelativePath}'
              : '${sourceRoot.path}/${spec.sourceRelativePath}',
          status: QaRuntimeInstallEntryStatus.failed,
          message: 'Refused to write outside target root',
        ));
        continue;
      }

      List<int>? sourceBytes;
      String sourceDescriptor;

      if (spec.isInline) {
        sourceBytes = utf8.encode(spec.inlineTemplateContent ?? '');
        sourceDescriptor = 'inline:${spec.targetRelativePath}';
      } else {
        final sourceFile = File('${sourceRoot.path}/${spec.sourceRelativePath}').absolute;
        sourceDescriptor = sourceFile.path;

        if (spec.sourceRelativePath == 'ai_integration_test.dart') {
          final rawTemplate = await sourceFile.readAsString();
          final rewritten = _rewriteAiIntegrationTestImport(
            rawTemplate: rawTemplate,
            targetProjectRoot: targetRootDir.path,
          );
          sourceBytes = utf8.encode(rewritten);
        } else {
          sourceBytes = await sourceFile.readAsBytes();
        }
      }

      final nextHash = QaRuntimeManifestHash.hashBytes(sourceBytes);
      final targetFile = File(targetAbs);
      String? previousHash;

      try {
        if (await targetFile.exists()) {
          previousHash = await QaRuntimeManifestHash.hashFile(targetFile);
        }

        if (previousHash == nextHash) {
          entries.add(QaRuntimeInstallEntry(
            targetRelativePath: targetRel,
            sourceDescriptor: sourceDescriptor,
            status: QaRuntimeInstallEntryStatus.skipped,
            previousHash: previousHash,
            nextHash: nextHash,
            message: 'Already up to date',
          ));
          pathToHash[targetRel] = nextHash;
          continue;
        }

        await targetFile.parent.create(recursive: true);
        await targetFile.writeAsBytes(sourceBytes, flush: true);

        final status = previousHash == null
            ? QaRuntimeInstallEntryStatus.created
            : QaRuntimeInstallEntryStatus.updated;

        entries.add(QaRuntimeInstallEntry(
          targetRelativePath: targetRel,
          sourceDescriptor: sourceDescriptor,
          status: status,
          previousHash: previousHash,
          nextHash: nextHash,
        ));

        pathToHash[targetRel] = nextHash;
      } catch (e) {
        entries.add(QaRuntimeInstallEntry(
          targetRelativePath: targetRel,
          sourceDescriptor: sourceDescriptor,
          status: QaRuntimeInstallEntryStatus.failed,
          previousHash: previousHash,
          nextHash: nextHash,
          message: e.toString(),
        ));
      }
    }

    final manifestDigest = QaRuntimeManifestHash.digestFromPathToHash(
      pathToHash,
      seed: QaRuntimeTemplateRegistry.runtimeVersion,
    );

    final created = entries.where((e) => e.status == QaRuntimeInstallEntryStatus.created).length;
    final updated = entries.where((e) => e.status == QaRuntimeInstallEntryStatus.updated).length;
    final skipped = entries.where((e) => e.status == QaRuntimeInstallEntryStatus.skipped).length;
    final failed = entries.where((e) => e.status == QaRuntimeInstallEntryStatus.failed).length;

    final finishedAt = DateTime.now();
    final manifestPath = '${targetRootDir.path}/$kQaRuntimeManifestFileName';
    final manifestPayload = {
      'runtimeVersion': QaRuntimeTemplateRegistry.runtimeVersion,
      'installedAt': finishedAt.toIso8601String(),
      'startedAt': startedAt.toIso8601String(),
      'finishedAt': finishedAt.toIso8601String(),
      'runId': runId,
      'targetRoot': targetRootDir.path,
      'manifestDigest': manifestDigest,
      'summary': {
        'created': created,
        'updated': updated,
        'skipped': skipped,
        'failed': failed,
      },
      'files': pathToHash,
      'outcomes': entries.map((e) => e.toJson()).toList(growable: false),
    };

    await File(manifestPath).writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifestPayload),
      flush: true,
    );

    return QaRuntimeInstallReport(
      runId: runId,
      runtimeVersion: QaRuntimeTemplateRegistry.runtimeVersion,
      targetRoot: targetRootDir.path,
      startedAt: startedAt,
      finishedAt: finishedAt,
      manifestPath: manifestPath,
      manifestDigest: manifestDigest,
      entries: entries,
    );
  }

  Future<Directory> _resolveSourceRoot() async {
    final preferred =
        Directory('$templateProjectRoot/${QaRuntimeTemplateRegistry.templateSourceRootRelativePath}').absolute;

    if (await preferred.exists()) {
      return preferred;
    }

    throw StateError(
      'QA runtime template source folder is missing.\n'
      'Configured tool root: $templateProjectRoot\n'
      'Expected folder: ${preferred.path}\n'
      'Runtime templates are resolved exclusively from '
      '"${QaRuntimeTemplateRegistry.templateSourceRootRelativePath}" under the tool root.\n'
      'Fix: restore this folder and all required template files before running agentic QA.',
    );
  }

  Future<void> _validateTemplateSources(Directory sourceRoot) async {
    final missing = <String>[];
    for (final spec in QaRuntimeTemplateRegistry.templates()) {
      if (spec.isInline) continue;
      final sourceFile = File('${sourceRoot.path}/${spec.sourceRelativePath}').absolute;
      if (!await sourceFile.exists()) {
        missing.add(spec.sourceRelativePath);
      }
    }

    if (missing.isEmpty) return;

    throw StateError(
      'QA runtime template file(s) missing under ${sourceRoot.path}:\n'
      '${missing.map((e) => '- $e').join('\n')}\n'
      'Runtime install aborted to avoid partial/non-deterministic deployment.\n'
      'Fix: restore missing template files and retry.',
    );
  }

  String _rewriteAiIntegrationTestImport({
    required String rawTemplate,
    required String targetProjectRoot,
  }) {
    final targetImport = _resolveTargetAppImport(targetProjectRoot);

    final normalized = rawTemplate.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    for (int i = 0; i < lines.length; i++) {
      if (lines[i].contains(_appMainImportMarker)) {
        lines[i] = targetImport;
        return lines.join('\n');
      }
    }

    // Backward-compatible safety replacements in case older templates are present.
    return normalized
        .replaceFirst(
          RegExp(r'''import\s+'package:ai_project_shaper/main\.dart'\s+as\s+app;\s*'''),
          '$targetImport\n',
        )
        .replaceFirst(
          RegExp(r'''import\s+'\.\./main\.dart'\s+as\s+app;\s*'''),
          '$targetImport\n',
        )
        .replaceFirst(
          RegExp(r'''import\s+'\.\./lib/main\.dart'\s+as\s+app;\s*'''),
          '$targetImport\n',
        );
  }

  String _resolveTargetAppImport(String targetProjectRoot) {
    final packageName = _readPackageName(targetProjectRoot);
    if (packageName != null && packageName.isNotEmpty) {
      return "import 'package:$packageName/main.dart' as app;";
    }
    return "import '../lib/main.dart' as app;";
  }

  String? _readPackageName(String targetProjectRoot) {
    try {
      final pubspec = File('$targetProjectRoot/pubspec.yaml');
      if (!pubspec.existsSync()) return null;

      final lines = pubspec.readAsLinesSync();
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        if (!line.startsWith('name:')) continue;

        var value = line.substring('name:'.length).trim();
        if (value.isEmpty) return null;

        if ((value.startsWith("'") && value.endsWith("'")) ||
            (value.startsWith('"') && value.endsWith('"'))) {
          if (value.length >= 2) {
            value = value.substring(1, value.length - 1).trim();
          }
        }

        final isValid = RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(value);
        return isValid ? value : null;
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  static String _sanitizeRelative(String path) {
    final norm = path.replaceAll('\\', '/');
    final parts = norm.split('/').where((e) => e.trim().isNotEmpty).toList(growable: false);
    return parts.join('/');
  }

  static bool _isInsideRoot(String candidateAbsPath, String rootAbsPath) {
    final c = candidateAbsPath.replaceAll('\\', '/');
    final r = rootAbsPath.replaceAll('\\', '/');
    return c == r || c.startsWith('$r/');
  }
}
