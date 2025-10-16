//beginning of new file. file name: lib/project_planning/image_rating/image_rating_result.dart

import 'dart:convert';

import 'package:ai_project_shaper/project_planning/code_results_new/persistable_result.dart';
import 'package:ai_project_shaper/project_planning/open_ai/open_ai_json_property.dart';

class ImageRatingResult extends PersistableResult {
  final double rating; // normalized 0.0..1.0
  final String explanation;
  final String improvementsTips;

  ImageRatingResult({
    required this.rating,
    required this.explanation,
    required this.improvementsTips,
  });

  static List<JsonPropery> payloadProperties() => [
        NumberPropery('rating', minimum: 0, maximum: 1),
        StringPropery('explanation', maxLength: 12000),
        StringPropery('improvements_tips', maxLength: 12000),
      ];

  factory ImageRatingResult.fromJson(Map<String, dynamic> json) {
    return ImageRatingResult(
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 0.0,
      explanation: (json['explanation'] ?? '').toString(),
      improvementsTips: (json['improvements_tips'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'rating': rating,
        'explanation': explanation,
        'improvements_tips': improvementsTips,
      };

  @override
  Map<String, String> filesToPersist() {
    final md = StringBuffer()
      ..writeln('# Image Rating')
      ..writeln()
      ..writeln('- Rating: ${(rating * 100).toStringAsFixed(1)}%')
      ..writeln()
      ..writeln('## Explanation')
      ..writeln(explanation)
      ..writeln()
      ..writeln('## Improvement Tips')
      ..writeln(improvementsTips);

    return {
      'image_rating.md': md.toString(),
      'image_rating.json': const JsonEncoder.withIndent('  ').convert(toJson()),
    };
  }
}
