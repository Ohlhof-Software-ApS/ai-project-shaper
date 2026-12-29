import 'package:ai_project_shaper/modules/git/git_client.dart';

/// Shaper 2.0 / WP6: the two git lookups the Build flow needs.
///
/// - [repoRootForPath]: `git rev-parse --show-toplevel` for a directory, so
///   commit-per-WP can group written files by the repo that owns them (also
///   handles projects living as subfolders of a larger repo).
/// - [repoRootContaining]: longest-match lookup within a known set of roots.
///
/// The orchestration-era branch/merge lifecycle is gone; auto-run commits
/// straight to the current branch.
class GitRepoResolver {
  GitRepoResolver._();

  /// Returns the git repo root containing [path], or null when [path] is not
  /// inside a git work tree (or git is unavailable).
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

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
