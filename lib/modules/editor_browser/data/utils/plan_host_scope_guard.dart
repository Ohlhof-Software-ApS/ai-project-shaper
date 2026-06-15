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
  final List<String> coreFolders;
  final Set<String> allowedExtensions;

  const _ResolvedScopePolicy({
    required this.coreFolders,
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
    List<String>? scopeFolderPaths,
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
        scopeFolderPaths: scopeFolderPaths,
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
    List<String>? scopeFolderPaths,
  }) async {
    final policy = await _resolvePolicy(
      projectRoot,
      scopeFolderPaths: scopeFolderPaths,
    );
    final trimmed = rawPath.trim();

    if (trimmed.isEmpty) {
      final foldersStr = policy.coreFolders.map((f) => '"$f/"').join(', ');
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: '',
        reason:
            'Missing target path. Scoped plan-task writes require an explicit file inside $foldersStr with an allowed extension (${_formatExtensions(policy.allowedExtensions)}).',
      );
    }

    final normalized = PersistantFileHelper.resolveProjectPath(
      trimmed,
      projectRoot: projectRoot,
    );

    final normTarget = _normalizeRelative(normalized);
    if (normTarget.isEmpty) {
      final foldersStr = policy.coreFolders.map((f) => '"$f/"').join(', ');
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normalized,
        reason:
            'Target path could not be normalized into a safe relative file path. Scoped plan-task writes require files inside $foldersStr with an allowed extension.',
      );
    }

    bool insideAny = false;
    for (final folder in policy.coreFolders) {
      if (_isInsideCoreFolder(normTarget, folder)) {
        insideAny = true;
        break;
      }
    }

    if (!insideAny) {
      final foldersStr = policy.coreFolders.map((f) => '"$f/"').join(', ');
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target is outside configured core folders $foldersStr. Scoped plan-task writes are limited to those folders.',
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

    final foldersStr = policy.coreFolders.map((f) => '"$f/"').join(', ');
    return PlanTaskPathDecision(
      isBlocked: false,
      normalizedRelativePath: normTarget,
      reason: 'Allowed: target is inside $foldersStr and extension "$ext" is in allowedFileExtensions.',
    );
  }

  static Future<_ResolvedScopePolicy> _resolvePolicy(
    String projectRoot, {
    List<String>? scopeFolderPaths,
  }) async {
    List<String> coreFoldersRaw = [];
    List<String> allowedRaw = const [];

    try {
      final primaryScope =
          (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) ? scopeFolderPaths.first : null;
      final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
        projectRoot,
        scopeFolderPath: primaryScope,
      );
      allowedRaw = List<String>.from(resolved.effectiveAllowedFileExtensions);

      if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
        for (final scope in scopeFolderPaths) {
          coreFoldersRaw.add(_toProjectRelativePath(scope, projectRoot));
        }
      } else {
        final coreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
          projectRoot,
          scopeFolderPath: primaryScope,
        );
        var fallback = _toProjectRelativePath(coreAbs, projectRoot);
        if (fallback.trim().isEmpty) {
          fallback = resolved.coreProjectFolderName.trim();
        }
        coreFoldersRaw.add(fallback);
      }
    } catch (_) {
      // Keep deterministic fallback below.
    }

    if (coreFoldersRaw.isEmpty || coreFoldersRaw.every((f) => f.trim().isEmpty)) {
      coreFoldersRaw = ['lib'];
    }

    final normalizedCores = <String>[];
    for (final raw in coreFoldersRaw) {
      final nCore = _normalizeRelative(
        PersistantFileHelper.resolveProjectPath(
          raw,
          projectRoot: projectRoot,
        ),
      );
      normalizedCores.add(nCore.trim().isEmpty ? 'lib' : nCore);
    }

    final allowed = _normalizeExtensions(allowedRaw);

    return _ResolvedScopePolicy(coreFolders: normalizedCores, allowedExtensions: allowed);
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
