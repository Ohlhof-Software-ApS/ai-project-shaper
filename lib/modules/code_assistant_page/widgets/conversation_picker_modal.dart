import 'package:flutter/material.dart';
import '../models/conversation.dart';
import '../utils/conversation_manager.dart';

class ConversationPickerModal extends StatefulWidget {
  final String rootPath;
  const ConversationPickerModal({super.key, required this.rootPath});

  static Future<String?> show(BuildContext context, String rootPath) {
    return showDialog<String>(
      context: context,
      useSafeArea: false,
      builder: (_) => Dialog.fullscreen(
        child: ConversationPickerModal(rootPath: rootPath),
      ),
    );
  }

  @override
  State<ConversationPickerModal> createState() => _ConversationPickerModalState();
}

class _ConversationPickerModalState extends State<ConversationPickerModal> {
  List<Conversation> _all = [];
  List<Conversation> _filtered = [];
  bool _loading = true;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final convs = await ConversationManager.instance.listConversations(rootPath: widget.rootPath);
    setState(() {
      _all = convs;
      _filtered = convs;
      _loading = false;
    });
  }

  void _onSearch() {
    final q = _searchCtrl.text.toLowerCase().trim();
    if (q.isEmpty) {
      setState(() => _filtered = _all);
      return;
    }
    setState(() {
      _filtered = _all.where((c) {
        if (c.id.toLowerCase().contains(q)) return true;
        if ((c.name ?? '').toLowerCase().contains(q)) return true;
        for (final m in c.messages) {
          if (m.content.toLowerCase().contains(q)) return true;
        }
        return false;
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Load Conversation'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                labelText: 'Search conversations...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                    ? const Center(child: Text('No conversations found.'))
                    : ListView.separated(
                        itemCount: _filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final c = _filtered[i];
                          final name = (c.name?.trim().isEmpty ?? true) ? 'unnamed conversation' : c.name!;
                          final snippet = c.messages.isNotEmpty ? c.messages.last.content : '';
                          return ListTile(
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text('Started: ${c.startedAt} | Prompts: ${c.promptCount} | Answers: ${c.answerCount}', style: Theme.of(context).textTheme.bodySmall),
                                const SizedBox(height: 4),
                                Text(
                                  snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                                ),
                              ],
                            ),
                            onTap: () => Navigator.of(context).pop(c.id),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
