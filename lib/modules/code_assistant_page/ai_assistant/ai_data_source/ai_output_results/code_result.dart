import 'package:ai_project_shaper/constants.dart';

import 'persistable_result.dart';
import 'persistant_file_helper.dart';

/// Legacy single-file code result.
///
/// This result type predates the current multi-file `CodeUpdateResult` flow.
/// It has no trustworthy project-relative output path beyond the fixed
/// placeholder `code.dart`, so actual code persistence must be fail-closed.
///
/// If this type is still reached by an old/manual flow:
/// - `reprompt.txt` remains a planning/meta artifact.
/// - `_raw.json` remains a planning/meta artifact.
/// - `code.dart` is treated as generated code and therefore requires explicit
///   selected-scope persistence. Because `code.dart` is a bare file name, it
///   will normally be skipped by strict scope policy instead of being silently
///   routed into the first configured folder.
class CodeResult extends PersistableResult {
  final String code;
  final String reprompt;

  CodeResult({
    required this.code,
    required this.reprompt,
    required super.commitMessage,
    super.rawJson,
  });

  factory CodeResult.fromJson(Map<String, dynamic> json, {String? rawJson}) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return CodeResult(
      code: json['code'] as String,
      reprompt: json['reprompt'] as String,
      commitMessage: cm,
      rawJson: rawJson,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'reprompt': reprompt,
      };

  @override
  bool shouldPersistUsingStrictSelectedScopes(String relativePath) {
    final rel = PersistantFileHelper.sanitizeRelativePath(relativePath.trim());
    if (rel.isEmpty) return false;

    final lower = rel.toLowerCase();

    if (lower == '_raw.json' || lower.endsWith('/_raw.json')) return false;
    if (lower == 'reprompt.txt' || lower.endsWith('/reprompt.txt')) return false;

    // `code.dart` is actual generated code, not a report artifact.
    return lower == 'code.dart' || lower.endsWith('/code.dart');
  }

  @override
  Map<String, String> filesToPersist() {
    return {
      'code.dart': code,
      'reprompt.txt': reprompt,
    };
  }
}
