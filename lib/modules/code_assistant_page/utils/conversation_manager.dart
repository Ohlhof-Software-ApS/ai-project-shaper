import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';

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
    final file = File(_conversationJsonPath(rootPath, id));
    if (!await file.exists()) return null;
    try {
      final content = await file.readAsString();
      final jsonMap = jsonDecode(content);
      if (jsonMap is Map<String, dynamic>) {
        final conversation = Conversation.fromJson(jsonMap);
        _cache[id] = conversation;
        return conversation;
      }
    } catch (_) {}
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
    final root = rootPath.replaceAll('\\', '/');
    final dir = Directory('$root/$kPlanningMetaDir');
    if (!await dir.exists()) return [];

    final list = <Conversation>[];
    await for (final entity in dir.list(recursive: false, followLinks: false)) {
      if (entity is Directory) {
        final name = entity.path.split('/').last;
        if (name.startsWith('conversation_')) {
          final file = File('${entity.path}/conversation.json');
          if (await file.exists()) {
            try {
              final content = await file.readAsString();
              final jsonMap = jsonDecode(content);
              if (jsonMap is Map<String, dynamic>) {
                list.add(Conversation.fromJson(jsonMap));
              }
            } catch (_) {}
          }
        }
      }
    }
    list.sort((a, b) => b.startedAt.compareTo(a.startedAt));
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

  Future<void> _persistConversation(Conversation conversation, String rootPath) async {
    final dir = Directory(_conversationDirPath(rootPath, conversation.id));
    await dir.create(recursive: true);
    final file = File('${dir.path}/conversation.json');
    await file.writeAsString(jsonEncode(conversation.toJson()));
  }

  Future<void> _persistMessageFile({
    required String rootPath,
    required String conversationId,
    required String messageId,
    required bool isAnswer,
    required String content,
  }) async {
    final dir = Directory(_conversationDirPath(rootPath, conversationId));
    await dir.create(recursive: true);
    final prefix = isAnswer ? 'answer' : 'prompt';
    final fileName = '${prefix}_${conversationId}_$messageId.md';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(content);
  }

  String _conversationDirPath(String rootPath, String conversationId) {
    final root = rootPath.replaceAll('\\', '/');
    return '$root/$kPlanningMetaDir/conversation_$conversationId';
  }

  String _conversationJsonPath(String rootPath, String conversationId) {
    return '${_conversationDirPath(rootPath, conversationId)}/conversation.json';
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
