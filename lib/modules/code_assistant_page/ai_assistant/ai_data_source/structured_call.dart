import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

/// Shaper 2.0 / WP1: one AI stage = one part (instructions + output schema).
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

/// Result of one structured call: the decoded JSON object plus the raw
/// provider response (persisted as `_raw.json` for debugging).
class StructuredCallResult {
  final Map<String, dynamic> json;
  final String rawResponseJson;

  const StructuredCallResult({required this.json, required this.rawResponseJson});

  /// All request payloads auto-inject a `commit_message` property; the work
  /// plan flow reuses it as the per-WP git commit message in auto-run.
  String get commitMessage => (json['commit_message'] ?? '').toString().trim();
}

/// Single home for the scope/write-policy context section that used to be
/// duplicated in all three datasources. Callers (WorkPlanService) build the
/// section and pass it as a normal context section — datasources know
/// nothing about config snapshots anymore.
class ScopePolicyContext {
  ScopePolicyContext._();

  /// Fail-loud guard for code-producing stages.
  static void requireWritableScope(ProjectConfigSnapshot snapshot) {
    if (snapshot.folderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Config snapshot "${snapshot.configName}" has no folder policies.',
      );
    }
    if (snapshot.writeFolderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Config snapshot "${snapshot.configName}" has only READ-ONLY scopes. '
        'At least one writable scope is required for code-producing workflows.',
      );
    }
  }

  /// `'lib', 'test'` — writable scopes only, for write instructions.
  static String writableScopeLabels(ProjectConfigSnapshot snapshot) {
    final writable = snapshot.writeFolderPolicies;
    if (writable.isEmpty) {
      throw ProjectConfigException('No writable scopes available for write instructions.');
    }
    return writable.map((p) {
      final label = p.folderRelPath.isEmpty ? '.' : p.folderRelPath;
      return "'$label'";
    }).join(', ');
  }

  /// Union of allowed extensions across WRITABLE scopes, sorted.
  static List<String> unionWritableExtensions(ProjectConfigSnapshot snapshot) {
    final out = <String>{};
    for (final p in snapshot.writeFolderPolicies) {
      out.addAll(p.effectiveAllowedFileExtensions);
    }
    final list = out.toList()..sort();
    return list;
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
