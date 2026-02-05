import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:flutter/foundation.dart';

/// Central factory to choose the AI data source at runtime, honoring a
/// user-selected provider with sensible fallbacks.
///
/// Behavior
/// - Default preference is Gemini when available; if not, OpenAI; if neither
///   key is configured, Gemini is used (and will likely error until a key is provided).
/// - The selection can be changed at runtime via [setPreferredProvider].
/// - Explicit BlackForest flows in the app intentionally bypass this factory.
enum AiProvider { gemini, openai }

class AiSourceFactory {
  AiSourceFactory._();

  /// Holds the user-selected provider. When null, default selection applies
  /// (Gemini preferred when available).
  static AiProvider? _userPreferred;

  /// Notifier exposing the current effective provider for UI widgets.
  static final ValueNotifier<AiProvider> providerNotifier =
      ValueNotifier<AiProvider>(_computeEffective());

  /// Returns the current effective provider (taking availability into account).
  static AiProvider effectiveProvider() => providerNotifier.value;

  /// Create a new AiDataSource instance for the current effective provider.
  static AiDataSource preferred() {
    final p = effectiveProvider();
    switch (p) {
      case AiProvider.gemini:
        return GeminiDataSource(apiKey: kGeminiApiKey);
      case AiProvider.openai:
        return OpenAiDataSource(apiKey: kOpenAiApiKey);
    }
  }

  /// Update the user-selected provider. If the chosen provider is not
  /// available (no API key), the effective provider will fall back to the
  /// other available one (if any), otherwise remain the chosen one and likely
  /// fail on first use.
  static void setPreferredProvider(AiProvider provider) {
    _userPreferred = provider;
    providerNotifier.value = _computeEffective();
  }

  /// Returns true if the provider has a configured API key.
  static bool isAvailable(AiProvider provider) {
    switch (provider) {
      case AiProvider.gemini:
        return kGeminiApiKey.trim() != kUnknown;
      case AiProvider.openai:
        return kOpenAiApiKey.trim() != kUnknown;
    }
  }

  /// Provider label helper for UI.
  static String providerLabel(AiProvider p) {
    switch (p) {
      case AiProvider.gemini:
        return 'Gemini';
      case AiProvider.openai:
        return 'OpenAI';
    }
  }

  /// Compute current effective provider based on user preference and
  /// availability. Default preference is Gemini when available.
  static AiProvider _computeEffective() {
    final hasGemini = isAvailable(AiProvider.gemini);
    final hasOpenAi = isAvailable(AiProvider.openai);

    // If user explicitly chose one, honor it when possible, else fall back.
    if (_userPreferred != null) {
      final chosen = _userPreferred!;
      if (isAvailable(chosen)) return chosen;
      // Fallback to the other one if available
      final other = chosen == AiProvider.gemini ? AiProvider.openai : AiProvider.gemini;
      if (isAvailable(other)) return other;
      // Neither available -> default to chosen (will likely error on use)
      return chosen;
    }

    // Default path: Gemini preferred
    if (hasGemini) return AiProvider.gemini;
    if (hasOpenAi) return AiProvider.openai;

    // No keys -> default to Gemini
    return AiProvider.gemini;
  }
}
//TODO Update `AiSourceFactory` to include a separate preference for image generation. 1. Add a static field `_imagePreferred` and a `ValueNotifier<AiProvider> imageProviderNotifier` initialized with a default. 2. Implement `preferredImageGenerator()` which returns an `AiDataSource` based on `_imagePreferred` (defaulting to the general effective provider logic if not explicitly set). 3. Implement `setImagePreferredProvider(AiProvider provider)` to update the preference.
