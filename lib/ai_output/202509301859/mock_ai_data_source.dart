// mock_ai_data_source.dart

import 'dart:math';

import 'ai_data_source.dart';

class MockAiDataSource implements AiDataSource {
  final Random _rand = Random();

  @override
  Future<AiRating> rateInput(String prompt) async {
    await Future.delayed(const Duration(milliseconds: 600));
    final lenFactor = (prompt.length / 500).clamp(0, 1);
    final featuresHint = RegExp(r"^-", multiLine: true).allMatches(prompt).length;
    final coverage = (4 + featuresHint * 1.2).clamp(0, 10).toDouble();
    final clarity = (5 + lenFactor * 5).clamp(0, 10).toDouble();
    final score = double.parse(((clarity * 0.6) + (coverage * 0.4)).toStringAsFixed(1));
    return AiRating(
      score: score,
      reasoning: 'Assessed clarity and feature coverage from provided plan.',
      guidance: score >= 8
          ? 'Strong plan. Refine acceptance criteria and delivery milestones.'
          : 'Add measurable success metrics and clarify ownership for each core feature.',
    );
  }

  @override
  Future<AiSummary> createSummary({required String newPrompt, String? existingSummary}) async {
    await Future.delayed(const Duration(milliseconds: 800));
    final strengthen = [
      'tighten MVP scope',
      'clarify success metrics',
      'improve onboarding',
      'optimize performance',
      'streamline collaboration',
    ]..shuffle(_rand);

    final desc = '${(existingSummary ?? '').trim()}\n\nUpdate: Focus to ${strengthen.take(2).join(' and ')}. ${newPrompt.isNotEmpty ? 'Prompt aligned: $newPrompt.' : ''}';

    final features = <AiFeature>[
      AiFeature(name: 'Authentication', description: 'Secure sign-in with magic links.', isCore: true),
      AiFeature(name: 'Project Board', description: 'Kanban board for tracking work.', isCore: true),
      AiFeature(name: 'Notifications', description: 'Email and in-app alerts.', isCore: false),
      if (_rand.nextBool())
        AiFeature(name: 'Metrics & Insights', description: 'Dashboards for adoption and retention.', isCore: false),
    ];

    return AiSummary(
      optimizedDescription: desc,
      markdownDescription: desc,
      features: features,
    );
  }

  @override
  Future<List<String>> searchForInspiration(String description) async {
    await Future.delayed(const Duration(milliseconds: 700));
    final ideas = [
      'accessibility (WCAG 2.2)',
      'offline-first patterns',
      'role-based access control',
      'error budgets and SLOs',
      'keyboard navigation & shortcuts',
      'export/import flows',
      'observability and tracing',
      'progressive enhancement',
    ]..shuffle(_rand);
    return ideas.take(4).toList();
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return CodeResult(code: '// functionality for: $prompt', language: 'dart');
  }

  @override
  Future<CodeResult> codeUi(String prompt) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return CodeResult(code: '// UI for: $prompt', language: 'dart');
  }

  @override
  Future<CodeRefactoringResult> askForRefactoring(String prompt) async {
    await Future.delayed(const Duration(milliseconds: 300));
    return CodeRefactoringResult(diff: '--- a/file\n+++ b/file\n', rationale: 'Improve readability.');
  }

  @override
  Future<AiSummary> proposeUpdatedPlan({
    String? prompt,
    required String description,
    required List<AiFeature> features,
    double? currentScore,
    List<String>? inspirations,
  }) async {
    await Future.delayed(const Duration(seconds: 1));

    final extraFocus = [
      'reduce time-to-first-value',
      'enable cross-team collaboration',
      'enhance reliability under load',
      'prioritize mobile responsiveness',
      'invest in test automation',
    ]..shuffle(_rand);

    final inspSuffix = (inspirations != null && inspirations.isNotEmpty)
        ? ' Incorporated ${inspirations.take(2).join(' & ')}.'
        : '';

    final scoreNote = currentScore != null ? ' Considered rating ${currentScore.toStringAsFixed(1)}/10.' : '';

    final updatedDescription =
        '${description.trim()}\n\nPlan update: Focus to ${extraFocus.take(2).join(' and ')}.${prompt != null && prompt.isNotEmpty ? ' Prompt: $prompt.' : ''}$inspSuffix$scoreNote';

    final outFeatures = <AiFeature>[
      ...features.map((f) {
        final maybeExtra = _rand.nextBool() && f.description.length < 140 ? ' Emphasize usability and resilience.' : '';
        return AiFeature(name: f.name, description: f.description + maybeExtra, isCore: f.isCore);
      }),
    ];

    if (_rand.nextBool()) {
      outFeatures.add(AiFeature(
        name: 'A11y Enhancements',
        description: 'Implement focus management, ARIA labels, and high-contrast themes.',
        isCore: false,
      ));
    }

    return AiSummary(
      optimizedDescription: updatedDescription,
      markdownDescription: updatedDescription,
      features: outFeatures,
    );
  }
}
