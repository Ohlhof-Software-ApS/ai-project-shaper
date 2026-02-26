import 'ai_runtime_gemini_data_source.dart';
import 'ai_runtime_next_action_payload.dart';
import 'ai_runtime_openai_data_source.dart';
import 'ai_runtime_settings.dart';

typedef RuntimePlannerRequester = Future<RuntimeNextActionPayload> Function({
  required RuntimePlannerTurnInput input,
});

typedef RuntimeScreenshotReviewer = Future<RuntimeScreenshotReviewPayload> Function({
  required RuntimeScreenshotReviewInput input,
});

class AiRuntimeAiDataSource {
  final RuntimePlannerRequester _requester;
  final RuntimeScreenshotReviewer _reviewer;

  const AiRuntimeAiDataSource._(this._requester, this._reviewer);

  factory AiRuntimeAiDataSource.fromRequester({
    required RuntimePlannerRequester requester,
    required RuntimeScreenshotReviewer reviewer,
  }) {
    return AiRuntimeAiDataSource._(requester, reviewer);
  }

  Future<RuntimeNextActionPayload> requestNextAction({
    required RuntimePlannerTurnInput input,
  }) {
    return _requester(input: input);
  }

  Future<RuntimeScreenshotReviewPayload> requestScreenshotReview({
    required RuntimeScreenshotReviewInput input,
  }) {
    return _reviewer(input: input);
  }
}

class AiRuntimeAiDataSourceFactory {
  AiRuntimeAiDataSourceFactory._();

  static const bool _geminiRuntimeExecutionEnabled = false;

  static AiRuntimeAiDataSource create(AiRuntimeSettings settings) {
    // Temporary mode: OpenAI-only runtime execution wiring.
    if (settings.hasOpenAiApiKey) {
      final ds = AiRuntimeOpenAiDataSource(settings: settings);
      return AiRuntimeAiDataSource.fromRequester(
        requester: ds.requestNextAction,
        reviewer: ds.requestScreenshotReview,
      );
    }

    // Keep Gemini references dormant for future re-enable, but do not route
    // runtime execution through Gemini while temporary lock is active.
    if (_geminiRuntimeExecutionEnabled && settings.hasGeminiApiKey) {
      final ds = AiRuntimeGeminiDataSource(settings: settings);
      return AiRuntimeAiDataSource.fromRequester(
        requester: ds.requestNextAction,
        reviewer: ds.requestScreenshotReview,
      );
    }

    return AiRuntimeAiDataSource.fromRequester(
      requester: ({required RuntimePlannerTurnInput input}) async => heuristicFallbackForInput(
        input: input,
        reason: 'No OpenAI API key available for runtime planner.',
        diagnostics: settings.toDebugJson(),
      ),
      reviewer: ({required RuntimeScreenshotReviewInput input}) async =>
          heuristicScreenshotReviewFallback(
        input: input,
        reason: 'No OpenAI API key available for runtime screenshot review.',
        diagnostics: settings.toDebugJson(),
      ),
    );
  }
}
