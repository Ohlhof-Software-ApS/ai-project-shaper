import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

class GeminiDataSource extends AiDataSource {
  GeminiDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    String model = 'gemini-3.7-flash',
    GeminiApiClient? apiClient,
  })  : _client = apiClient ?? GeminiApiClient(apiKey: apiKey),
        _model = model;

  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;

  String _toProjectRelativePath(String path, String root) {
    var p = path.replaceAll('\\', '/').trim();
    final r = root.replaceAll('\\', '/').trim();

    if (p == r) return '';

    if (p.startsWith('$r/')) {
      p = p.substring(r.length + 1);
      return _normalizeRelative(p);
    }

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    return _normalizeRelative(p);
  }

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) {
      return List<Map<String, dynamic>>.empty(growable: true);
    }

    final parts = List<Map<String, dynamic>>.empty(growable: true);
    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            b64 = base64Encode(bytes);
          } else {
            print('Context image not found at ${img.path}');
            continue;
          }
        } catch (e) {
          print('Error reading context image at ${img.path}: $e');
          continue;
        }
      }

      if (b64 != null) {
        parts.add(
          GeminiRequestPayload.textPart(
            'Context information about the next image: ${img.description}',
          ),
        );
        parts.add(
          GeminiRequestPayload.inlineImagePart(
            base64: b64,
            mimeType: img.mimeType,
          ),
        );
      }
    }

    return parts;
  }

  Map<String, dynamic> _requireJson(Map<String, dynamic> resp) {
    final jsonOut = GeminiApiClient.extractFirstJson(resp);

    if (jsonOut == null) {
      throw UnexpectedResponseException(
        200,
        'Structured JSON not found in Gemini response.',
        rawResponse: jsonEncode(resp),
      );
    }

    return jsonOut;
  }

  @override
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final scopeFoldersStr = _scopeFoldersString(scopes);
    final scopedContextSections = _withScopePolicyContextSection(
      contextSections,
      scopes,
    );

    final (instr, props) = GeminiPayloads.continueCoding(
      additionalInstructions,
      scopeFoldersStr,
    );

    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '',
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: scopedContextSections,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(
      jsonOut,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? conversationHistoryJson,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final scopeFoldersStr = _scopeFoldersString(scopes);
    print('scopeFolderString: $scopeFoldersStr');
    final allowedFileExtensions = _unionAllowedExtensions(scopes);
    final scopedContextSections = _withScopePolicyContextSection(
      contextSections,
      scopes,
    );

    final (instr, props) = GeminiPayloads.createImplementationPlan(
      additionalInstructions,
      scopeFoldersStr: scopeFoldersStr,
      allowedExtensions: allowedFileExtensions,
    );

    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: scopedContextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(
      jsonOut,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final scopeFoldersStr = _scopeFoldersString(scopes);
    final allowedFileExtensions = _unionAllowedExtensions(scopes);
    final scopedContextSections = _withScopePolicyContextSection(
      contextSections,
      scopes,
    );

    final (instr, props) = GeminiPayloads.reviewImplementation(
      additionalIns: additionalInstructions,
      acceptanceCriteria: acceptanceCriteria,
      coreFolder: scopeFoldersStr,
      allowedExtensions: allowedFileExtensions,
    );

    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: scopedContextSections,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(
      jsonOut,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    String? context,
    List<ContextImage>? contextImages,
  }) async {
    final (instr, props) = GeminiPayloads.imagineArtwork();
    final merged = _mergeImagineInput(input: input, context: context);
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: merged,
      properties: props,
      extraParts: extraParts,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final jsonOut = _requireJson(resp);
    final result = ArtworkDescriptionResult.fromJson(jsonOut);
    result.rawJson = jsonEncode(resp);
    return result;
  }

  String _mergeImagineInput({
    required String input,
    String? context,
  }) {
    final i = input.trim();
    final c = (context ?? '').trim();

    if (c.isEmpty) return i;

    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 3,
    String background = 'auto',
    List<ContextImage>? contextImages,
    String? aspectRatio,
    String? resolution,
  }) async {
    final extraParts = await _buildContextParts(contextImages);

    final contentParts = <Map<String, dynamic>>[
      ...extraParts,
      {'text': input},
    ];

    final payload = {
      'contents': [
        {'parts': contentParts}
      ],
      'generationConfig': {
        'candidateCount': 1,
        'imageConfig': {
          'aspectRatio': aspectRatio ?? '1:1',
          'imageSize': resolution ?? '1K',
        }
      }
    };

    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview',
      payload: payload,
    );

    final candidates = resp['candidates'];

    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        throw UnexpectedResponseException(
          400,
          'Image generation blocked: ${resp['promptFeedback']}',
        );
      }

      throw UnexpectedResponseException(
        200,
        'Image response missing candidates array',
      );
    }

    final b64s = <String>[];

    for (final candidate in candidates) {
      if (candidate is Map<String, dynamic>) {
        final content = candidate['content'];
        if (content != null && content['parts'] is List) {
          for (final part in content['parts']) {
            if (part['inlineData'] != null && part['inlineData']['data'] is String) {
              b64s.add(part['inlineData']['data']);
            }
          }
        }
      }
    }

    if (b64s.isEmpty) {
      throw UnexpectedResponseException(
        200,
        'No images found in response',
      );
    }

    final result = ImageResult.fromBase64List(
      b64s,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) async {
    final (instr, props) = GeminiPayloads.genericPrompt(additionalInstructions);
    final extraParts = await _buildContextParts(contextImages);

    final tools = useGoogleSearch
        ? <Map<String, dynamic>>[
            {'google_search': {}},
            {'url_context': {}},
          ]
        : null;

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT from ${DateTime.now()} $prompt ###END OF CURRENT USER PROMPT',
      properties: props,
      extraParts: extraParts,
      tools: tools,
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      enforceJson: false,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    String sourcesText = '';

    final candidates = resp['candidates'] as List?;
    if (candidates != null && candidates.isNotEmpty) {
      final candidate = candidates[0] as Map<String, dynamic>;
      final metadata = candidate['groundingMetadata'];

      if (metadata != null && metadata is Map<String, dynamic>) {
        final chunks = metadata['groundingChunks'] as List?;

        if (chunks != null && chunks.isNotEmpty) {
          final sb = StringBuffer();
          sb.writeln('\n\n## Sources');

          bool hasSources = false;

          for (final c in chunks) {
            if (c is Map && c['web'] != null) {
              final web = c['web'];
              final title = web['title']?.toString() ?? 'Source';
              final uri = web['uri']?.toString() ?? '#';

              sb.writeln('- [$title]($uri)');
              hasSources = true;
            }
          }

          if (hasSources) {
            sourcesText = sb.toString();
          }
        }
      }
    }

    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    SimpleTextResult baseResult;

    if (jsonOut != null && jsonOut.containsKey('content')) {
      print('{GEMINI PARSE GENERIC RESULT} CASE 1');
      baseResult = SimpleTextResult.fromJson(
        jsonOut,
        rawJson: jsonEncode(resp),
      );
    } else {
      print('{GEMINI PARSE GENERIC RESULT} CASE 2');
      final rawText = GeminiApiClient.extractRawText(resp) ?? '';

      baseResult = SimpleTextResult(
        fileName: 'answer.md',
        content: rawText,
        commitMessage: 'Generic assistant answer',
        rawJson: jsonEncode(resp),
      );
    }

    final result = SimpleTextResult(
      fileName: baseResult.fileName,
      content: baseResult.content + sourcesText,
      commitMessage: baseResult.commitMessage,
      rawJson: jsonEncode(resp),
    );

    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<MarketingAssistantResult> marketingAssistant(
    String prompt, {
    required List<ContextImage> contextImages,
  }) async {
    final (instr, props) = GeminiPayloads.marketingAssistant(additionalInstructions);
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      extraParts: extraParts,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final jsonOut = _requireJson(resp);
    final result = MarketingAssistantResult.fromJson(
      jsonOut,
      contextImages: contextImages,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  List<_ResolvedPromptScope> _resolvePromptScopes(ProjectConfigSnapshot? configSnapshot) {
    if (configSnapshot == null || configSnapshot.folderPolicies.isEmpty) {
      throw ProjectConfigException('configSnapshot must be provided and contain folder policies.');
    }

    final out = <_ResolvedPromptScope>[];
    final seenRel = <String>{};

    for (final policy in configSnapshot.folderPolicies) {
      if (!seenRel.add(policy.folderRelPath)) continue;

      out.add(
        _ResolvedPromptScope(
          rawScopePath: policy.folderAbsPath,
          relPath: policy.folderRelPath,
          allowedExtensions: policy.effectiveAllowedFileExtensions,
          allowedFileNames: policy.effectiveAllowedFileNames,
          allowedExtensionsSourcePath: policy.allowedFileExtensionsSourcePath,
          isReadOnly: policy.isReadOnly,
        ),
      );
    }

    if (!out.any((s) => !s.isReadOnly)) {
      throw ProjectConfigException(
        'Config snapshot "${configSnapshot.configName}" has only READ-ONLY scopes. '
        'At least one writable scope is required for code-producing workflows.',
      );
    }

    return out;
  }

  String _buildScopePolicyContextSection(List<_ResolvedPromptScope> scopes) {
    if (scopes.isEmpty) return '';

    final sb = StringBuffer()
      ..writeln('### SELECTED WORKFLOW SCOPES AND WRITE POLICY ###')
      ..writeln()
      ..writeln(
          'All generated/modified code file paths must be project-relative and must start with exactly one WRITABLE scope below.')
      ..writeln(
          'Scopes marked READ-ONLY are attached as context only. NEVER output changes for files inside a READ-ONLY scope; such outputs will be ignored.')
      ..writeln(
          'Some scopes additionally allow EXACT file names (e.g. Dockerfile). Those files may be created/updated even without a matching extension — EXCEPT files whose name starts with ".", which are always read-only context.')
      ..writeln(
          'Do not output bare filenames like `App.tsx` when the selected scope is `some_folder`; output `some_folder/...` instead.')
      ..writeln(
          'Do not nest one selected scope inside another, e.g. `bin/other_scope/...` is invalid when both `bin` and `other_scope` are selected.')
      ..writeln();

    for (final scope in scopes) {
      final label = scope.relPath.isEmpty ? '.' : scope.relPath;
      final allowed = scope.allowedExtensions.isEmpty
          ? '(none configured)'
          : (scope.allowedExtensions.toList()..sort()).join(', ');
      final roMarker =
          scope.isReadOnly ? ' — READ-ONLY (context only, never output changes here)' : ' — writable';

      sb.writeln('- Scope: `$label`$roMarker');
      sb.writeln('  - Allowed extensions for this scope: $allowed');

      if (scope.allowedFileNames.isNotEmpty) {
        final names = scope.allowedFileNames.toList()..sort();
        sb.writeln(
            '  - Additionally allowed exact file names: ${names.join(', ')} (names starting with "." are READ-ONLY — never output changes for them)');
      }

      sb.writeln(
          '  - Extension policy source: ${_toProjectRelativePath(scope.allowedExtensionsSourcePath, projectRoot)}');
    }

    return sb.toString();
  }

  /// WP3: write-instruction scope list — WRITABLE scopes only.
  String _scopeFoldersString(List<_ResolvedPromptScope> scopes) {
    final writable = scopes.where((s) => !s.isReadOnly).toList(growable: false);

    if (writable.isEmpty) {
      throw ProjectConfigException('No writable scopes available for write instructions.');
    }

    return writable.map((s) {
      final label = s.relPath.isEmpty ? '.' : s.relPath;
      return "'$label'";
    }).join(', ');
  }

  /// WP3: union of allowed extensions for WRITABLE scopes only
  /// (plan/review tasks may only target writable scopes).
  List<String> _unionAllowedExtensions(List<_ResolvedPromptScope> scopes) {
    final out = <String>{};

    for (final scope in scopes) {
      if (scope.isReadOnly) continue;
      out.addAll(scope.allowedExtensions);
    }

    final list = out.toList()..sort();
    return list;
  }

  List<String>? _withScopePolicyContextSection(
    List<String>? existing,
    List<_ResolvedPromptScope> scopes,
  ) {
    final section = _buildScopePolicyContextSection(scopes);
    final out = <String>[...?existing];

    if (section.trim().isNotEmpty) {
      out.add(section);
    }

    return out.isEmpty ? null : out;
  }

  String _normalizeRelative(String path) {
    var p = path.replaceAll('\\', '/').trim();

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}

class _ResolvedPromptScope {
  final String rawScopePath;
  final String relPath;
  final Set<String> allowedExtensions;
  final Set<String> allowedFileNames;
  final String allowedExtensionsSourcePath;
  final bool isReadOnly;

  const _ResolvedPromptScope({
    required this.rawScopePath,
    required this.relPath,
    required this.allowedExtensions,
    required this.allowedFileNames,
    required this.allowedExtensionsSourcePath,
    required this.isReadOnly,
  });
}
