import 'package:ai_project_shaper/modules/git/domain/git_models.dart';
import 'package:flutter/material.dart';

class CommitListView extends StatelessWidget {
  final List<GitCommit> commits;
  final GitCommit? selectedCommit;
  final ValueChanged<GitCommit> onCommitSelected;

  const CommitListView({
    super.key,
    required this.commits,
    required this.selectedCommit,
    required this.onCommitSelected,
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
        );
      },
    );
  }
}
//TODO Update `CommitListView` to include a callback `final Function(GitCommit commit) onCreateBranch;`. In the `itemBuilder`, add a trailing `IconButton` (icon: `Icons.call_split`) or a `PopupMenuButton` to the `ListTile` that triggers this callback for the specific commit.
