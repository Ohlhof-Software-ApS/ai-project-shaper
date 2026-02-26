import 'ai_runtime_gemini_data_source.dart';
import 'ai_runtime_next_action_payload.dart';
import 'ai_runtime_openai_data_source.dart';
import 'ai_runtime_settings.dart';

typedef RuntimePlannerRequester = Future<RuntimeNextActionPayload> Function({
  required RuntimePlannerTurnInput input,
});

class AiRuntimeAiDataSource {
  final RuntimePlannerRequester _requester;

  const AiRuntimeAiDataSource._(this._requester);

  factory AiRuntimeAiDataSource.fromRequester(RuntimePlannerRequester requester) {
    return AiRuntimeAiDataSource._(requester);
  }

  Future<RuntimeNextActionPayload> requestNextAction({
    required RuntimePlannerTurnInput input,
  }) {
    return _requester(input: input);
  }
}

class AiRuntimeAiDataSourceFactory {
  AiRuntimeAiDataSourceFactory._();

  static AiRuntimeAiDataSource create(AiRuntimeSettings settings) {
    final effectiveProvider = settings.effectiveProvider;

    if (effectiveProvider == RuntimeAiProvider.gemini) {
      if (settings.hasGeminiApiKey) {
        final ds = AiRuntimeGeminiDataSource(settings: settings);
        return AiRuntimeAiDataSource.fromRequester(ds.requestNextAction);
      }
      if (settings.hasOpenAiApiKey) {
        final ds = AiRuntimeOpenAiDataSource(settings: settings);
        return AiRuntimeAiDataSource.fromRequester(ds.requestNextAction);
      }
      return AiRuntimeAiDataSource.fromRequester(
        ({required RuntimePlannerTurnInput input}) async => heuristicFallbackForInput(
          input: input,
          reason: 'No API key available for Gemini/OpenAI runtime planner.',
          diagnostics: settings.toDebugJson(),
        ),
      );
    }

    // OpenAI (or auto defaulting to OpenAI)
    if (settings.hasOpenAiApiKey) {
      final ds = AiRuntimeOpenAiDataSource(settings: settings);
      return AiRuntimeAiDataSource.fromRequester(ds.requestNextAction);
    }
    if (settings.hasGeminiApiKey) {
      final ds = AiRuntimeGeminiDataSource(settings: settings);
      return AiRuntimeAiDataSource.fromRequester(ds.requestNextAction);
    }

    return AiRuntimeAiDataSource.fromRequester(
      ({required RuntimePlannerTurnInput input}) async => heuristicFallbackForInput(
        input: input,
        reason: 'No API key available for OpenAI/Gemini runtime planner.',
        diagnostics: settings.toDebugJson(),
      ),
    );
  }
}
