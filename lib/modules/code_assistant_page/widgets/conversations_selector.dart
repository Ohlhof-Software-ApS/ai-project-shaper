import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:flutter/material.dart';

class ConversationsSelector extends StatelessWidget {
  final ConversationSummary? conversation;
  final VoidCallback onLoad;
  final ValueChanged<String> onRename;
  final VoidCallback onView;
  final VoidCallback onRemove;

  const ConversationsSelector({
    super.key,
    required this.conversation,
    required this.onLoad,
    required this.onRename,
    required this.onView,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (conversation == null) {
      return TextButton.icon(
        onPressed: onLoad,
        icon: const Icon(Icons.folder_open),
        label: const Text('Load Conversation'),
      );
    }

    final name = (conversation!.name?.trim().isEmpty ?? true) ? 'unnamed conversation' : conversation!.name!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.edit, size: 18),
            tooltip: 'Rename conversation',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () async {
              final ctrl = TextEditingController(text: conversation!.name ?? '');
              final newName = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Rename Conversation'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Enter new name'),
                    onSubmitted: (v) => Navigator.of(ctx).pop(v),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                    ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: const Text('Save')),
                  ],
                ),
              );
              if (newName != null && newName.trim().isNotEmpty) {
                onRename(newName.trim());
              }
            },
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.visibility, size: 18),
            tooltip: 'View conversation',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onView,
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Clear conversation',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
//TODO Change the 'View conversation' button. Replace the `IconButton` (with `Icons.visibility`) with a `TextButton.icon` displaying the label 'View conversation' and the `Icons.visibility` icon. Apply a `TextButton.styleFrom` with minimal padding and `tapTargetSize: MaterialTapTargetSize.shrinkWrap` to keep it compact.
