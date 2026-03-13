import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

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

/// Metadata for one skipped task due to scope guard policy.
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

  String blockedAsMarkdown({String heading = 'Scoped write policy (skipped tasks)'}) {
    if (blocked.isEmpty) return '';

    final sb = StringBuffer()
      ..writeln('## $heading')
      ..writeln()
      ..writeln(
        'The following plan-origin tasks were skipped by the configured scoped write policy. '
        'Plan-task writes are only allowed inside the configured core project folder and only for configured file extensions.',
      )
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

class _ResolvedScopePolicy {
  final String coreFolder;
  final Set<String> allowedExtensions;

  const _ResolvedScopePolicy({
    required this.coreFolder,
    required this.allowedExtensions,
  });
}

/// Guard helper for implementation-plan task application.
///
/// Current policy:
/// - The target path must resolve *inside* configured coreProjectFolderName.
/// - The target file extension must be one of configured allowedFileExtensions.
/// - Empty/missing target paths are blocked.
class PlanHostScopeGuard {
  PlanHostScopeGuard._();

  static Future<PlanTaskFilterResult> filterPlanTasks({
    required List<String> tasks,
    required List<String> fileNames,
    required String projectRoot,
  }) async {
    final allowedTasks = <String>[];
    final allowedFileNames = <String>[];
    final blocked = <BlockedPlanTask>[];

    for (int i = 0; i < tasks.length; i++) {
      final task = tasks[i];
      final fileName = i < fileNames.length ? fileNames[i] : '';

      final decision = await inspectTargetPath(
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

  static Future<PlanTaskPathDecision> inspectTargetPath(
    String rawPath, {
    required String projectRoot,
  }) async {
    final policy = await _resolvePolicy(projectRoot);
    final trimmed = rawPath.trim();

    if (trimmed.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: '',
        reason:
            'Missing target path. Scoped plan-task writes require an explicit file inside "${policy.coreFolder}/" with an allowed extension (${_formatExtensions(policy.allowedExtensions)}).',
      );
    }

    final normalized = PersistantFileHelper.resolveProjectPath(
      trimmed,
      projectRoot: projectRoot,
    );

    final normTarget = _normalizeRelative(normalized);
    if (normTarget.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normalized,
        reason:
            'Target path could not be normalized into a safe relative file path. Scoped plan-task writes require files inside "${policy.coreFolder}/" with an allowed extension.',
      );
    }

    if (!_isInsideCoreFolder(normTarget, policy.coreFolder)) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target is outside configured core folder "${policy.coreFolder}/". Scoped plan-task writes are limited to that folder.',
      );
    }

    if (policy.allowedExtensions.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'No allowed file extensions are configured. Scoped plan-task writes are blocked until allowedFileExtensions is configured.',
      );
    }

    final ext = _extensionOf(normTarget);
    if (ext.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target has no file extension. Allowed extensions for scoped plan-task writes are: ${_formatExtensions(policy.allowedExtensions)}.',
      );
    }

    if (!policy.allowedExtensions.contains(ext)) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'File extension "$ext" is not allowed by scoped policy. Allowed extensions: ${_formatExtensions(policy.allowedExtensions)}.',
      );
    }

    return PlanTaskPathDecision(
      isBlocked: false,
      normalizedRelativePath: normTarget,
      reason:
          'Allowed: target is inside "${policy.coreFolder}/" and extension "$ext" is in allowedFileExtensions.',
    );
  }

  static Future<_ResolvedScopePolicy> _resolvePolicy(String projectRoot) async {
    String coreFolderRaw = '';
    List<String> allowedRaw = const [];

    try {
      final cfg = await ProjectConfig.loadFor(projectRoot);
      if (cfg != null) {
        coreFolderRaw = cfg.coreProjectFolderName.trim();
        allowedRaw = List<String>.from(cfg.allowedFileExtensions);
      }
    } catch (_) {
      // Ignore and continue with provider-based fallback.
    }

    if (coreFolderRaw.isEmpty) {
      try {
        final resolvedCorePath = await ProjectConfigProvider.getCoreProjectFolderPath(projectRoot);
        coreFolderRaw = _toProjectRelativePath(resolvedCorePath, projectRoot);
      } catch (_) {
        // Ignore, fallback below.
      }
    }

    if (allowedRaw.isEmpty) {
      try {
        allowedRaw = await ProjectConfigProvider.getAllowedFileExtensions(projectRoot);
      } catch (_) {
        // Ignore, fallback below.
      }
    }

    if (coreFolderRaw.trim().isEmpty) {
      coreFolderRaw = 'lib';
    }

    final normalizedCore = _normalizeRelative(
      PersistantFileHelper.resolveProjectPath(
        coreFolderRaw,
        projectRoot: projectRoot,
      ),
    );

    final core = normalizedCore.trim().isEmpty ? 'lib' : normalizedCore;
    final allowed = _normalizeExtensions(allowedRaw);

    return _ResolvedScopePolicy(coreFolder: core, allowedExtensions: allowed);
  }

  static String _toProjectRelativePath(String maybeAbsolutePath, String projectRoot) {
    var p = maybeAbsolutePath.replaceAll('\\', '/').trim();
    final root = projectRoot.replaceAll('\\', '/').trim();

    if (p.startsWith(root)) {
      p = p.substring(root.length);
      if (p.startsWith('/')) p = p.substring(1);
      return p;
    }

    return p;
  }

  static bool _isInsideCoreFolder(String targetRelPath, String coreFolder) {
    final target = _normalizeRelative(targetRelPath);
    final core = _normalizeRelative(coreFolder);
    if (target.isEmpty || core.isEmpty) return false;

    return target == core || target.startsWith('$core/');
  }

  static Set<String> _normalizeExtensions(List<String> extensions) {
    final out = <String>{};
    for (final raw in extensions) {
      var e = raw.trim().toLowerCase();
      if (e.isEmpty) continue;
      if (!e.startsWith('.')) e = '.$e';
      out.add(e);
    }
    return out;
  }

  static String _normalizeRelative(String value) {
    var v = value.replaceAll('\\', '/').trim();
    while (v.startsWith('/')) {
      v = v.substring(1);
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  static String _extensionOf(String relativePath) {
    final normalized = relativePath.toLowerCase();
    final slash = normalized.lastIndexOf('/');
    final name = slash == -1 ? normalized : normalized.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '';
    return name.substring(dot);
  }

  static String _formatExtensions(Set<String> exts) {
    if (exts.isEmpty) return '(none configured)';
    final ordered = exts.toList()..sort();
    return ordered.join(', ');
  }
}
//TODO Update plan task scope guard policy resolution to use scoped config, not root-only defaults. Add optional scope input support (`scopeFolderPath`) for filtering/inspection entry points and ensure policy resolution derives allowed extensions from effective scoped config for the active scope/core context. Keep target-path normalization and core-folder boundary enforcement, but make the computed policy reflect current scope selection/override behavior. Continue to block when allowed extension set is empty and keep clear block reasons.
//TODO Upgrade `PlanHostScopeGuard` to be scope-aware. Add optional `scopeFolderPath` to public APIs `filterPlanTasks(...)` and `inspectTargetPath(...)` and thread it through policy resolution. In `_resolvePolicy(...)`, derive allowed extensions and core-folder boundary from effective scoped config (provider APIs with scope), not root-only assumptions. Keep target path normalization/sanitization and core-boundary checks, keep blocking when allowed extension set is empty, and keep explicit human-readable block reasons. Update all in-repo callers (manual apply + orchestration/resume) to pass the active scope so blocked/allowed decisions match the currently selected scope context.
