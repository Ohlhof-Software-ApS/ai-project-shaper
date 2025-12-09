import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';

/// Central factory to choose the best available AI data source at runtime.
///
/// Preference order:
/// 1) OpenAI (if OPEN_AI_KEY is provided)
/// 2) Gemini (if GEMINI_API_KEY is provided)
/// 3) Fallback to OpenAI with the (likely missing) key to keep behavior
///    predictable (will error with Unauthorized on first call)
class AiSourceFactory {
  AiSourceFactory._();

  static AiDataSource preferred() {
    final hasOpenAi = (kOpenAiApiKey.trim() != kUnknown);
    if (hasOpenAi) return OpenAiDataSource(apiKey: kOpenAiApiKey);

    final hasGemini = (kGeminiApiKey.trim() != kUnknown);
    if (hasGemini) return GeminiDataSource(apiKey: kGeminiApiKey);

    // Fallback (will likely throw Unauthorized when used)
    return OpenAiDataSource(apiKey: kOpenAiApiKey);
  }
}
//TODO In lib/modules/code_assistant_page/ai_assistant/ai_source_factory.dart: Introduce enum AiProvider { gemini, openai }. Add static private field to hold current provider (default null) and expose: (a) AiProvider get currentProvider; (b) void setPreferred(AiProvider p); (c) bool isAvailable(AiProvider p). Update preferred() to honor the current provider if set: return GeminiDataSource when provider is gemini and key present; otherwise fallback to OpenAI if available; otherwise return the originally requested provider instance (will likely error at runtime). If no provider has been set yet (first call), pick initial provider as: Gemini if kGeminiApiKey != kUnknown; else OpenAI if kOpenAiApiKey != kUnknown; else Gemini. Keep existing imports and remove the rigid OpenAI-first preference.
