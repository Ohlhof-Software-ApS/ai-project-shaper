import 'package:ai_project_shaper/modules/git/domain/git_models.dart';
import 'package:flutter/material.dart';

class DiffView extends StatelessWidget {
  final List<GitFileDiff> diffs;
  final GitFileDiff? selectedFile;
  final ValueChanged<GitFileDiff> onFileSelected;
  final String diffContent;

  const DiffView({
    super.key,
    required this.diffs,
    required this.selectedFile,
    required this.onFileSelected,
    required this.diffContent,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
          height: 200,
          child: ListView.separated(
            itemCount: diffs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final diff = diffs[index];
              final isSelected = diff == selectedFile;
              Color? statusColor;
              if (diff.status.startsWith('A')) statusColor = Colors.green;
              if (diff.status.startsWith('M')) statusColor = Colors.orange;
              if (diff.status.startsWith('D')) statusColor = Colors.red;

              return ListTile(
                dense: true,
                selected: isSelected,
                onTap: () => onFileSelected(diff),
                leading: Text(
                  diff.status,
                  style: TextStyle(color: statusColor, fontWeight: FontWeight.bold),
                ),
                title: Text(diff.filePath, style: const TextStyle(fontSize: 13)),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Container(
            color: Colors.black87,
            width: double.infinity,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                diffContent,
                style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 13),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
//TODO In `lib/modules/git/ui/widgets/commit_list_view.dart`, update the `_buildCommitItem` (or `itemBuilder`) logic. Identify merge commits by checking `commit.parentHashes.length > 1`. For merge commits, use `Icons.call_merge` as the leading icon (or secondary indication) and apply a subtle background color (e.g., `Theme.of(context).colorScheme.surfaceContainerHigh`) to the `ListTile` to highlight them.
//TODO In `lib/modules/git/ui/widgets/commit_list_view.dart`, update the `_buildCommitItem` (or `itemBuilder`) logic. Identify merge commits by checking `commit.parentHashes.length > 1`. For merge commits, use `Icons.call_merge` as the leading icon (or secondary indication) and apply a subtle background color (e.g., `Theme.of(context).colorScheme.surfaceContainerHigh`) to the `ListTile` to highlight them.
