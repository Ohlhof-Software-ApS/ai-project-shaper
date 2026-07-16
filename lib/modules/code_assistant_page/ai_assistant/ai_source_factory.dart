import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:flutter/foundation.dart';

/**
 * enum AiProvider { gemini, openai, claude } // <-- Added claude

// Inside AiSourceFactory:
static AiDataSource create({required String projectRoot, required String additionalInstructions}) {
  final p = effectiveProvider();
  switch (p) {
    case AiProvider.gemini:
      return GeminiDataSource(apiKey: kGeminiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
    case AiProvider.openai:
      return OpenAiDataSource(apiKey: kOpenAiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
    case AiProvider.claude:
      return ClaudeDataSource(apiKey: kClaudeApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
  }
}

static bool isAvailable(AiProvider provider) {
  switch (provider) {
    case AiProvider.gemini: return kGeminiApiKey.trim() != kUnknown;
    case AiProvider.openai: return kOpenAiApiKey.trim() != kUnknown;
    case AiProvider.claude: return kClaudeApiKey.trim() != kUnknown;
  }
}

static String providerLabel(AiProvider p) {
  switch (p) {
    case AiProvider.gemini: return 'Gemini';
    case AiProvider.openai: return 'OpenAI';
    case AiProvider.claude: return 'Claude';
  }
}

 */

/// Central factory to choose the AI data source at runtime, honoring a
/// user-selected provider with sensible fallbacks.
///
/// Behavior
/// - Default preference is Gemini when available; if not, OpenAI; if neither
///   key is configured, Gemini is used (and will likely error until a key is provided).
/// - The selection can be changed at runtime via [setPreferredProvider].
/// - Explicit BlackForest flows in the app intentionally bypass this factory.
enum AiProvider { gemini, openai, claude }

class AiSourceFactory {
  AiSourceFactory._();

  /// Holds the user-selected provider for general tasks. When null, default selection applies.
  static AiProvider? _userPreferred;

  /// Holds the user-selected provider for image generation. When null, defaults to effective general provider or Gemini.
  static AiProvider? _imagePreferred;

  /// Notifier exposing the current effective provider for UI widgets (Text/Code).
  static final ValueNotifier<AiProvider> providerNotifier = ValueNotifier<AiProvider>(_computeEffective());

  /// Notifier exposing the current effective provider for Image Generation.
  static final ValueNotifier<AiProvider> imageProviderNotifier =
      ValueNotifier<AiProvider>(_computeEffectiveImage());

  /// Returns the current effective provider (taking availability into account).
  static AiProvider effectiveProvider() => providerNotifier.value;

  /// Returns the current effective image provider.
  static AiProvider effectiveImageProvider() => imageProviderNotifier.value;

  /// Create a new AiDataSource instance for the current effective provider (Text/Code).
  static AiDataSource create({required String projectRoot, required String additionalInstructions}) {
    final p = effectiveProvider();
    switch (p) {
      case AiProvider.gemini:
        return GeminiDataSource(
            apiKey: kGeminiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
      case AiProvider.openai:
        return OpenAiDataSource(
            apiKey: kOpenAiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
      case AiProvider.claude:
        return ClaudeDataSource(
            apiKey: kClaudeApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
    }
  }

  /// Create a new AiDataSource instance for the current effective image provider.
  static AiDataSource createImageGenerator(
      {required String projectRoot, required String additionalInstructions}) {
    final p = effectiveImageProvider();
    switch (p) {
      case AiProvider.gemini:
        return GeminiDataSource(
            apiKey: kGeminiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
      case AiProvider.openai:
        return OpenAiDataSource(
            apiKey: kOpenAiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
      case AiProvider.claude:
        return GeminiDataSource(
            apiKey: kGeminiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
    }
  }

  /// Update the user-selected provider for general tasks.
  static void setPreferredProvider(AiProvider provider) {
    _userPreferred = provider;
    providerNotifier.value = _computeEffective();
    // Also recompute image provider as it might fallback to general provider
    imageProviderNotifier.value = _computeEffectiveImage();
  }

  /// Update the user-selected provider for image generation.
  static void setImagePreferredProvider(AiProvider provider) {
    _imagePreferred = provider;
    imageProviderNotifier.value = _computeEffectiveImage();
  }

  /// Returns true if the provider has a configured API key.
  static bool isAvailable(AiProvider provider) {
    switch (provider) {
      case AiProvider.gemini:
        return kGeminiApiKey.trim() != kUnknown;
      case AiProvider.openai:
        return kOpenAiApiKey.trim() != kUnknown;
      case AiProvider.claude:
        return kClaudeApiKey.trim() != kUnknown;
    }
  }

  /// Provider label helper for UI.
  static String providerLabel(AiProvider p) {
    switch (p) {
      case AiProvider.gemini:
        return 'Gemini';
      case AiProvider.openai:
        return 'OpenAI';
      case AiProvider.claude:
        return 'Claude';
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

  /// Compute current effective image provider.
  static AiProvider _computeEffectiveImage() {
    final hasGemini = isAvailable(AiProvider.gemini);
    final hasOpenAi = isAvailable(AiProvider.openai);

    // If user explicitly chose one for images
    if (_imagePreferred != null) {
      final chosen = _imagePreferred!;
      if (isAvailable(chosen)) return chosen;
      final other = chosen == AiProvider.gemini ? AiProvider.openai : AiProvider.gemini;
      if (isAvailable(other)) return other;
      return chosen;
    }

    // If not set, usually defaults to Gemini if available (preview models), else OpenAI.
    if (hasGemini) return AiProvider.gemini;
    if (hasOpenAi) return AiProvider.openai;

    return AiProvider.gemini;
  }
}
