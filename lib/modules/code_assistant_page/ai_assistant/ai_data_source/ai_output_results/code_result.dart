import 'package:ai_project_shaper/constants.dart';

import 'persistable_result.dart';

class CodeResult extends PersistableResult {
  final String code;
  final String reprompt;

  CodeResult({
    required this.code,
    required this.reprompt,
    required String commitMessage,
    String? rawJson,
  }) : super(commitMessage: commitMessage, rawJson: rawJson);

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
  Map<String, String> filesToPersist() {
    return {
      // Always write code and reprompt with fixed names
      'code.dart': code,
      'reprompt.txt': reprompt,
    };
  }
}
