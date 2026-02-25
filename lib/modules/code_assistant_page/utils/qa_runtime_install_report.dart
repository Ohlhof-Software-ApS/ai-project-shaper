import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

enum QaRuntimeInstallEntryStatus {
  created,
  updated,
  skipped,
  failed,
}

class QaRuntimeInstallEntry {
  final String targetRelativePath;
  final String sourceDescriptor;
  final QaRuntimeInstallEntryStatus status;
  final String? previousHash;
  final String? nextHash;
  final String? message;

  const QaRuntimeInstallEntry({
    required this.targetRelativePath,
    required this.sourceDescriptor,
    required this.status,
    this.previousHash,
    this.nextHash,
    this.message,
  });

  Map<String, dynamic> toJson() => {
        'targetRelativePath': targetRelativePath,
        'sourceDescriptor': sourceDescriptor,
        'status': status.name,
        'previousHash': previousHash,
        'nextHash': nextHash,
        'message': message,
      };
}

class QaRuntimeInstallReport {
  final String runId;
  final String runtimeVersion;
  final String targetRoot;
  final DateTime startedAt;
  final DateTime finishedAt;
  final String manifestPath;
  final String manifestDigest;
  final List<QaRuntimeInstallEntry> entries;

  const QaRuntimeInstallReport({
    required this.runId,
    required this.runtimeVersion,
    required this.targetRoot,
    required this.startedAt,
    required this.finishedAt,
    required this.manifestPath,
    required this.manifestDigest,
    required this.entries,
  });

  int get createdCount => entries.where((e) => e.status == QaRuntimeInstallEntryStatus.created).length;
  int get updatedCount => entries.where((e) => e.status == QaRuntimeInstallEntryStatus.updated).length;
  int get skippedCount => entries.where((e) => e.status == QaRuntimeInstallEntryStatus.skipped).length;
  int get failedCount => entries.where((e) => e.status == QaRuntimeInstallEntryStatus.failed).length;

  bool get hasFailures => failedCount > 0;

  Map<String, dynamic> toJson() => {
        'runId': runId,
        'runtimeVersion': runtimeVersion,
        'targetRoot': targetRoot,
        'startedAt': startedAt.toIso8601String(),
        'finishedAt': finishedAt.toIso8601String(),
        'manifestPath': manifestPath,
        'manifestDigest': manifestDigest,
        'summary': {
          'created': createdCount,
          'updated': updatedCount,
          'skipped': skippedCount,
          'failed': failedCount,
        },
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# QA Runtime Install Report')
      ..writeln()
      ..writeln('- Run ID: $runId')
      ..writeln('- Runtime Version: $runtimeVersion')
      ..writeln('- Target Root: $targetRoot')
      ..writeln('- Started: ${startedAt.toIso8601String()}')
      ..writeln('- Finished: ${finishedAt.toIso8601String()}')
      ..writeln('- Manifest: $manifestPath')
      ..writeln('- Manifest Digest: $manifestDigest')
      ..writeln()
      ..writeln('## Summary')
      ..writeln('- Created: $createdCount')
      ..writeln('- Updated: $updatedCount')
      ..writeln('- Skipped: $skippedCount')
      ..writeln('- Failed: $failedCount')
      ..writeln()
      ..writeln('## Entries');

    for (final e in entries) {
      sb.writeln('- `${e.targetRelativePath}` → **${e.status.name.toUpperCase()}**');
      sb.writeln('  - source: `${e.sourceDescriptor}`');
      if ((e.previousHash ?? '').isNotEmpty) sb.writeln('  - previous hash: `${e.previousHash}`');
      if ((e.nextHash ?? '').isNotEmpty) sb.writeln('  - next hash: `${e.nextHash}`');
      if ((e.message ?? '').isNotEmpty) sb.writeln('  - note: ${e.message}');
    }

    return sb.toString();
  }
}

class QaRuntimeInstallResult extends PersistableResult {
  final QaRuntimeInstallReport report;

  QaRuntimeInstallResult({
    required this.report,
    required super.commitMessage,
  });

  @override
  Map<String, String> filesToPersist() {
    final folder = '$kPlanningMetaDir/qa_runtime_install_${report.runId}';
    return {
      '$folder/report.md': report.toMarkdown(),
      '$folder/report.json': const JsonEncoder.withIndent('  ').convert(report.toJson()),
    };
  }
}
