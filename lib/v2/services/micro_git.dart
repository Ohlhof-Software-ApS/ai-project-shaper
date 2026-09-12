import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_repo_resolver.dart';

/// Micro Shaper v2: commit-per-WP on top of [GitClient] / [GitRepoResolver]
/// (the v1 helper is private to WorkPlanService). Written files are grouped
/// by the repository that owns them, `git add -- …` + `git commit -m` per
/// repo; 'nothing to commit' is reported, never treated as an error.
class MicroGit {
  MicroGit._();

  /// Commits [relPaths] (effective-root relative) with [message]. Returns
  /// `(commits, errors)` — one commit label per repo touched, one error line
  /// per repo/file that could not be committed.
  static Future<(List<String>, List<String>)> commitPaths({
    required String effectiveRoot,
    required List<String> relPaths,
    required String message,
    GitClient git = const GitClient(),
  }) async {
    final root = _normalizePath(effectiveRoot);
    final byRepo = <String, List<String>>{};
    final errors = <String>[];
    final commits = <String>[];
    final repoByDir = <String, String?>{};

    for (final raw in relPaths) {
      final rel = _normalizeRelative(raw);
      if (rel.isEmpty) continue;
      final abs = '$root/$rel';
      final dir = _parent(abs);

      String? repo;
      if (repoByDir.containsKey(dir)) {
        repo = repoByDir[dir];
      } else {
        repo = await GitRepoResolver.repoRootForPath(dir, git: git);
        repoByDir[dir] = repo;
      }

      if (repo == null) {
        errors.add('"$rel" is not inside a git repository; not committed.');
        continue;
      }

      final repoRel = abs.startsWith('$repo/') ? abs.substring(repo.length + 1) : abs;
      final list = byRepo.putIfAbsent(repo, () => <String>[]);
      if (!list.contains(repoRel)) list.add(repoRel);
    }

    final repos = byRepo.keys.toList()..sort();

    for (final repo in repos) {
      final files = byRepo[repo]!;
      try {
        final add = await git.run(['add', '--', ...files], workingDirectory: repo);
        if (!add.isSuccess) {
          errors.add('git add failed in $repo: ${_gitErr(add)}');
          continue;
        }

        final commit = await git.run(['commit', '-m', message], workingDirectory: repo);
        if (commit.isSuccess) {
          commits.add('${_basename(repo)}: $message');
        } else if (nothingToCommit(commit)) {
          errors.add('nothing to commit in $repo');
        } else {
          errors.add('git commit failed in $repo: ${_gitErr(commit)}');
        }
      } catch (e) {
        errors.add('git error in $repo: $e');
      }
    }

    return (commits, errors);
  }

  /// True when git reported a clean tree (same heuristics as v1).
  static bool nothingToCommit(GitResult r) {
    final c = '${r.stdout}\n${r.stderr}'.toLowerCase();
    return c.contains('nothing to commit') || c.contains('working tree clean') || c.contains('no changes added');
  }

  static String _gitErr(GitResult r) {
    final e = r.stderr.trim();
    if (e.isNotEmpty) return e;
    final o = r.stdout.trim();
    return o.isEmpty ? 'exit code ${r.exitCode}' : o;
  }

  static String _parent(String path) {
    final n = path.replaceAll('\\', '/');
    final idx = n.lastIndexOf('/');
    return idx <= 0 ? n : n.substring(0, idx);
  }

  static String _basename(String path) {
    final n = path.replaceAll('\\', '/');
    final idx = n.lastIndexOf('/');
    return idx == -1 ? n : n.substring(idx + 1);
  }

  static String _normalizeRelative(String value) {
    var v = value.replaceAll('\\', '/').trim();
    while (v.startsWith('./')) {
      v = v.substring(2);
    }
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
}
