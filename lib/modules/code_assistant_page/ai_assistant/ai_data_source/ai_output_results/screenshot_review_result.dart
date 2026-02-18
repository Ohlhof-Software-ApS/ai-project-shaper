//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart

import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

class ScreenshotReviewResult extends PersistableResult {
  final int score; // 0-100
  final bool passed;
  final String summary; // markdown

  ScreenshotReviewResult({
    required this.score,
    required this.passed,
    required this.summary,
    required String commitMessage,
  }) : super(commitMessage: commitMessage);

  static List<JsonPropery> payloadProperties() => [
        NumberPropery('score', minimum: 0, maximum: 100),
        // Use 0/1 integer for safer boolean mapping in schema
        NumberPropery('passed_int', minimum: 0, maximum: 1),
        StringPropery('summary', maxLength: 10000),
      ];

  factory ScreenshotReviewResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();

    bool passedVal = false;
    if (json.containsKey('passed')) {
      passedVal = json['passed'] == true;
    } else if (json.containsKey('passed_int')) {
      passedVal = (json['passed_int'] as num).toInt() == 1;
    }

    return ScreenshotReviewResult(
      score: (json['score'] as num).toInt(),
      passed: passedVal,
      summary: (json['summary'] ?? '').toString(),
      commitMessage: cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'score': score,
        'passed': passed,
        'summary': summary,
      };

  @override
  Map<String, String> filesToPersist() {
    return {
      'review_summary.md': summary,
      'score.txt': '$score',
      'result.txt': passed ? 'PASSED' : 'FAILED',
    };
  }
}
//TODO Add `String? originalImageBase64` field to `ScreenshotReviewResult`. Update constructor to accept it. Implement `copyWith` method. Update `filesToPersist` to return `{'screenshot.png': originalImageBase64}` if it is not null. Override `saveToDisk` to iterate through files; if the key is `screenshot.png`, decode base64 and write as bytes, otherwise use default string writing behavior via `PersistantFileHelper`.
