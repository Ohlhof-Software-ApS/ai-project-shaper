import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';

/// Base payload helper for Google Gemini (GenerateContent) requests.
///
/// This mirrors the OpenAI payload abstraction but produces the Gemini shape:
/// - contents: [{role:"user", parts:[...] }]
/// - generationConfig: { responseMimeType: "application/json", responseJsonSchema: <JSON Schema> }
///
/// Supports structured context similarly to OpenAI:
/// - [projectFiles] => one discrete text entry per file
/// - [contextSections] => dedicated contextual sections (tests/assets/note/etc.)
/// - [conversationHistory] => prior user/assistant turns as separate messages
class GeminiRequestPayload implements BaseRequestPayload {
  final String instructions;
  final String inputText;
  final List<JsonPropery> properties;
  final String additionalInstructions;

  /// Optional extra content parts, e.g. inline images.
  /// Each part must already be shaped as a Gemini "part" map.
  final List<Map<String, dynamic>> extraParts;

  /// Optional tools configuration, e.g. for Google Search.
  final List<Map<String, dynamic>>? tools;

  /// Optional: conversation history messages.
  /// Expected map shape is flexible and normalized internally.
  final List<Map<String, dynamic>>? conversationHistory;

  /// Optional: project files attached as discrete entries (one per file).
  final List<ProjectFile>? projectFiles;

  /// Optional: additional dedicated textual context sections.
  final List<String>? contextSections;

  final bool enforceJson;

  GeminiRequestPayload({
    required this.instructions,
    required this.inputText,
    required this.properties,
    this.additionalInstructions = '',
    List<Map<String, dynamic>>? extraParts,
    this.tools,
    this.conversationHistory,
    this.projectFiles,
    this.contextSections,
    this.enforceJson = true,
  }) : extraParts = extraParts ?? const [];

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final mergedInstruction = ('${instructions.trim()}\n\n'
            'Summarize your work in a short commit message and output it in the commit_message property.'
            '${additionalInstructions.trim().isEmpty ? '' : '\n\n' + additionalInstructions.trim()}')
        .trim();

    final List<Map<String, dynamic>> currentUserParts = <Map<String, dynamic>>[
      ...extraParts,
    ];

    final t = inputText.trim();
    if (t.isNotEmpty) {
      currentUserParts.add({'text': inputText});
    }

    // Structured project files: one entry per file.
    if (projectFiles != null && projectFiles!.isNotEmpty) {
      for (final file in projectFiles!) {
        final String usabilitySnippet = file.filePath.toUpperCase().contains('READ_ONLY')
            ? '### USER NOTE: THIS FILE ${file.filePath} IS READ ONLY! IT IS LIKELY IMPORTANT FOR THE PROJECT CONTEXT BUT DO NOT OUTPUT ANY CHANGES TO IT. ALL OUTPUTS WITH THIS FILEPATH WILL BE IGNORED. IF YOU WANT TO CHANGE IT NONETHELESS YOU NEED TO CREATE A NEW FILE WITH DIFFERENT NAME OUTSIDE OF ANY read_only FOLDER. ###\n\n'
            : '';

        currentUserParts.add({
          'text':
              '###BEGINNING OF NEW FILE ### $usabilitySnippet### file name: ${file.filePath} ###\n\n ### file content: ###\n\n${file.content} ### END OF FILE ###',
        });
      }
    }

    // Additional textual context sections.
    if (contextSections != null && contextSections!.isNotEmpty) {
      for (final section in contextSections!) {
        final text = section.trim();
        if (text.isEmpty) continue;
        currentUserParts.add({'text': text});
      }
    }

    if (currentUserParts.isEmpty) {
      currentUserParts.add({'text': ''});
    }

    final List<Map<String, dynamic>> contents = [];

    if (conversationHistory != null && conversationHistory!.isNotEmpty) {
      contents.addAll(_normalizeConversationHistory(conversationHistory!));
    }

    contents.add({
      'role': 'user',
      'parts': currentUserParts,
    });

    // final payload = <String, dynamic>{
    //   'system_instruction': {
    //     'parts': [
    //       {'text': mergedInstruction}
    //     ]
    //   },
    //   'contents': contents,
    //   'generationConfig': {
    //     'responseMimeType': 'application/json',
    //     'responseJsonSchema': _buildResponseSchema(properties),
    //     'maxOutputTokens': 65536,
    //   },
    // };

    // if (tools != null && tools!.isNotEmpty) {
    //   payload['tools'] = tools;
    // }

    // return payload;

    final payload = <String, dynamic>{
      'system_instruction': {
        'parts': [
          {'text': mergedInstruction}
        ]
      },
      'contents': contents,
    };

    // NEW: Conditionally apply JSON enforcement
    final generationConfig = <String, dynamic>{
      'maxOutputTokens': 65536,
    };

    if (enforceJson) {
      generationConfig['responseMimeType'] = 'application/json';
      generationConfig['responseJsonSchema'] = _buildResponseSchema(properties);
    }

    // NEW: Build and append the thinkingConfig object
    // final thinkingConfigMap = <String, dynamic>{};

    // thinkingConfigMap['thinkingLevel'] = enforceJson ? 'MEDIUM' : 'HIGH';

    // if (thinkingConfigMap.isNotEmpty) {
    //   // thinkingConfigMap['includeThoughts'] = true;
    //   generationConfig['thinkingConfig'] = thinkingConfigMap;
    // }

    payload['generationConfig'] = generationConfig;

