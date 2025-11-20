import 'persistable_result.dart';

class CodeResult extends PersistableResult {
  final String code;
  final String reprompt;

  CodeResult({
    required this.code,
    required this.reprompt,
  });

  factory CodeResult.fromJson(Map<String, dynamic> json) {
    return CodeResult(
      code: json['code'] as String,
      reprompt: json['reprompt'] as String,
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
