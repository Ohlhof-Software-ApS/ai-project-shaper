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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

import 'claude_api_client.dart';
import 'claude_request_payload.dart';

class ClaudeDataSource extends AiDataSource {
  ClaudeDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    String model = 'claude-fable-5',
    ClaudeApiClient? apiClient,
  })  : _client = apiClient ?? ClaudeApiClient(apiKey: apiKey),
        _model = model;

  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  final String apiKey;
  final ClaudeApiClient _client;
  final String _model;

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];

    final parts = <Map<String, dynamic>>[];
    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            b64 = base64Encode(await file.readAsBytes());
          }
        } catch (_) {
          continue;
        }
      }

      if (b64 != null) {
        parts.add({'type': 'text', 'text': 'Context image: ${img.description}'});
        parts.add(ClaudeRequestPayload.inlineImagePart(base64: b64, mimeType: img.mimeType));
      }
    }
    return parts;
  }

  Map<String, dynamic> _requireJson(Map<String, dynamic> resp) {
    final jsonOut = ClaudeApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(
        200,
        'Structured JSON not found in Claude response.',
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
    final (instr, props) = ClaudePayloads.continueCoding(additionalInstructions, _scopeFoldersString(scopes));

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: '',
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodeUpdateResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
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
    final (instr, props) = ClaudePayloads.createImplementationPlan(
      additionalInstructions,
      scopeFoldersStr: _scopeFoldersString(scopes),
      allowedExtensions: _unionAllowedExtensions(scopes),
    );

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodePlanResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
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
    final (instr, props) = ClaudePayloads.reviewImplementation(
      additionalIns: additionalInstructions,
      acceptanceCriteria: acceptanceCriteria,
      coreFolder: _scopeFoldersString(scopes),
      allowedExtensions: _unionAllowedExtensions(scopes),
    );

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodePlanResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 1,
    String background = 'auto',
    String? aspectRatio,
    String? resolution,
    List<ContextImage>? contextImages,
  }) async {
    // Anthropic API strictly does not generate images; only reads them.
    throw UnsupportedError('Claude API is multimodal input only. It cannot generate output images. '
        'Please switch to Gemini or OpenAI in your Image Provider settings.');
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  }) async {
    final (instr, props) = ClaudePayloads.imagineArtwork();
    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = ArtworkDescriptionResult.fromJson(_requireJson(resp));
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
    final (instr, props) = ClaudePayloads.genericPrompt(additionalInstructions);

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT ###\n$prompt\n### END CURRENT USER PROMPT ###',
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      enforceJson: false,
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final rawText = ClaudeApiClient.extractRawText(resp) ?? '';

    final result = SimpleTextResult(
      fileName: 'answer.md',
      content: rawText,
      commitMessage: 'Generic assistant answer',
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
    final (instr, props) = ClaudePayloads.marketingAssistant(additionalInstructions);
    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = MarketingAssistantResult.fromJson(_requireJson(resp),
        contextImages: contextImages, rawJson: jsonEncode(resp));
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

  String _toProjectRelativePath(String path, String root) {
    var p = path.replaceAll('\\', '/').trim();
    final r = root.replaceAll('\\', '/').trim();
    if (p == r) return '';
    if (p.startsWith('$r/')) return _normalizeRelative(p.substring(r.length + 1));
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    return _normalizeRelative(p);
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
