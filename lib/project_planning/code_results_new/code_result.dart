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

  // Convenience forwarder; base class already implements the logic.
  @override
  Future<String> saveToDisk({required String basePath}) => super.saveToDisk(basePath: basePath);

  @override
  Map<String, String> filesToPersist() {
    return {
      // Always write code and reprompt with fixed names
      'code.dart': code,
      'reprompt.txt': reprompt,
    };
  }
}
