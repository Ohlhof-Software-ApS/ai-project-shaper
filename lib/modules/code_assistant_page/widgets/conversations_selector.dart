import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:flutter/material.dart';

class ConversationsSelector extends StatelessWidget {
  final List<ConversationSummary> conversations;
  final ValueChanged<String> onRemove;
  final VoidCallback onClearAll;

  const ConversationsSelector({
    super.key,
    required this.conversations,
    required this.onRemove,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text('Conversations', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(width: 8),
            if (conversations.isNotEmpty)
              TextButton.icon(
                onPressed: onClearAll,
                icon: const Icon(Icons.clear_all, size: 16),
                label: const Text('Clear all'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
        if (conversations.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 50),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(8),
              itemCount: conversations.length,
              separatorBuilder: (_, __) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final convo = conversations[index];
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Conversation ${convo.shortId}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Prompts: ${convo.promptCount} • Answers: ${convo.answerCount}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => onRemove(convo.id),
                      tooltip: 'Remove conversation',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
//TODO Refactor `ConversationsSelector` to handle a single `ConversationSummary? conversation` instead of a list. If `conversation` is null, show a 'Load Conversation' button (with a folder icon). If a conversation is selected, display its name (or 'unnamed conversation') alongside three icon buttons: an Edit icon (triggers an `onRename` callback with the new name entered via a dialog), a View icon (triggers an `onView` callback), and a Clear/Close icon (triggers `onRemove`). Remove the old Prompts/Answers count text.
