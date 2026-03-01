import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

/// Decision for a single target path in plan-task application.
class PlanTaskPathDecision {
  final bool isBlocked;
  final String normalizedRelativePath;
  final String reason;

  const PlanTaskPathDecision({
    required this.isBlocked,
    required this.normalizedRelativePath,
    required this.reason,
  });
}

/// Metadata for one skipped task due to host-scope guard.
class BlockedPlanTask {
  final int index;
  final String task;
  final String rawFileName;
  final String normalizedRelativePath;
  final String reason;

  const BlockedPlanTask({
    required this.index,
    required this.task,
    required this.rawFileName,
    required this.normalizedRelativePath,
    required this.reason,
  });
}

/// Filtering result for plan-task application.
class PlanTaskFilterResult {
  final List<String> allowedTasks;
  final List<String> allowedFileNames;
  final List<BlockedPlanTask> blocked;

  const PlanTaskFilterResult({
    required this.allowedTasks,
    required this.allowedFileNames,
    required this.blocked,
  });

  bool get hasAllowed => allowedTasks.isNotEmpty;
  bool get hasBlocked => blocked.isNotEmpty;

  String blockedAsMarkdown({String heading = 'Host-scope guard (skipped tasks)'}) {
    if (blocked.isEmpty) return '';

    final sb = StringBuffer()
      ..writeln('## $heading')
      ..writeln()
      ..writeln(
          'The following plan-origin tasks were skipped to protect host-scope test surfaces (`test/` and root `integration_test/`) during implementation-plan flow:')
      ..writeln();

    for (final item in blocked) {
      final raw = item.rawFileName.trim().isEmpty ? '(missing file label)' : item.rawFileName;
      sb.writeln('- #${item.index + 1}');
      sb.writeln('  - target: `$raw`');
      sb.writeln('  - normalized: `${item.normalizedRelativePath}`');
      sb.writeln('  - reason: ${item.reason}');
      sb.writeln('  - task: ${item.task}');
    }

    return sb.toString().trimRight();
  }
}

/// Guard helper for implementation-plan task application.
///
/// Scope:
/// - Blocks writes to project-root `test/` and `integration_test/` paths.
/// - Designed for implementation-plan flows only.
/// - Must not be used in QA flows that legitimately modify test files.
class PlanHostScopeGuard {
  PlanHostScopeGuard._();

  static PlanTaskFilterResult filterPlanTasks({
    required List<String> tasks,
    required List<String> fileNames,
    required String projectRoot,
  }) {
    final allowedTasks = <String>[];
    final allowedFileNames = <String>[];
    final blocked = <BlockedPlanTask>[];

    for (int i = 0; i < tasks.length; i++) {
      final task = tasks[i];
      final fileName = i < fileNames.length ? fileNames[i] : '';

      final decision = inspectTargetPath(
        fileName,
        projectRoot: projectRoot,
      );

      if (decision.isBlocked) {
        blocked.add(
          BlockedPlanTask(
            index: i,
            task: task,
            rawFileName: fileName,
            normalizedRelativePath: decision.normalizedRelativePath,
            reason: decision.reason,
          ),
        );
        continue;
      }

      allowedTasks.add(task);
      allowedFileNames.add(fileName);
    }

    return PlanTaskFilterResult(
      allowedTasks: allowedTasks,
      allowedFileNames: allowedFileNames,
      blocked: blocked,
    );
  }

  static PlanTaskPathDecision inspectTargetPath(
    String rawPath, {
    required String projectRoot,
  }) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      return const PlanTaskPathDecision(
        isBlocked: false,
        normalizedRelativePath: '',
        reason: 'No explicit target path provided.',
      );
    }

    final normalized = PersistantFileHelper.resolveProjectPath(
      trimmed,
      projectRoot: projectRoot,
    );

    final lower = normalized.toLowerCase().replaceAll('\\', '/');

    if (lower == 'test' || lower.startsWith('test/')) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normalized,
        reason:
            'Target resolves to project-root test/ which is disallowed for implementation-plan task application.',
      );
    }

    if (lower == 'integration_test' || lower.startsWith('integration_test/')) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normalized,
        reason:
            'Target resolves to project-root integration_test/ which is disallowed for implementation-plan task application.',
      );
    }

    if (lower.contains('read_only')) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normalized,
        reason:
            'Target resolves to a read_only folder which is disallowed for implementation-plan task application.',
      );
    }

    return PlanTaskPathDecision(
      isBlocked: false,
      normalizedRelativePath: normalized,
      reason: 'Allowed target path.',
    );
  }
}
