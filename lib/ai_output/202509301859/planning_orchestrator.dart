// planning_orchestrator.dart

import 'dart:async';

import 'ai_data_source.dart';

import 'feature_deduplicator.dart';
import 'id_generator.dart';
import 'markdown_sanitizer.dart';
import 'planning_models.dart';

class PlanningOrchestrator {
  final AiDataSource ai;
  final MarkdownSanitizer _sanitizer = MarkdownSanitizer();
  final FeatureDeduplicator _dedupe = FeatureDeduplicator();

  PlanningOrchestrator({required this.ai});

  Future<UpdateResult> updateProject({
    required String prompt,
    required String existingDescription,
    required List<FeatureItem> features,
  }) async {
    final safeDesc = _sanitizer.sanitizeText(existingDescription, maxLen: 4000);
    final aiFeatures = features
        .map((f) => AiFeature(
            name: f.name.trim(), description: _sanitizer.stripMarkdown(f.description), isCore: f.isCore))
        .toList();

    final AiSummary sum = await ai
        .proposeUpdatedPlan(
          prompt: prompt.trim().isEmpty ? null : prompt.trim(),
          description: safeDesc,
          features: aiFeatures,
          currentScore: null,
          inspirations: null,
        )
        .timeout(const Duration(seconds: 30));

    final updatedDesc = _sanitizer.collapseWhitespace(_sanitizer.stripMarkdown(sum.optimizedDescription));

    final mapped = sum.features
        .map((af) => FeatureItem(
              id: IdGenerator.newId(),
              name: af.name.trim(),
              description: _sanitizer.stripMarkdown(af.description),
              isCore: af.isCore,
            ))
        .where((f) => f.name.isNotEmpty)
        .toList();

    var deduped = _dedupe.dedupeByName(mapped);
    deduped = _dedupe.ensureBalancedSplit(deduped);

    return UpdateResult(
      updatedDescription: updatedDesc.isEmpty ? safeDesc : updatedDesc,
      updatedFeatures: deduped.isEmpty ? List<FeatureItem>.from(features) : deduped,
    );
  }

  Future<RatingResult> rateProject({
    required String description,
    required List<FeatureItem> features,
  }) async {
    final planningDoc = _composePlanningDoc(description, features);
    final AiRating rating = await ai.rateInput(planningDoc).timeout(const Duration(seconds: 20));

    double clampScore(double v) => v.clamp(0.0, 10.0);
    final score = double.parse(clampScore(rating.score).toStringAsFixed(1));

    return RatingResult(
      score: score,
      reasoning: _sanitizer.collapseWhitespace(rating.reasoning).isEmpty
          ? 'Automated assessment completed.'
          : _sanitizer.collapseWhitespace(rating.reasoning),
      guidance: _sanitizer.collapseWhitespace(rating.guidance).isEmpty
          ? 'Add measurable success metrics and clarify ownership.'
          : _sanitizer.collapseWhitespace(rating.guidance),
      timestamp: DateTime.now(),
    );
  }

  Future<UpdateResult> autoCompleteProject({
    required String? prompt,
    required String description,
    required List<FeatureItem> features,
    required RatingResult? rating,
  }) async {
    final ideas = await ai.searchForInspiration(description).timeout(const Duration(seconds: 25));

    final aiFeatures = features
        .map((f) => AiFeature(
            name: f.name.trim(), description: _sanitizer.stripMarkdown(f.description), isCore: f.isCore))
        .toList();

    final AiSummary sum = await ai
        .proposeUpdatedPlan(
          prompt: prompt?.trim().isEmpty ?? true ? null : prompt!.trim(),
          description: _sanitizer.sanitizeText(description, maxLen: 4000),
          features: aiFeatures,
          currentScore: rating?.score,
          inspirations: ideas,
        )
        .timeout(const Duration(seconds: 45));

    final updatedDesc = _sanitizer.collapseWhitespace(_sanitizer.stripMarkdown(sum.optimizedDescription));

    final mapped = sum.features
        .map((af) => FeatureItem(
              id: IdGenerator.newId(),
              name: af.name.trim(),
              description: _sanitizer.stripMarkdown(af.description),
              isCore: af.isCore,
            ))
        .where((f) => f.name.isNotEmpty)
        .toList();

    var deduped = _dedupe.dedupeByName(mapped);
    deduped = _dedupe.ensureBalancedSplit(deduped);

    return UpdateResult(
      updatedDescription: updatedDesc.isEmpty ? _sanitizer.stripMarkdown(description) : updatedDesc,
      updatedFeatures: deduped.isEmpty ? List<FeatureItem>.from(features) : deduped,
    );
  }

  String _composePlanningDoc(String description, List<FeatureItem> features) {
    final buf = StringBuffer();
    buf.writeln('Project Description:');
    buf.writeln(_sanitizer.stripMarkdown(description));
    buf.writeln('\nFeatures:');
    for (final f in features) {
      buf.writeln('- ${f.isCore ? '[CORE] ' : ''}${f.name}: ${_sanitizer.stripMarkdown(f.description)}');
    }
    return buf.toString();
  }
}
