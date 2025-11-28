import 'dart:collection';

import 'git_client.dart';

class GitWorkflowContext {
  GitWorkflowContext._();
  static final GitWorkflowContext instance = GitWorkflowContext._();

  final Map<String, String?> _branchByRoot = HashMap();

  void setBranchForRoot(String root, String? branchName) {
    _branchByRoot[root] = (branchName ?? '').trim().isEmpty ? null : branchName!.trim();
  }

  String? getBranchForRoot(String root) => _branchByRoot[root];

  /// Ensures that [root] is a git repo and that the current branch matches the
  /// stored one for this root (if any). If a different branch is checked out,
  /// tries `git checkout <branch>`. Returns false if repo not found or commands fail.
  Future<bool> ensureOnBranch({required GitClient client, required String root}) async {
    try {
      // Check inside work tree
      final inside = await client.run(['rev-parse', '--is-inside-work-tree'], workingDirectory: root);
      if (!inside.isSuccess) return false;

      final desired = getBranchForRoot(root);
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
//TODO Extend GitWorkflowContext to store baseBranch/baseCommit alongside workingBranch. Introduce GitBranchInfo with fields {String? workingBranch, String? baseBranch, String? baseCommit}. Replace the internal _branchByRoot with Map<String, GitBranchInfo>. Add: - void setAllForRoot(String root, {required String workingBranch, required String baseBranch, required String baseCommit}) - void setPlanBaseForRoot(String root, {required String baseBranch, required String baseCommit}) - String? getWorkingBranchForRoot(String root) - String? getBaseBranchForRoot(String root) - String? getBaseCommitForRoot(String root) Keep existing setBranchForRoot/getBranchForRoot as wrappers mapping to workingBranch for backward compatibility. Ensure ensureOnBranch() reads the workingBranch from the new store.
