import 'dart:collection';

import 'git_client.dart';

class GitBranchInfo {
  String? workingBranch;
  String? baseBranch;
  String? baseCommit;

  GitBranchInfo({this.workingBranch, this.baseBranch, this.baseCommit});
}

class GitWorkflowContext {
  GitWorkflowContext._();
  static final GitWorkflowContext instance = GitWorkflowContext._();

  final Map<String, GitBranchInfo> _infoByRoot = HashMap();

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
  }) {
    _infoByRoot[root] = GitBranchInfo(
      workingBranch: workingBranch.trim().isEmpty ? null : workingBranch.trim(),
      baseBranch: baseBranch.trim().isEmpty ? null : baseBranch.trim(),
      baseCommit: baseCommit.trim().isEmpty ? null : baseCommit.trim(),
    );
  }

  void setPlanBaseForRoot(String root, {required String baseBranch, required String baseCommit}) {
    final info = _infoByRoot[root] ?? GitBranchInfo();
    info.baseBranch = baseBranch.trim().isEmpty ? null : baseBranch.trim();
    info.baseCommit = baseCommit.trim().isEmpty ? null : baseCommit.trim();
    _infoByRoot[root] = info;
  }

  String? getWorkingBranchForRoot(String root) => _infoByRoot[root]?.workingBranch;
  String? getBaseBranchForRoot(String root) => _infoByRoot[root]?.baseBranch;
  String? getBaseCommitForRoot(String root) => _infoByRoot[root]?.baseCommit;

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
}
//TODO Update `GitBranchInfo` class to include a `String? integrationBranch` field. Update `GitWorkflowContext` to include `setIntegrationBranchForRoot` and `getIntegrationBranchForRoot` methods.
