import 'package:ai_project_shaper/modules/git/domain/git_models.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';

class GitService {
  final GitClient _client;

  GitService(this._client);

  Future<List<GitBranch>> getBranches(String workingDirectory) async {
    final res = await _client.run(['branch', '-a'], workingDirectory: workingDirectory);
    if (!res.isSuccess) return [];
    final lines = res.stdout.split('\n');
    final branches = <GitBranch>[];
    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty) continue;
      if (line.contains('->')) continue; // skip detached or alias lines for now
      final isCurrent = line.startsWith('* ');
      final cleanName = line.replaceAll('* ', '').trim();
      final isRemote = cleanName.startsWith('remotes/');
      branches.add(GitBranch(
        name: cleanName,
        isCurrent: isCurrent,
        isRemote: isRemote,
      ));
    }
    return branches;
  }

  Future<List<GitCommit>> getCommitHistory(String workingDirectory) async {
    // Format: hash|shortHash|author|date|subject|parents
    final res = await _client.run(
      ['log', '-n', '200', '--pretty=format:%H|%h|%an|%ar|%s|%p'],
      workingDirectory: workingDirectory,
    );
    if (!res.isSuccess) return [];
    final lines = res.stdout.split('\n');
    final commits = <GitCommit>[];
    for (var line in lines) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.length < 5) continue;
      commits.add(GitCommit(
        hash: parts[0],
        shortHash: parts[1],
        author: parts[2],
        date: parts[3],
        subject: parts[4],
        parentHashes: parts.length > 5 ? parts[5].split(' ') : [],
      ));
    }
    return commits;
  }

  Future<String> getGraphRaw(String workingDirectory) async {
    final res = await _client.run(
      ['log', '--graph', '--oneline', '--all', '-n', '200'],
      workingDirectory: workingDirectory,
    );
    return res.stdout;
  }

  Future<List<GitFileDiff>> getDiffSummary(String workingDirectory, String commitHash) async {
    // 'git show --name-status --format="" <hash>'
    final res = await _client.run(
      ['show', '--name-status', '--format=', commitHash],
      workingDirectory: workingDirectory,
    );
    if (!res.isSuccess) return [];
    final lines = res.stdout.split('\n');
    final diffs = <GitFileDiff>[];
    for (var line in lines) {
      if (line.trim().isEmpty) continue;
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        diffs.add(GitFileDiff(
          status: parts[0],
          filePath: parts.sublist(1).join(' '),
        ));
      }
    }
    return diffs;
  }

  Future<String> getFileDiff(String workingDirectory, String commitHash, String filePath) async {
    final res = await _client.run(
      ['show', '$commitHash', '--', filePath],
      workingDirectory: workingDirectory,
    );
    return res.stdout;
  }

  Future<void> checkout(String workingDirectory, String branch) async {
    final res = await _client.run(['checkout', branch], workingDirectory: workingDirectory);
    if (!res.isSuccess) throw Exception(res.stderr);
  }

  Future<void> createBranch(String workingDirectory, String name) async {
    final res = await _client.run(['checkout', '-b', name], workingDirectory: workingDirectory);
    if (!res.isSuccess) throw Exception(res.stderr);
  }

  Future<void> createBranchFromCommit(String workingDirectory, String name, String commitHash) async {
    final res = await _client.run(['checkout', '-b', name, commitHash], workingDirectory: workingDirectory);
    if (!res.isSuccess) throw Exception(res.stderr);
  }
}
//TODO In `lib/modules/git/ui/git_tool_page.dart`, update the `_onCommitSelected` method to check if the selected commit is a merge (has more than 1 parent). Pass this boolean as a named argument `isMerge` to the `_service.getDiffSummary` call.
//TODO In `lib/modules/git/ui/git_tool_page.dart`, update the `_onCommitSelected` method to check if the selected commit is a merge (has more than 1 parent). Pass this boolean as a named argument `isMerge` to the `_service.getDiffSummary` call.
