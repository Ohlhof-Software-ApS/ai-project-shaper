import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

class FailedJobResult extends PersistableResult {
  final String errorMessage;
  final int? statusCode;

  FailedJobResult({
    required this.errorMessage,
    this.statusCode,
    String? rawJson,
  }) : super(commitMessage: kEmptyCm, rawJson: rawJson);

  @override
  Map<String, String> filesToPersist() {
    final sb = StringBuffer()
      ..writeln('# Job Failed')
      ..writeln()
      ..writeln('**Error:** $errorMessage');
    if (statusCode != null) {
      sb.writeln();
      sb.writeln('**Status Code:** $statusCode');
    }
    return {
      'error.md': sb.toString(),
      if (statusCode != null) 'status_code.txt': statusCode.toString(),
    };
  }
}