    if (tools != null && tools!.isNotEmpty) {
      payload['tools'] = tools;
    }

    return payload;
  }

  Map<String, dynamic> _buildResponseSchema(List<JsonPropery> props) {
    final Map<String, dynamic> schemaProps = {};
    for (final p in props) {
      schemaProps[p.name] = p.toJson(compatibilityMode: true);
    }
    // Always request commit message like in OpenAI payloads.
    schemaProps['commit_message'] = StringPropery('commit_message').toJson();

    return {
      'type': 'object',
      'properties': schemaProps,
      'required': [
        ...props.map((e) => e.name),
        'commit_message',
      ],
    };
  }

  List<Map<String, dynamic>> _normalizeConversationHistory(List<Map<String, dynamic>> history) {
    final normalized = <Map<String, dynamic>>[];
    final total = history.length;
    int index = 1;

    for (final raw in history) {
      final roleRaw = (raw['role'] ?? 'user').toString().toLowerCase().trim();
      final role = (roleRaw == 'assistant' || roleRaw == 'model') ? 'model' : 'user';
      final isUser = role == 'user';
      final timestamp = raw['timestamp'] != null ? ' (timestamp: ${raw['timestamp']})' : '';

      //CHECK could be wrong role as sometimes AI thinks their past answers are my answers
      //CHECK for dates and order

      final prefix = isUser
          ? '### ATTACHED USER PROMPT PART OF THE PAST CONVERSATIONS. THIS is (from oldest to newest) part $index of $total of the attached conversation history$timestamp ###\n\n'
          : '### ATTACHED AI ANSWER TO PART ${index - 1} of $total. THIS is (from oldest to newest) part $index of $total of the attached conversation history$timestamp ###\n\n';

      final suffix =
          '\n\n### END OF PART $index of $total of the attached conversation history$timestamp ###';

      final parts = <Map<String, dynamic>>[];
      final dynamic content = raw['content'];

      if (content is String) {
        final text = content.trim();
        if (text.isNotEmpty) {
          parts.add({'text': '$prefix$text$suffix'});
        }
      } else if (content is Map) {
        final part = _normalizeConversationPart(content);
        if (part != null) {
          if (part.containsKey('text')) {
            part['text'] = '$prefix${part['text']}$suffix';
          } else {
            parts.add({'text': prefix.trimRight()});
          }
          parts.add(part);
        }
      } else if (content is List) {
        bool prefixAdded = false;
        for (final item in content) {
          if (item is String) {
            final text = item.trim();
            if (text.isNotEmpty) {
              parts.add({'text': prefixAdded ? text : '$prefix$text$suffix'});
              prefixAdded = true;
            }
            continue;
          }

          if (item is Map) {
            final part = _normalizeConversationPart(item);
            if (part != null) {
              if (!prefixAdded) {
                if (part.containsKey('text')) {
                  part['text'] = '$prefix${part['text']}$suffix';
                } else {
                  parts.add({'text': prefix.trimRight()});
                }
                prefixAdded = true;
              }
              parts.add(part);
            }
          }
        }
      }

      if (parts.isEmpty) continue;

      normalized.add({
        'role': role,
        'parts': parts,
      });

      index++;
    }

    return normalized;
  }

  Map<String, dynamic>? _normalizeConversationPart(Map rawMap) {
    final map = Map<String, dynamic>.from(rawMap);

    // Already an inline_data Gemini part.
    final inline = map['inline_data'];
    if (inline is Map && inline['data'] != null) {
      final mime = (inline['mime_type'] ?? 'image/png').toString();
      final data = (inline['data'] ?? '').toString().trim();
      if (data.isNotEmpty) {
        return {
          'inline_data': {
            'mime_type': mime,
            'data': data,
          }
        };
      }
    }

    // OpenAI-style image_url map -> convert data URL to inline_data when possible.
    final type = (map['type'] ?? '').toString().toLowerCase();
    if (type.contains('image') || map.containsKey('image_url')) {
      final imageUrl = (map['image_url'] ?? '').toString().trim();
      final imagePart = _inlineImagePartFromDataUrl(imageUrl);
      if (imagePart != null) return imagePart;
    }

    // Fallback to text.
    final text = (map['text'] ?? '').toString().trim();
    if (text.isNotEmpty) {
      return {'text': text};
    }

    return null;
  }

  Map<String, dynamic>? _inlineImagePartFromDataUrl(String imageUrl) {
    final trimmed = imageUrl.trim();
    if (!trimmed.startsWith('data:') || !trimmed.contains(';base64,')) {
      return null;
    }

    final mimeStart = 5; // after "data:"
    final mimeEnd = trimmed.indexOf(';base64,');
    if (mimeEnd <= mimeStart) return null;

    final mime = trimmed.substring(mimeStart, mimeEnd).trim();
    final data = trimmed.substring(mimeEnd + ';base64,'.length).trim();
    if (data.isEmpty) return null;

    return {
      'inline_data': {
        'mime_type': mime.isEmpty ? 'image/png' : mime,
        'data': data,
      }
    };
  }

  /// Helper to create an inline image part for Gemini (multimodal).
  static Map<String, dynamic> inlineImagePart({required String base64, String mimeType = 'image/png'}) {
    return {
      'inline_data': {
        'mime_type': mimeType,
        'data': base64.trim(),
      },
    };
  }

  /// Helper to create a text part.
  static Map<String, dynamic> textPart(String text) {
    return {'text': text};
  }
}
