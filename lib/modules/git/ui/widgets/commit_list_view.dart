import 'package:ai_project_shaper/modules/git/domain/git_models.dart';
import 'package:flutter/material.dart';

class CommitListView extends StatelessWidget {
  final List<GitCommit> commits;
  final GitCommit? selectedCommit;
  final ValueChanged<GitCommit> onCommitSelected;
  final ValueChanged<GitCommit> onCreateBranch;

  const CommitListView({
    super.key,
    required this.commits,
    required this.selectedCommit,
    required this.onCommitSelected,
    required this.onCreateBranch,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      itemCount: commits.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final commit = commits[index];
        final isSelected = commit == selectedCommit;
        return ListTile(
          selected: isSelected,
          onTap: () => onCommitSelected(commit),
          title: Text(commit.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Row(
            children: [
              Text(commit.shortHash, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Text(commit.author),
              const SizedBox(width: 8),
              Text(commit.date, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          trailing: IconButton(
            icon: const Icon(Icons.call_split),
            tooltip: 'Create branch from this commit',
            onPressed: () => onCreateBranch(commit),
          ),
        );
      },
    );
  }
}
//TODO In `lib/modules/git/data/git_service.dart`, update the `getDiffSummary` method signature to accept an optional named parameter `{bool isMerge = false}`. Inside the method, if `isMerge` is true, execute `git diff --name-status <commitHash>^1 <commitHash>` to get the delta against the first parent. If false, retain the existing `git show` logic.
//TODO In `lib/modules/git/data/git_service.dart`, update the `getDiffSummary` method signature to accept an optional named parameter `{bool isMerge = false}`. Inside the method, if `isMerge` is true, execute `git diff --name-status <commitHash>^1 <commitHash>` to get the delta against the first parent. If false, retain the existing `git show` logic.
