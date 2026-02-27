import 'package:ai_project_shaper/read_only/modules/git/domain/git_models.dart';
import 'package:flutter/material.dart';

class BranchListView extends StatelessWidget {
  final List<GitBranch> branches;
  final ValueChanged<GitBranch> onBranchSelected;

  const BranchListView({
    super.key,
    required this.branches,
    required this.onBranchSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      itemCount: branches.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final branch = branches[index];
        return ListTile(
          dense: true,
          leading: branch.isCurrent
              ? const Icon(Icons.check_circle, color: Colors.green, size: 18)
              : const Icon(Icons.circle_outlined, size: 18),
          title: Text(
            branch.name,
            style: TextStyle(
              fontWeight: branch.isCurrent ? FontWeight.bold : FontWeight.normal,
              color: branch.isRemote ? Colors.grey : null,
            ),
          ),
          onTap: () {
            // Prompt to checkout if not current
            if (!branch.isCurrent) {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Checkout Branch'),
                  content: Text('Switch to "${branch.name}"?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onBranchSelected(branch);
                      },
                      child: const Text('Checkout'),
                    ),
                  ],
                ),
              );
            }
          },
        );
      },
    );
  }
}
