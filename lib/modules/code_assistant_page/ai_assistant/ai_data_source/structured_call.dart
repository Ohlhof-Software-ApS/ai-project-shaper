import 'dart:async';
import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

/// Shaper 2.0: one AI stage = one part (instructions + output schema).
///
/// Mirrors the API's `AiFeaturePayloadPart`: providers are dumb executors,
/// every new capability (plan craft, plan revise, WP execute, plan review, …)
/// is just a new part class. Provider choice never changes a part.
abstract class StructuredCallPart {
  String get systemInstructions;
  List<JsonPropery> get properties;

  /// JSON-schema name (OpenAI strict mode); harmless for the other providers.
  String get outputName;

  /// Short description of the output object (OpenAI strict mode).
  String get outputDescription;
}

/// Token/duration accounting for one structured call (the API's D4 "cost
/// transparency instead of budget limits"). Extracted from the raw provider
/// response so datasources need no changes:
/// - Gemini: `usageMetadata.promptTokenCount / candidatesTokenCount (+thoughts)`, `modelVersion`
/// - Claude / OpenAI Responses: `usage.input_tokens / output_tokens`, `model`
class StructuredCallUsage {
  final int inputTokens;
  final int outputTokens;
  final String model;

  const StructuredCallUsage({required this.inputTokens, required this.outputTokens, this.model = ''});

  static const StructuredCallUsage zero = StructuredCallUsage(inputTokens: 0, outputTokens: 0);

  bool get isKnown => inputTokens > 0 || outputTokens > 0;

  static StructuredCallUsage fromRawResponse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return zero;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return zero;

      final model = (decoded['modelVersion'] ?? decoded['model'] ?? '').toString();

      final um = decoded['usageMetadata'];
      if (um is Map) {
        return StructuredCallUsage(
          inputTokens: _int(um['promptTokenCount']),
          outputTokens: _int(um['candidatesTokenCount']) + _int(um['thoughtsTokenCount']),
          model: model,
        );
      }

      final u = decoded['usage'];
      if (u is Map) {
        return StructuredCallUsage(
          inputTokens: _int(u['input_tokens']),
          outputTokens: _int(u['output_tokens']),
          model: model,
        );
      }
    } catch (_) {}
    return zero;
  }

  /// `84.2k in / 12.1k out`
  String get label =>
      isKnown ? '${_k(inputTokens)} in / ${_k(outputTokens)} out tokens' : 'token usage unknown';

  Map<String, dynamic> toJson() => {'inputTokens': inputTokens, 'outputTokens': outputTokens, 'model': model};

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

  static int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? 0;
  }
}

/// Result of one structured call: the decoded JSON object plus the raw
/// provider response (persisted as `_raw.json` for debugging).
class StructuredCallResult {
  final Map<String, dynamic> json;
  final String rawResponseJson;

  const StructuredCallResult({required this.json, required this.rawResponseJson});

  /// All request payloads auto-inject a `commit_message` property; the work
  /// plan flow reuses it as the per-WP git commit message in auto-run.
  String get commitMessage => (json['commit_message'] ?? '').toString().trim();

  StructuredCallUsage get usage => StructuredCallUsage.fromRawResponse(rawResponseJson);
}

/// The API executors' proven retry semantics, ported for the build stages:
/// 3 attempts, 5 s / 30 s backoff, retry ONLY on failures the datasources
/// flagged retryable (429, 5xx, 408, network, parse). 400/401 fail at once.
///
/// Manual mode gets the re-run button anyway; auto-run is where a single
/// rate-limit blip used to kill a whole night's run.
class StructuredCallRetry {
  StructuredCallRetry._();

  static const List<Duration> defaultBackoffs = [Duration(seconds: 5), Duration(seconds: 30)];

  static Future<T> run<T>(
    Future<T> Function() call, {
    int attempts = 3,
    List<Duration> backoffs = defaultBackoffs,
    void Function(int attempt, Object error, Duration wait)? onRetry,
  }) async {
    Object? last;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        return await call();
      } catch (e) {
        last = e;
        final retryable = e is AiApiException ? e.retryable : (e is TimeoutException);
        if (!retryable || attempt == attempts) rethrow;
        final wait = backoffs[(attempt - 1).clamp(0, backoffs.length - 1)];
        onRetry?.call(attempt, e, wait);
        await Future<void>.delayed(wait);
      }
    }
    throw last ?? StateError('retry loop ended without result');
  }
}

/// Single home for the scope/write-policy context section. Callers
/// (WorkPlanService) build the section and pass it as a normal context
/// section — datasources know nothing about config snapshots.
class ScopePolicyContext {
  ScopePolicyContext._();

  /// Fail-loud guard for code-producing stages.
  static void requireWritableScope(ProjectConfigSnapshot snapshot) {
    if (snapshot.folderPolicies.isEmpty) {
      throw ProjectConfigException('Config snapshot "${snapshot.configName}" has no folder policies.');
    }
    if (snapshot.writeFolderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Config snapshot "${snapshot.configName}" has only READ-ONLY scopes. '
        'At least one writable scope is required for code-producing workflows.',
      );
    }
  }

  /// The "SELECTED WORKFLOW SCOPES AND WRITE POLICY" context section.
  /// Wording kept verbatim from the previous datasource implementations.
  static String buildSection(ProjectConfigSnapshot snapshot) {
    if (snapshot.folderPolicies.isEmpty) return '';

    final root = snapshot.projectRootPath;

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

    for (final policy in snapshot.folderPolicies) {
      final label = policy.folderRelPath.isEmpty ? '.' : policy.folderRelPath;
      final allowed = policy.effectiveAllowedFileExtensions.isEmpty
          ? '(none configured)'
          : (policy.effectiveAllowedFileExtensions.toList()..sort()).join(', ');
      final roMarker =
          policy.isReadOnly ? ' — READ-ONLY (context only, never output changes here)' : ' — writable';

      sb.writeln('- Scope: `$label`$roMarker');
      sb.writeln('  - Allowed extensions for this scope: $allowed');

      if (policy.effectiveAllowedFileNames.isNotEmpty) {
        final names = policy.effectiveAllowedFileNames.toList()..sort();
        sb.writeln(
            '  - Additionally allowed exact file names: ${names.join(', ')} (names starting with "." are READ-ONLY — never output changes for them)');
      }

      sb.writeln(
          '  - Extension policy source: ${_toProjectRelative(policy.allowedFileExtensionsSourcePath, root)}');
    }

    return sb.toString();
  }

  static String _toProjectRelative(String path, String root) {
    var p = path.replaceAll('\\', '/').trim();
    final r = root.replaceAll('\\', '/').trim();
    if (p == r) return '';
    if (p.startsWith('$r/')) p = p.substring(r.length + 1);
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
