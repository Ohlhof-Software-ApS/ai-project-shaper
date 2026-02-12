import 'dart:convert';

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
    String? commitMessage,
  }) : super(commitMessage: commitMessage);

  static List<JsonPropery> payloadProperties() => [
        NumberPropery('score', minimum: 0, maximum: 100),
        // Gemini doesn't always support boolean types in schema perfectly in all versions, but let's try boolean or integer 0/1
        // Using integer 0/1 for max compatibility if needed, but standardizing on boolean for now as typical.
        // Actually, let's use boolean.
        // BooleanProperty not in open_ai_json_property.dart? Let's check.
        // It seems JsonPropertyType only has number, array, string, object. 
        // We'll map passed to an integer (0 = false, 1 = true) to be safe with the schema builder available.
        NumberPropery('passed_int', minimum: 0, maximum: 1),
        StringPropery('summary', maxLength: 10000),
      ];

  factory ScreenshotReviewResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? '').toString();
    
    // Handle passed_int or passed if boolean works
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
      commitMessage: cm.isEmpty ? null : cm,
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
