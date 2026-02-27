import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

class FailedJobResult extends PersistableResult {
  final String errorMessage;
  final int? statusCode;
  final String? failureCategory;
  final bool retryable;
  final String? phase;
  final String? detailsCode;
  final Map<String, dynamic>? diagnostics;

  FailedJobResult({
    required this.errorMessage,
    this.statusCode,
    this.failureCategory,
    this.retryable = false,
    this.phase,
    this.detailsCode,
    this.diagnostics,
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

    if ((failureCategory ?? '').trim().isNotEmpty) {
      sb.writeln();
      sb.writeln('**Failure Category:** $failureCategory');
    }

    sb.writeln();
    sb.writeln('**Retryable:** $retryable');

    if ((phase ?? '').trim().isNotEmpty) {
      sb.writeln();
      sb.writeln('**Phase:** $phase');
    }

    if ((detailsCode ?? '').trim().isNotEmpty) {
      sb.writeln();
      sb.writeln('**Details Code:** $detailsCode');
    }

    final map = <String, String>{
      'error.md': sb.toString(),
      if (statusCode != null) 'status_code.txt': statusCode.toString(),
    };

    if (diagnostics != null && diagnostics!.isNotEmpty) {
      map['diagnostics.json'] = const JsonEncoder.withIndent('  ').convert(diagnostics);
    }

    return map;
  }
}
