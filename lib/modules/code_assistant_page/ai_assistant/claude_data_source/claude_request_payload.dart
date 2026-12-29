import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';

class ClaudeRequestPayload implements BaseRequestPayload {
  final String instructions;
  final String inputText;
  final String model;
  final List<JsonPropery> properties;
  final String additionalInstructions;
  final List<Map<String, dynamic>> extraParts;
  final List<Map<String, dynamic>>? conversationHistory;
  final List<ProjectFile>? projectFiles;
  final List<String>? contextSections;
  final bool enforceJson;

  ClaudeRequestPayload({
    required this.instructions,
    required this.inputText,
    required this.properties,
    this.model = 'claude-fable-5-2',
    // this.model = 'claude-opus-5-5',
    this.additionalInstructions = '',
    List<Map<String, dynamic>>? extraParts,
    this.conversationHistory,
    this.projectFiles,
    this.contextSections,
    this.enforceJson = true,
  }) : extraParts = extraParts ?? const [];

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final mergedInstruction = enforceJson
        ? '$instructions. Summarize your work in a short commit message and output it in the commit_message property. $additionalInstructions'
            .trim()
        : '$instructions $additionalInstructions'.trim();

    final List<Map<String, dynamic>> rawMessages = [];

    // 1. History
    if (conversationHistory != null && conversationHistory!.isNotEmpty) {
      rawMessages.addAll(_normalizeConversationHistory(conversationHistory!));
    }

    // 2. Current turn
    final List<Map<String, dynamic>> currentUserParts = [...extraParts];

    if (inputText.trim().isNotEmpty) {
      currentUserParts.add({'type': 'text', 'text': inputText.trim()});
    }

    if (projectFiles != null && projectFiles!.isNotEmpty) {
      for (final file in projectFiles!) {
        final usabilitySnippet = file.isReadOnly
            ? '### USER NOTE: THIS FILE ${file.filePath} IS READ ONLY! DO NOT OUTPUT CHANGES TO IT. ###\n\n'
            : '';
        currentUserParts.add({
          'type': 'text',
          'text':
              '###BEGINNING OF NEW FILE ### $usabilitySnippet### file name: ${file.filePath} ###\n\n ### file content: ###\n\n${file.content} ### END OF FILE ###'
        });
      }
    }

    if (contextSections != null && contextSections!.isNotEmpty) {
      for (final section in contextSections!) {
        if (section.trim().isNotEmpty) {
          currentUserParts.add({'type': 'text', 'text': section.trim()});
        }
      }
    }

    if (currentUserParts.isEmpty) {
      currentUserParts.add({'type': 'text', 'text': '(Empty prompt)'});
    }

    rawMessages.add({
      'role': 'user',
      'content': currentUserParts,
    });

    // 3. Claude STRICTLY requires alternating roles (user -> assistant -> user).
    // We group consecutive same-role messages together to prevent HTTP 400s.
    final List<Map<String, dynamic>> mergedMessages = [];
    for (final msg in rawMessages) {
      if (mergedMessages.isNotEmpty && mergedMessages.last['role'] == msg['role']) {
        (mergedMessages.last['content'] as List).addAll(msg['content']);
      } else {
        mergedMessages.add({'role': msg['role'], 'content': List.from(msg['content'])});
      }
    }

    if (mergedMessages.isNotEmpty && mergedMessages.first['role'] == 'assistant') {
      mergedMessages.insert(0, {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': '(Empty user context)'}
        ]
      });
    }

    final payload = <String, dynamic>{
      'model': model,
      'max_tokens': 128000,
      'system': mergedInstruction,
      'messages': mergedMessages,
    };

    if (enforceJson) {
      // 2026 Anthropic Native Schema format
      payload['output_config'] = {
        'format': {
          'type': 'json_schema',
          'schema': _buildResponseSchema(properties),
        }
      };
    }

    return payload;
  }

  Map<String, dynamic> _buildResponseSchema(List<JsonPropery> props) {
    final Map<String, dynamic> schemaProps = {};
    for (final p in props) {
      // Compatibility mode true prevents Claude parsing errors on unsupported JSON Schema drafts
      schemaProps[p.name] = p.toJson(compatibilityMode: true);
    }
    schemaProps['commit_message'] = StringPropery('commit_message').toJson();

    return {
      'type': 'object',
      'properties': schemaProps,
      'required': [...props.map((e) => e.name), 'commit_message'],
      'additionalProperties': false,
    };
  }

  List<Map<String, dynamic>> _normalizeConversationHistory(List<Map<String, dynamic>> history) {
    final normalized = <Map<String, dynamic>>[];
    for (final raw in history) {
      final roleRaw = (raw['role'] ?? 'user').toString().toLowerCase().trim();
      final role = (roleRaw == 'assistant' || roleRaw == 'model') ? 'assistant' : 'user';

      final parts = <Map<String, dynamic>>[];
      final dynamic content = raw['content'];

      if (content is String) {
        if (content.trim().isNotEmpty) parts.add({'type': 'text', 'text': content.trim()});
      } else if (content is List) {
        for (final item in content) {
          if (item is Map && item.containsKey('text') && item['text'].toString().isNotEmpty) {
            parts.add({'type': 'text', 'text': item['text']});
          }
        }
      }

      if (parts.isNotEmpty) {
        normalized.add({'role': role, 'content': parts});
      }
    }
    return normalized;
  }

  static Map<String, dynamic> inlineImagePart({required String base64, required String mimeType}) {
    return {
      'type': 'image',
      'source': {
        'type': 'base64',
        'media_type': mimeType,
        'data': base64.trim(),
      }
    };
  }
}
