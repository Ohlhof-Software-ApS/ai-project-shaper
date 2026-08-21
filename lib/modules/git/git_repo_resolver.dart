import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';

class GitRepoResolveException implements Exception {
  final String message;
  const GitRepoResolveException(this.message);

  @override
  String toString() => message;
}

/// WP4: Resolves the git repositories participating in an orchestration run.
///
/// Policy:
/// - Every WRITE scope must live inside a git repository (fail loud otherwise).
/// - Read-only scopes are ignored entirely by git lifecycle.
/// - Repo roots are resolved via `git -C <scope> rev-parse --show-toplevel`,
///   which also handles projects living as subfolders of a larger repo.
class GitRepoResolver {
  GitRepoResolver._();

  /// Resolves the deduplicated set of repo roots for all write scopes of
  /// [snapshot]. Order is deterministic: the anchor project's repo first,
  /// remaining repos sorted alphabetically.
  static Future<List<String>> resolveWriteRepoRoots({
    required ProjectConfigSnapshot snapshot,
    GitClient git = const GitClient(),
  }) async {
    final writePolicies = snapshot.writeFolderPolicies;

    if (writePolicies.isEmpty) {
      throw GitRepoResolveException(
        'Config snapshot "${snapshot.configName}" has no writable scopes. '
        'Git orchestration requires at least one non-readOnly scope.',
      );
    }

    final repoRoots = <String>[];
    final seen = <String>{};

    for (final policy in writePolicies) {
      final repoRoot = await repoRootForPath(policy.folderAbsPath, git: git);

      if (repoRoot == null) {
        throw GitRepoResolveException(
          'Write scope "${policy.folderRelPath}" (${policy.folderAbsPath}) is not inside a git repository. '
          'Initialize git for the owning project, or mark this scope as read-only (e.g. "@project/...").',
        );
      }

      if (seen.add(repoRoot)) {
        repoRoots.add(repoRoot);
      }
    }

    final anchor = _normalizePath(snapshot.projectRootPath);

    repoRoots.sort((a, b) {
      final aIsAnchor = _repoContainsPath(a, anchor) ? 0 : 1;
      final bIsAnchor = _repoContainsPath(b, anchor) ? 0 : 1;
      if (aIsAnchor != bIsAnchor) return aIsAnchor - bIsAnchor;
      return a.compareTo(b);
    });

    return repoRoots;
  }

  /// Returns the git repo root containing [path], or null when [path] is not
  /// inside a git work tree.
  static Future<String?> repoRootForPath(
    String path, {
    GitClient git = const GitClient(),
  }) async {
    try {
      final res = await git.run(
        ['rev-parse', '--show-toplevel'],
        workingDirectory: path,
      );

      if (!res.isSuccess) return null;

      final out = res.stdout.trim();
      if (out.isEmpty) return null;

      return _normalizePath(out);
    } catch (_) {
      return null;
    }
  }

  /// Longest-match lookup: which of [repoRoots] contains [path]?
  static String? repoRootContaining(String path, List<String> repoRoots) {
    final p = _normalizePath(path);
    String? best;

    for (final raw in repoRoots) {
      final repo = _normalizePath(raw);
      if (p == repo || p.startsWith('$repo/')) {
        if (best == null || repo.length > best.length) {
          best = repo;
        }
      }
    }

    return best;
  }

  static bool _repoContainsPath(String repoRoot, String path) {
    final repo = _normalizePath(repoRoot);
    final p = _normalizePath(path);
    return p == repo || p.startsWith('$repo/');
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
