import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

/// WP5: single shared builder for the auto-warn confirmation dialog content.
///
/// This is the user's primary safety window before any AI run touches files,
/// so it must be unambiguous about:
/// - which config/effective root is active (workspace vs legacy),
/// - which scopes are writable vs READ-ONLY and which project owns them,
/// - which git repositories participate (once resolved at git preflight),
/// - exactly which files are attached to the prompt.
class AutoWarnDebugBuilder {
  AutoWarnDebugBuilder._();

  static String build({
    required String phaseLabel,
    required String anchorRootPath,
    required ProjectConfigSnapshot? snapshot,
    required List<String> scopeFolderPaths,
    required List<ProjectFile> projectFiles,
  }) {
    final root = _norm(anchorRootPath);
    final effRoot = snapshot != null ? _norm(snapshot.effectiveRootPath) : root;

    final files = projectFiles.map((e) => e.filePath).toList()..sort();
    final selectedScopeLabels = scopeFolderPaths.map((p) => _rel(p, effRoot)).toList()..sort();

    final readOnlyFileCount = projectFiles.where((f) => f.isReadOnly).length;

    final sb = StringBuffer()..writeln('Phase: $phaseLabel');

    if (snapshot != null) {
      sb
        ..writeln('Active Config: ${snapshot.configName}')
        ..writeln('Config File: ${_rel(snapshot.configFilePath, root)}')
        ..writeln('Workspace mode: ${snapshot.isWorkspaceMode ? 'YES (cross-project)' : 'no'}')
        ..writeln('Effective Root: $effRoot');
    }

    sb.writeln('Project Root (anchor): $root');

    final repoRoots = GitWorkflowContext.instance.getRepoRootsForAnchor(root);
    if (repoRoots.isNotEmpty) {
      sb.writeln('Participating git repos (${repoRoots.length}):');
      for (final r in repoRoots) {
        sb.writeln('- $r');
      }
    } else {
      sb.writeln('Participating git repos: (not resolved yet — resolved at git preflight)');
    }

    sb
      ..writeln()
      ..writeln('Selected / applied core folders (${selectedScopeLabels.length}):');

    for (final scope in selectedScopeLabels) {
      sb.writeln('- $scope');
    }

    if (snapshot != null) {
      sb
        ..writeln()
        ..writeln('Folder policies (${snapshot.folderPolicies.length}) '
            '[writable: ${snapshot.writeFolderPolicies.length}, '
            'read-only: ${snapshot.readOnlyFolderPolicies.length}]:');

      for (final policy in snapshot.folderPolicies) {
        final allowed = policy.effectiveAllowedFileExtensions.toList()..sort();

        sb
          ..writeln(
              '- Folder: ${policy.folderRelPath}${policy.isReadOnly ? '  [READ-ONLY]' : '  [writable]'}')
          ..writeln('  Owner project: ${_basename(policy.ownerProjectRootPath)}')
          ..writeln('  Absolute: ${policy.folderAbsPath}')
          ..writeln('  Allowed extensions: ${allowed.isEmpty ? '(none)' : allowed.join(', ')}')
          ..writeln(
              '  Allowed file names: ${policy.effectiveAllowedFileNames.isEmpty ? '(none)' : (policy.effectiveAllowedFileNames.toList()..sort()).join(', ')}')
          ..writeln('  Extension source: ${_rel(policy.allowedFileExtensionsSourcePath, effRoot)}')
          ..writeln(
              '  Additional instructions source: ${_rel(policy.additionalAiInstructionsSourcePath, effRoot)}');
      }
    }

    sb
      ..writeln()
      ..writeln('Attached snapshot files (${files.length}, $readOnlyFileCount read-only):');

    for (final file in files) {
      sb.writeln('- $file');
    }

    return sb.toString();
  }

  static String _rel(String path, String rootPath) {
    final root = _norm(rootPath);
    final p = _norm(path);

    if (p == root) return '.';
    if (p.startsWith('$root/')) return p.substring(root.length + 1);

    return p;
  }

  static String _basename(String path) {
    final norm = _norm(path);
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static String _norm(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
