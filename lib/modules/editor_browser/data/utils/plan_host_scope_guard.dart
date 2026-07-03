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
        'The following plan-origin tasks were skipped by the scoped write policy. '
        'Plan-task writes are only allowed inside the selected workflow scope folders '
        'and only for the file extensions allowed by the effective config of that specific scope.',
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
  final List<_ResolvedScopeWritePolicy> scopes;

  const _ResolvedScopePolicy({
    required this.scopes,
  });

  Set<String> get allAllowedExtensions {
    final out = <String>{};
    for (final scope in scopes) {
      out.addAll(scope.allowedExtensions);
    }
    return out;
  }

  List<String> get scopeLabels {
    return scopes.map((s) => s.relPath.isEmpty ? '.' : s.relPath).toList(growable: false);
  }
}

class _ResolvedScopeWritePolicy {
  final String absPath;
  final String relPath;
  final Set<String> allowedExtensions;

  const _ResolvedScopeWritePolicy({
    required this.absPath,
    required this.relPath,
    required this.allowedExtensions,
  });
}

/// Guard helper for implementation-plan task application.
///
/// Policy:
/// - A target path must explicitly resolve inside one selected scope folder.
/// - Extension policy is resolved per selected scope, not from the first scope.
/// - Empty/missing paths are blocked.
/// - Ambiguous bare filenames like `types.ts` are blocked instead of being
///   silently mapped to the first selected scope.
/// - Suspicious nested selected-scope paths like
///   `bin/ohlhof_software_ai_designer/src/App.tsx` are blocked.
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
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: '',
        reason:
            'Missing target path. Plan-task writes require an explicit file inside one of the selected scope folders (${_formatScopes(policy.scopeLabels)}) with an allowed extension (${_formatExtensions(policy.allAllowedExtensions)}).',
      );
    }

    final normTarget = _normalizeTargetToProjectRelative(
      trimmed,
      projectRoot: projectRoot,
    );

    if (normTarget.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target path could not be normalized into a safe project-relative file path. Selected scopes: ${_formatScopes(policy.scopeLabels)}.',
      );
    }

    final nestedScope = _nestedSelectedScopeInsideAnother(
      relPath: normTarget,
      selectedScopeRelPaths: policy.scopes.map((s) => s.relPath).toList(growable: false),
    );

    if (nestedScope != null) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Suspicious nested selected-scope path. The path appears to nest selected scope "$nestedScope" inside another selected scope. This is usually an AI path hallucination and is blocked instead of being silently written.',
      );
    }

    final matchingScope = _matchingScopeForTarget(normTarget, policy.scopes);

    if (matchingScope == null) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target is outside the selected scope folders ${_formatScopes(policy.scopeLabels)}. Use an explicit path beginning with one of those scope folders.',
      );
    }

    if (matchingScope.allowedExtensions.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason: 'No allowed file extensions are configured for selected scope "${matchingScope.relPath}".',
      );
    }

    final ext = _extensionOf(normTarget);

    if (ext.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target has no file extension. Allowed extensions for scope "${matchingScope.relPath}" are: ${_formatExtensions(matchingScope.allowedExtensions)}.',
      );
    }

    if (!matchingScope.allowedExtensions.contains(ext)) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'File extension "$ext" is not allowed in selected scope "${matchingScope.relPath}". Allowed extensions for this scope: ${_formatExtensions(matchingScope.allowedExtensions)}.',
      );
    }

    return PlanTaskPathDecision(
      isBlocked: false,
      normalizedRelativePath: normTarget,
      reason:
          'Allowed: target is inside selected scope "${matchingScope.relPath}" and extension "$ext" is allowed for that scope.',
    );
  }

  static Future<_ResolvedScopePolicy> _resolvePolicy(
    String projectRoot, {
    List<String>? scopeFolderPaths,
  }) async {
    final scopes = <_ResolvedScopeWritePolicy>[];

    try {
      if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
        for (final rawScope in scopeFolderPaths) {
          final abs = _scopeToAbsolute(rawScope, projectRoot);
          final rel = _toProjectRelativePath(abs, projectRoot);

          final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
            projectRoot,
            scopeFolderPath: abs,
          );

          scopes.add(
            _ResolvedScopeWritePolicy(
              absPath: abs,
              relPath: _normalizeRelative(rel),
              allowedExtensions: _normalizeExtensions(resolved.effectiveAllowedFileExtensions),
            ),
          );
        }
      } else {
        final coreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
          projectRoot,
          scopeFolderPath: null,
          useOverrideCoreFolder: false,
        );

        final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
          projectRoot,
          scopeFolderPath: coreAbs,
        );

        scopes.add(
          _ResolvedScopeWritePolicy(
            absPath: _normalizePath(coreAbs),
            relPath: _normalizeRelative(_toProjectRelativePath(coreAbs, projectRoot)),
            allowedExtensions: _normalizeExtensions(resolved.effectiveAllowedFileExtensions),
          ),
        );
      }
    } catch (_) {
      // deterministic fallback below
    }

    if (scopes.isEmpty) {
      scopes.add(
        const _ResolvedScopeWritePolicy(
          absPath: 'lib',
          relPath: 'lib',
          allowedExtensions: <String>{},
        ),
      );
    }

    return _ResolvedScopePolicy(scopes: scopes);
  }

  static _ResolvedScopeWritePolicy? _matchingScopeForTarget(
    String targetRelPath,
    List<_ResolvedScopeWritePolicy> scopes,
  ) {
    final matches = scopes.where((s) => _isInsideScope(targetRelPath, s.relPath)).toList(growable: false)
      ..sort((a, b) => b.relPath.length.compareTo(a.relPath.length));

    if (matches.isEmpty) return null;
    return matches.first;
  }

  static bool _isInsideScope(String targetRelPath, String scopeRelPath) {
    final target = _normalizeRelative(targetRelPath);
    final scope = _normalizeRelative(scopeRelPath);

    if (target.isEmpty) return false;
    if (scope.isEmpty) return true;

    return target == scope || target.startsWith('$scope/');
  }

  static String? _nestedSelectedScopeInsideAnother({
    required String relPath,
    required List<String> selectedScopeRelPaths,
  }) {
    final rel = _normalizeRelative(relPath);
    final scopes = selectedScopeRelPaths.map(_normalizeRelative).where((s) => s.isNotEmpty).toList();

    for (final outer in scopes) {
      if (!_isInsideScope(rel, outer)) continue;

      final tail = rel == outer ? '' : rel.substring(outer.length + 1);
      if (tail.isEmpty) continue;

      for (final inner in scopes) {
        if (inner == outer) continue;

        if (tail == inner || tail.startsWith('$inner/')) {
          return inner;
        }
      }
    }

    return null;
  }

  static String _normalizeTargetToProjectRelative(
    String rawPath, {
    required String projectRoot,
  }) {
    final root = _normalizePath(projectRoot);
    var p = rawPath.replaceAll('\\', '/').trim();

    if (p.startsWith('./')) {
      p = p.substring(2);
    }

    if (p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
    } else if (p == root) {
      p = '';
    }

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    return _normalizeRelative(
      PersistantFileHelper.sanitizeRelativePath(p),
    );
  }

  static String _scopeToAbsolute(String rawScope, String projectRoot) {
    final root = _normalizePath(projectRoot);
    var scope = _normalizePath(rawScope);

    if (!_isAbsolutePath(scope)) {
      scope = _normalizePath('$root/$scope');
    }

    return scope;
  }

  static String _toProjectRelativePath(String maybeAbsolutePath, String projectRoot) {
    var p = _normalizePath(maybeAbsolutePath);
    final root = _normalizePath(projectRoot);

    if (p == root) return '';
    if (p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
      return p;
    }

    return p;
  }

  static Set<String> _normalizeExtensions(Iterable<String> extensions) {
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

    while (v.endsWith('/') && v.length > 1) {
      v = v.substring(0, v.length - 1);
    }

    return v;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }

  static bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }

  static String _extensionOf(String relativePath) {
    final normalized = relativePath.toLowerCase().replaceAll('\\', '/');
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

  static String _formatScopes(List<String> scopes) {
    if (scopes.isEmpty) return '(none)';
    final ordered = scopes.toList()..sort();
    return ordered.map((s) => '"$s/"').join(', ');
  }
}
//TODO Make `PlanHostScopeGuard` use config snapshot folder policies and fail closed. Add overloads/parameters that accept `ProjectConfigSnapshot` and derive selected folder rel paths plus allowed extensions from it. Remove the hardcoded fallback policy for `lib` and any behavior that allows writes when no scopes/config are available. A task target must normalize to a project-relative path that starts with one configured folder, including nested folder paths like `lib/module_1`; tasks for `lib/module_3`, `bin`, `test`, `testing_playground`, or bare filenames outside the configured list must be blocked. Extension checks must use the matching configured folder’s effective extension set. Blocked markdown/messages must include config name, active folder list, normalized path, and reason.
