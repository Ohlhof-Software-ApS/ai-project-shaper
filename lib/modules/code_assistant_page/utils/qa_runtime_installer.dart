import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_install_report.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_manifest_hash.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_template_registry.dart';

class QaRuntimeInstaller {
  final String templateProjectRoot;

  QaRuntimeInstaller({String? templateProjectRoot})
      : templateProjectRoot = (templateProjectRoot ?? currentGlobalEditorRootPath).trim();

  Future<QaRuntimeInstallReport> installRuntime({required String targetProjectRoot}) async {
    final startedAt = DateTime.now();
    final runId = startedAt.microsecondsSinceEpoch.toString();
    final entries = <QaRuntimeInstallEntry>[];

    final targetRootDir = Directory(targetProjectRoot).absolute;
    if (!await targetRootDir.exists()) {
      throw FileSystemException('Target root does not exist', targetRootDir.path);
    }

    final sourceRoot = await _resolveSourceRoot();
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
        if (!await sourceFile.exists()) {
          entries.add(QaRuntimeInstallEntry(
            targetRelativePath: targetRel,
            sourceDescriptor: sourceDescriptor,
            status: QaRuntimeInstallEntryStatus.failed,
            message: 'Template source missing',
          ));
          continue;
        }
        sourceBytes = await sourceFile.readAsBytes();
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
      'Expected folder: ${preferred.path}\n'
      'Runtime templates are resolved exclusively from '
      '"${QaRuntimeTemplateRegistry.templateSourceRootRelativePath}" under the tool root.\n'
      'Fix: create/restore this folder and place runtime template files there.\n'
      'Legacy fallback to "$kQaRuntimeTemplateRootRelativePath" is intentionally disabled.',
    );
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