import 'dart:collection';

import 'git_client.dart';

class GitBranchInfo {
  String? workingBranch;
  String? baseBranch;
  String? baseCommit;
  String? integrationBranch;

  GitBranchInfo({
    this.workingBranch,
    this.baseBranch,
    this.baseCommit,
    this.integrationBranch,
  });
}

class GitWorkflowContext {
  GitWorkflowContext._();
  static final GitWorkflowContext instance = GitWorkflowContext._();

  /// Branch lifecycle info, keyed by REPO root (WP4).
  /// Legacy single-project flows keyed this by project root; since a project's
  /// repo root usually equals its project root, lookups remain compatible.
  final Map<String, GitBranchInfo> _infoByRoot = HashMap();

  /// WP4: participating repo roots per orchestration anchor (project root).
  final Map<String, List<String>> _repoRootsByAnchor = HashMap();

  // Backward-compatible wrapper: sets the working branch only
  void setBranchForRoot(String root, String? branchName) {
    final info = _infoByRoot[root] ?? GitBranchInfo();
    final b = (branchName ?? '').trim();
    info.workingBranch = b.isEmpty ? null : b;
    _infoByRoot[root] = info;
  }

  // Backward-compatible wrapper: gets the working branch only
  String? getBranchForRoot(String root) => _infoByRoot[root]?.workingBranch;

  void setAllForRoot(
    String root, {
    required String workingBranch,
    required String baseBranch,
    required String baseCommit,
    String? integrationBranch,
  }) {
    _infoByRoot[root] = GitBranchInfo(
      workingBranch: workingBranch.trim().isEmpty ? null : workingBranch.trim(),
      baseBranch: baseBranch.trim().isEmpty ? null : baseBranch.trim(),
      baseCommit: baseCommit.trim().isEmpty ? null : baseCommit.trim(),
      integrationBranch: integrationBranch?.trim().isEmpty ?? true ? null : integrationBranch!.trim(),
    );
  }

  void setPlanBaseForRoot(String root, {required String baseBranch, required String baseCommit}) {
    final info = _infoByRoot[root] ?? GitBranchInfo();
    info.baseBranch = baseBranch.trim().isEmpty ? null : baseBranch.trim();
    info.baseCommit = baseCommit.trim().isEmpty ? null : baseCommit.trim();
    _infoByRoot[root] = info;
  }

  void setIntegrationBranchForRoot(String root, String? branchName) {
    final info = _infoByRoot[root] ?? GitBranchInfo();
    final b = (branchName ?? '').trim();
    info.integrationBranch = b.isEmpty ? null : b;
    _infoByRoot[root] = info;
  }

  String? getIntegrationBranchForRoot(String root) => _infoByRoot[root]?.integrationBranch;

  String? getWorkingBranchForRoot(String root) => _infoByRoot[root]?.workingBranch;
  String? getBaseBranchForRoot(String root) => _infoByRoot[root]?.baseBranch;
  String? getBaseCommitForRoot(String root) => _infoByRoot[root]?.baseCommit;

  /// WP4: clears all branch lifecycle info for a repo root (rollback helper).
  void clearBranchInfoForRoot(String root) {
    _infoByRoot.remove(root);
  }

  /// WP4: registers the repo roots participating in orchestration for an anchor
  /// project root. Overwrites any previous registration for that anchor.
  void setRepoRootsForAnchor(String anchorRoot, List<String> repoRoots) {
    final key = _normalizePath(anchorRoot);
    _repoRootsByAnchor[key] = List.unmodifiable(
      repoRoots.map(_normalizePath).toList(growable: false),
    );
  }

  /// WP4: returns registered repo roots for an anchor, or an empty list.
  List<String> getRepoRootsForAnchor(String anchorRoot) {
    return _repoRootsByAnchor[_normalizePath(anchorRoot)] ?? const <String>[];
  }

  void clearRepoRootsForAnchor(String anchorRoot) {
    _repoRootsByAnchor.remove(_normalizePath(anchorRoot));
  }

  /// Ensures that [root] is a git repo and that the current branch matches the
  /// stored working branch for this root (if any). If a different branch is checked out,
  /// tries `git checkout <branch>`. Returns false if repo not found or commands fail.
  Future<bool> ensureOnBranch({required GitClient client, required String root}) async {
    try {
      // Check inside work tree
      final inside = await client.run(['rev-parse', '--is-inside-work-tree'], workingDirectory: root);
      if (!inside.isSuccess) return false;

      final desired = getWorkingBranchForRoot(root);
      if ((desired ?? '').trim().isEmpty) return true; // nothing to enforce

      final cur = await client.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: root);
      if (!cur.isSuccess) return false;
      final currentBranch = cur.stdout.trim();
      if (currentBranch == desired) return true;

      final co = await client.run(['checkout', desired!], workingDirectory: root);
      return co.isSuccess;
    } catch (_) {
      return false;
    }
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
