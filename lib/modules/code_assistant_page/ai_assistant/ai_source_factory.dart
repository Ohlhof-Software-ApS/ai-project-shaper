import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:flutter/foundation.dart';

enum AiProvider { gemini, openai, claude }

/// Central factory to choose the AI data source at runtime.
///
/// - Text/Build provider: user-selected, default Gemini when a key exists.
/// - Image provider: separately selectable; Claude cannot generate images and
///   silently maps to Gemini for image jobs.
class AiSourceFactory {
  AiSourceFactory._();

  static AiProvider? _userPreferred;
  static AiProvider? _imagePreferred;

  /// Effective provider for text/code/build jobs.
  static final ValueNotifier<AiProvider> providerNotifier = ValueNotifier<AiProvider>(_computeEffective());

  /// Effective provider for image generation.
  static final ValueNotifier<AiProvider> imageProviderNotifier =
      ValueNotifier<AiProvider>(_computeEffectiveImage());

  static AiProvider effectiveProvider() => providerNotifier.value;

  static AiProvider effectiveImageProvider() => imageProviderNotifier.value;

  static AiDataSource create({required String projectRoot, required String additionalInstructions}) {
    switch (effectiveProvider()) {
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

  static AiDataSource createImageGenerator(
      {required String projectRoot, required String additionalInstructions}) {
    switch (effectiveImageProvider()) {
      case AiProvider.gemini:
      case AiProvider.claude:
        return GeminiDataSource(
            apiKey: kGeminiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
      case AiProvider.openai:
        return OpenAiDataSource(
            apiKey: kOpenAiApiKey, projectRoot: projectRoot, additionalInstructions: additionalInstructions);
    }
  }

  static void setPreferredProvider(AiProvider provider) {
    _userPreferred = provider;
    providerNotifier.value = _computeEffective();
    imageProviderNotifier.value = _computeEffectiveImage();
  }

  static void setImagePreferredProvider(AiProvider provider) {
    _imagePreferred = provider;
    imageProviderNotifier.value = _computeEffectiveImage();
  }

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

  static AiProvider _computeEffective() {
    final chosen = _userPreferred;
    if (chosen != null) {
      if (isAvailable(chosen)) return chosen;
      final other = chosen == AiProvider.gemini ? AiProvider.openai : AiProvider.gemini;
      if (isAvailable(other)) return other;
      return chosen;
    }

    if (isAvailable(AiProvider.gemini)) return AiProvider.gemini;
    if (isAvailable(AiProvider.openai)) return AiProvider.openai;
    return AiProvider.gemini;
  }

  static AiProvider _computeEffectiveImage() {
    final chosen = _imagePreferred;
    if (chosen != null) {
      if (isAvailable(chosen)) return chosen;
      final other = chosen == AiProvider.gemini ? AiProvider.openai : AiProvider.gemini;
      if (isAvailable(other)) return other;
      return chosen;
    }

    if (isAvailable(AiProvider.gemini)) return AiProvider.gemini;
    if (isAvailable(AiProvider.openai)) return AiProvider.openai;
    return AiProvider.gemini;
  }
}
