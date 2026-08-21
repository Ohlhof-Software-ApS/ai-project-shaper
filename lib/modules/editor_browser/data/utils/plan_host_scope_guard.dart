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
        'Plan-task writes are only allowed inside the selected WRITABLE workflow scope folders '
        'and only for the file extensions allowed by the effective config of that specific scope. '
        'Read-only scopes never accept writes.',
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
  final ProjectConfigSnapshot snapshot;
  final String effectiveRootPath;
  final List<_ResolvedScopeWritePolicy> scopes;

  const _ResolvedScopePolicy({
    required this.snapshot,
    required this.effectiveRootPath,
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

  List<String> get scopeAbsPaths {
    return scopes.map((s) => s.absPath).toList(growable: false);
  }
}

class _ResolvedScopeWritePolicy {
  final String absPath;
  final String relPath;
  final Set<String> allowedExtensions;

  /// WP7: exact file names allowlisted for this scope.
  final Set<String> allowedFileNames;

  const _ResolvedScopeWritePolicy({
    required this.absPath,
    required this.relPath,
    required this.allowedExtensions,
    required this.allowedFileNames,
  });

  bool allowsFileName(String fileName) {
    final b = fileName.trim().toLowerCase();
    if (b.isEmpty) return false;

    for (final n in allowedFileNames) {
      if (n.toLowerCase() == b) return true;
    }

    return false;
  }
}

/// Guard helper for implementation-plan task application.
///
/// WP3 policy:
/// - All path math is anchored at the snapshot's effectiveRootPath.
/// - Only WRITABLE scopes are valid write targets; read-only scopes are
///   filtered out and produce an explicit "READ-ONLY" block reason.
/// - A target path must explicitly resolve inside one writable scope folder.
/// - Raw suspicious paths are blocked before sanitization.
/// - Extension policy is resolved per selected scope.
/// - Empty/missing paths and ambiguous bare filenames are blocked.
class PlanHostScopeGuard {
  PlanHostScopeGuard._();

  static Future<PlanTaskFilterResult> filterPlanTasks({
    required List<String> tasks,
    required List<String> fileNames,
    required String projectRoot,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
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
        configSnapshot: configSnapshot,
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
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final trimmed = rawPath.trim();

    _ResolvedScopePolicy policy;
    try {
      policy = await _resolvePolicy(
        projectRoot,
        scopeFolderPaths: scopeFolderPaths,
        configSnapshot: configSnapshot,
      );
    } catch (e) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: _displayOnlyUnsafePreview(rawPath, projectRoot: projectRoot),
        reason: 'Scoped write policy could not be resolved: $e',
      );
    }

    if (trimmed.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: '',
        reason:
            'Missing target path. Plan-task writes require an explicit file inside one of the writable scope folders (${_formatScopes(policy.scopeLabels)}) with an allowed extension (${_formatExtensions(policy.allAllowedExtensions)}) or allowlisted file name.',
      );
    }

    final strictDecision = PersistantFileHelper.inspectStrictInsideScopes(
      trimmed,
      projectRoot: policy.effectiveRootPath,
      scopeFolderPaths: policy.scopeAbsPaths,
      allowPlanningMetaFiles: false,
    );

    if (!strictDecision.isAllowed) {
      final previewRel = strictDecision.normalizedRelativePath.trim().isNotEmpty
          ? strictDecision.normalizedRelativePath
          : _displayOnlyUnsafePreview(trimmed, projectRoot: policy.effectiveRootPath);

      final readOnlyHint = _readOnlyHintFor(policy, previewRel);

      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: strictDecision.normalizedRelativePath,
        reason:
            '${strictDecision.reason}$readOnlyHint Writable scopes: ${_formatScopes(policy.scopeLabels)}. Allowed extensions: ${_formatExtensions(policy.allAllowedExtensions)}.',
      );
    }

    final normTarget = strictDecision.normalizedRelativePath;

    if (normTarget.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target path could not be normalized into a safe project-relative file path. Writable scopes: ${_formatScopes(policy.scopeLabels)}.',
      );
    }

    final matchingScope = _matchingScopeForTarget(normTarget, policy.scopes);

    if (matchingScope == null) {
      final readOnlyHint = _readOnlyHintFor(policy, normTarget);

      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target is outside the writable scope folders ${_formatScopes(policy.scopeLabels)}.$readOnlyHint Use an explicit path beginning with one of those scope folders.',
      );
    }

    // WP7: exact-name allowlist handling.
    final baseName = _baseNameOf(normTarget);

    if (matchingScope.allowsFileName(baseName)) {
      if (baseName.startsWith('.')) {
        return PlanTaskPathDecision(
          isBlocked: true,
          normalizedRelativePath: normTarget,
          reason:
              'File name "$baseName" is allowlisted for scope "${matchingScope.relPath}", but dot-named files are always read-only context and never accept task writes.',
        );
      }

      return PlanTaskPathDecision(
        isBlocked: false,
        normalizedRelativePath: normTarget,
        reason:
            'Allowed: file name "$baseName" is explicitly allowlisted for writable scope "${matchingScope.relPath}".',
      );
    }

    if (matchingScope.allowedExtensions.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'No allowed file extensions are configured for selected scope "${matchingScope.relPath}" and "$baseName" is not in its allowedFileNames.',
      );
    }

    final ext = _extensionOf(normTarget);

    if (ext.isEmpty) {
      return PlanTaskPathDecision(
        isBlocked: true,
        normalizedRelativePath: normTarget,
        reason:
            'Target has no file extension and "$baseName" is not an allowlisted file name for scope "${matchingScope.relPath}". Allowed extensions: ${_formatExtensions(matchingScope.allowedExtensions)}.',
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
          'Allowed: target is inside writable scope "${matchingScope.relPath}" and extension "$ext" is allowed for that scope.',
    );
  }

  /// WP3: when a target matches a READ-ONLY scope in the snapshot, produce a
  /// dedicated hint instead of only "outside scopes".
  static String _readOnlyHintFor(_ResolvedScopePolicy policy, String relPath) {
    if (relPath.trim().isEmpty) return '';

    final match = policy.snapshot.matchingFolderPolicyForRelativePath(relPath);
    if (match != null && match.isReadOnly) {
      return ' Target is inside READ-ONLY scope "${match.folderRelPath}"; read-only scopes never accept writes.';
    }

    return '';
  }

  static Future<_ResolvedScopePolicy> _resolvePolicy(
    String projectRoot, {
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final effectiveSnapshot =
        configSnapshot ?? await ProjectConfigProvider.resolveActiveConfigSnapshot(projectRoot);

    final effRoot = _normalizePath(effectiveSnapshot.effectiveRootPath);

    final requestedScopes = <String>[];

    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      requestedScopes.addAll(scopeFolderPaths);
    } else {
      requestedScopes.addAll(effectiveSnapshot.activeWriteFolderAbsPaths);
    }

    if (requestedScopes.isEmpty) {
      throw ProjectConfigException(
        'No writable scope folders are available in config "${effectiveSnapshot.configName}". '
        'Read-only scopes never accept plan-task writes.',
      );
    }

    final scopes = <_ResolvedScopeWritePolicy>[];
    final seen = <String>{};

    for (final rawScope in requestedScopes) {
      final abs = _scopeToAbsolute(rawScope, effRoot);
      final rel = _normalizeRelative(_toProjectRelativePath(abs, effRoot));

      final policy = effectiveSnapshot.matchingFolderPolicyForAbsolutePath(abs) ??
          effectiveSnapshot.matchingFolderPolicyForRelativePath(rel);

      if (policy == null) {
        throw ProjectConfigException(
          'Scope "$rawScope" is outside configured folders of active snapshot "${effectiveSnapshot.configName}".',
        );
      }

      // Defensively drop read-only scopes even when passed explicitly.
      if (policy.isReadOnly) continue;

      final allowed = _normalizeExtensions(policy.effectiveAllowedFileExtensions);

      // WP7: a scope may be names-only (no extensions).
      if (allowed.isEmpty && policy.effectiveAllowedFileNames.isEmpty) {
        throw ProjectConfigException(
          'No allowed file extensions or file names configured for scope "$rel".',
        );
      }

      if (!seen.add(rel)) continue;

      scopes.add(
        _ResolvedScopeWritePolicy(
          absPath: abs,
          relPath: rel,
          allowedExtensions: allowed,
          allowedFileNames: policy.effectiveAllowedFileNames,
        ),
      );
    }

    if (scopes.isEmpty) {
      throw ProjectConfigException(
        'Only read-only scopes were available/requested; no writable scope policies could be resolved '
        'for config "${effectiveSnapshot.configName}".',
      );
    }

    return _ResolvedScopePolicy(
      snapshot: effectiveSnapshot,
      effectiveRootPath: effRoot,
      scopes: scopes,
    );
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

  static String _displayOnlyUnsafePreview(
    String rawPath, {
    required String projectRoot,
  }) {
    final root = _normalizePath(projectRoot);
    var p = rawPath.replaceAll('\\', '/').trim();

    if (p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
    } else if (p == root) {
      p = '';
    }

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    return _normalizeRelative(p);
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

  static String _baseNameOf(String relativePath) {
    final norm = relativePath.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static String _formatExtensions(Set<String> exts) {
    if (exts.isEmpty) return '(none configured)';

    final ordered = exts.toList()..sort();
    return ordered.join(', ');
  }

  static String _formatScopes(List<String> scopes) {
    if (scopes.isEmpty) return '(none)';

    final ordered = scopes.toList()..sort();
    return ordered.map((s) => '"$s"').join(', ');
  }
}
