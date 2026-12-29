import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';

/// WP2: conversations live in the workspace meta store:
///   {kAiProjectsFolderPath}/_ai_planning_meta_files/<projectName>/conversation_<id>/...
///
/// Legacy in-project conversations ({projectRoot}/_ai_planning_meta_files/...)
/// remain readable (and listable) as a migration fallback. Any write (new
/// message, rename) persists the conversation into the meta store, which
/// effectively migrates it forward.
class ConversationManager {
  ConversationManager._();

  static final ConversationManager instance = ConversationManager._();

  final Map<String, Conversation> _cache = {};

  Future<Conversation> createConversation({required String rootPath}) async {
    final id = _newId();
    final conversation = Conversation(id: id, startedAt: DateTime.now(), messages: []);
    _cache[id] = conversation;
    await _persistConversation(conversation, rootPath);
    return conversation;
  }

  Future<Conversation?> loadConversation(String id, {required String rootPath}) async {
    if (_cache.containsKey(id)) return _cache[id];

    final primary = await _tryReadConversationJson(File(_conversationJsonPath(rootPath, id)));
    if (primary != null) {
      _cache[id] = primary;
      return primary;
    }

    // WP2 migration fallback: read old in-project location.
    final legacy = await _tryReadConversationJson(File(_legacyConversationJsonPath(rootPath, id)));
    if (legacy != null) {
      _cache[id] = legacy;
      return legacy;
    }

    return null;
  }

  Future<ConversationSummary?> loadSummary(String id, {required String rootPath}) async {
    final conversation = await loadConversation(id, rootPath: rootPath);
    if (conversation == null) return null;
    return ConversationSummary(
      id: conversation.id,
      name: conversation.name,
      startedAt: conversation.startedAt,
      promptCount: conversation.promptCount,
      answerCount: conversation.answerCount,
    );
  }

  Future<String> addPrompt({
    required String conversationId,
    required String prompt,
    required String rootPath,
  }) async {
    final conversation = await loadConversation(conversationId, rootPath: rootPath);
    if (conversation == null) {
      throw Exception('Conversation $conversationId not found.');
    }
    final messageId = _newId();
    final message = ConversationMessage(
      id: messageId,
      timestamp: DateTime.now(),
      label: 'user prompt',
      content: prompt,
      type: ConversationMessageType.prompt,
    );

    final updated = conversation.copyWith(messages: [...conversation.messages, message]);
    _cache[conversationId] = updated;

    await _persistConversation(updated, rootPath);
    await _persistMessageFile(
      rootPath: rootPath,
      conversationId: conversationId,
      messageId: messageId,
      isAnswer: false,
      content: prompt,
    );

    return messageId;
  }

  Future<String> addAnswer({
    required String conversationId,
    required String answer,
    required String rootPath,
    required String modelLabel,
    String? answerId,
  }) async {
    final conversation = await loadConversation(conversationId, rootPath: rootPath);
    if (conversation == null) {
      throw Exception('Conversation $conversationId not found.');
    }

    final messageId = answerId ?? _newId();
    final message = ConversationMessage(
      id: messageId,
      timestamp: DateTime.now(),
      label: 'ai $modelLabel answer',
      content: answer,
      type: ConversationMessageType.answer,
    );

    final updated = conversation.copyWith(messages: [...conversation.messages, message]);
    _cache[conversationId] = updated;

    await _persistConversation(updated, rootPath);
    await _persistMessageFile(
      rootPath: rootPath,
      conversationId: conversationId,
      messageId: messageId,
      isAnswer: true,
      content: answer,
    );

    return messageId;
  }

  Future<String> buildHistoryJsonForIds(List<String> conversationIds, String rootPath) async {
    final combined = <ConversationMessage>[];
    for (final id in conversationIds) {
      final conv = await loadConversation(id, rootPath: rootPath);
      if (conv != null) {
        combined.addAll(conv.messages);
      }
    }
    combined.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final history = combined
        .map((m) => {
              'timestamp': m.timestamp.toIso8601String(),
              'label': m.label,
              'content': m.content,
            })
        .toList(growable: false);
    return jsonEncode(history);
  }

  Future<List<Conversation>> listConversations({required String rootPath}) async {
    final byId = <String, Conversation>{};

    // Legacy first, meta store second, so meta-store versions win on id conflicts.
    await _collectConversations(Directory(MetaStore.legacyMetaRootFor(rootPath)), byId);
    await _collectConversations(Directory(MetaStore.metaRootFor(rootPath)), byId);

    final list = byId.values.toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }

  Future<void> renameConversation(String id, String newName, {required String rootPath}) async {
    final conv = await loadConversation(id, rootPath: rootPath);
    if (conv != null) {
      final updated = conv.copyWith(name: newName);
      _cache[id] = updated;
      await _persistConversation(updated, rootPath);
    }
  }

  String newAnswerId() => _newId();

  Future<void> _collectConversations(Directory dir, Map<String, Conversation> into) async {
    try {
      if (!await dir.exists()) return;

      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is! Directory) continue;

        final name = entity.path.replaceAll('\\', '/').split('/').last;
        if (!name.startsWith('conversation_')) continue;

        final conv = await _tryReadConversationJson(File('${entity.path}/conversation.json'));
        if (conv != null && conv.id.trim().isNotEmpty) {
          into[conv.id] = conv;
        }
      }
    } catch (_) {
      // Listing is best-effort; unreadable directories are skipped.
    }
  }

  Future<Conversation?> _tryReadConversationJson(File file) async {
    try {
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      final jsonMap = jsonDecode(content);
      if (jsonMap is Map<String, dynamic>) {
        return Conversation.fromJson(jsonMap);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _persistConversation(Conversation conversation, String rootPath) async {
    await MetaStore.writeMetaFile(
      rootPath,
      'conversation_${conversation.id}/conversation.json',
      jsonEncode(conversation.toJson()),
    );
  }

  Future<void> _persistMessageFile({
    required String rootPath,
    required String conversationId,
    required String messageId,
    required bool isAnswer,
    required String content,
  }) async {
    final prefix = isAnswer ? 'answer' : 'prompt';
    await MetaStore.writeMetaFile(
      rootPath,
      'conversation_$conversationId/${prefix}_${conversationId}_$messageId.md',
      content,
    );
  }

  String _conversationDirPath(String rootPath, String conversationId) {
    return '${MetaStore.metaRootFor(rootPath)}/conversation_$conversationId';
  }

  String _conversationJsonPath(String rootPath, String conversationId) {
    return '${_conversationDirPath(rootPath, conversationId)}/conversation.json';
  }

  String _legacyConversationDirPath(String rootPath, String conversationId) {
    return '${MetaStore.legacyMetaRootFor(rootPath)}/conversation_$conversationId';
  }

  String _legacyConversationJsonPath(String rootPath, String conversationId) {
    return '${_legacyConversationDirPath(rootPath, conversationId)}/conversation.json';
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
