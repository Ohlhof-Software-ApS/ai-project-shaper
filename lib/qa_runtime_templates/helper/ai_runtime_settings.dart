enum RuntimeAiProvider {
  auto,
  openai,
  gemini,
}

enum RuntimeAiVerbosity {
  low,
  medium,
  high,
}

enum RuntimeAiThinkingLevel {
  low,
  medium,
  high,
}

extension RuntimeAiProviderX on RuntimeAiProvider {
  static RuntimeAiProvider parse(String raw) {
    final v = raw.trim().toLowerCase();
    switch (v) {
      case 'openai':
        return RuntimeAiProvider.openai;
      case 'gemini':
        return RuntimeAiProvider.gemini;
      case 'auto':
      default:
        return RuntimeAiProvider.auto;
    }
  }
}

extension RuntimeAiVerbosityX on RuntimeAiVerbosity {
  static RuntimeAiVerbosity parse(String raw) {
    final v = raw.trim().toLowerCase();
    switch (v) {
      case 'low':
        return RuntimeAiVerbosity.low;
      case 'high':
        return RuntimeAiVerbosity.high;
      case 'medium':
      default:
        return RuntimeAiVerbosity.medium;
    }
  }
}

extension RuntimeAiThinkingLevelX on RuntimeAiThinkingLevel {
  static RuntimeAiThinkingLevel parse(String raw) {
    final v = raw.trim().toLowerCase();
    switch (v) {
      case 'low':
        return RuntimeAiThinkingLevel.low;
      case 'high':
        return RuntimeAiThinkingLevel.high;
      case 'medium':
      default:
        return RuntimeAiThinkingLevel.medium;
    }
  }
}

class AiRuntimeSettings {
  static const String defaultOpenAiEndpoint = 'https://api.openai.com/v1/responses';
  static const String defaultGeminiEndpoint = 'https://generativelanguage.googleapis.com/v1beta';

  final String sessionId;
  final String scenario;
  final String goal;

  final RuntimeAiProvider provider;
  final String model;
  final RuntimeAiVerbosity verbosity;
  final int maxOutputTokens;
  final RuntimeAiThinkingLevel thinkingLevel;

  final String openAiEndpoint;
  final String geminiEndpoint;

  final String openAiApiKey;
  final String geminiApiKey;

  final int maxSteps;
  final int maxDurationMinutes;

  const AiRuntimeSettings({
    required this.sessionId,
    required this.scenario,
    required this.goal,
    required this.provider,
    required this.model,
    required this.verbosity,
    required this.maxOutputTokens,
    required this.thinkingLevel,
    required this.openAiEndpoint,
    required this.geminiEndpoint,
    required this.openAiApiKey,
    required this.geminiApiKey,
    required this.maxSteps,
    required this.maxDurationMinutes,
  });

  factory AiRuntimeSettings.fromEnvironment() {
    final rawSession = const String.fromEnvironment('AI_SHAPER_QA_SESSION_ID', defaultValue: '');
    final scenario = const String.fromEnvironment('AI_SHAPER_QA_SCENARIO', defaultValue: '');
    final goal = const String.fromEnvironment('AI_SHAPER_QA_GOAL', defaultValue: '');

    final providerRaw = const String.fromEnvironment('AI_SHAPER_QA_PROVIDER', defaultValue: 'auto');
    final modelRaw = const String.fromEnvironment('AI_SHAPER_QA_MODEL', defaultValue: '');
    final verbosityRaw = const String.fromEnvironment('AI_SHAPER_QA_VERBOSITY', defaultValue: 'medium');
    final maxTokensRaw =
        const String.fromEnvironment('AI_SHAPER_QA_MAX_OUTPUT_TOKENS', defaultValue: '8192');
    final thinkingRaw =
        const String.fromEnvironment('AI_SHAPER_QA_THINKING_LEVEL', defaultValue: 'medium');

    final openAiEndpointRaw =
        const String.fromEnvironment('AI_SHAPER_QA_OPENAI_ENDPOINT', defaultValue: defaultOpenAiEndpoint);
    final geminiEndpointRaw =
        const String.fromEnvironment('AI_SHAPER_QA_GEMINI_ENDPOINT', defaultValue: defaultGeminiEndpoint);

    final openAiKey = const String.fromEnvironment('AI_SHAPER_QA_OPENAI_API_KEY', defaultValue: '');
    final geminiKey = const String.fromEnvironment('AI_SHAPER_QA_GEMINI_API_KEY', defaultValue: '');

    final maxStepsRaw = const String.fromEnvironment('AI_SHAPER_QA_MAX_STEPS', defaultValue: '90');
    final maxMinutesRaw =
        const String.fromEnvironment('AI_SHAPER_QA_MAX_DURATION_MINUTES', defaultValue: '60');

    final maxTokens = _parseInt(maxTokensRaw, fallback: 8192, min: 256, max: 131072);
    final maxSteps = _parseInt(maxStepsRaw, fallback: 90, min: 1, max: 800);
    final maxMinutes = _parseInt(maxMinutesRaw, fallback: 60, min: 1, max: 360);

    return AiRuntimeSettings(
      sessionId: _sanitizeSessionId(rawSession),
      scenario: scenario.trim(),
      goal: goal.trim(),
      provider: RuntimeAiProviderX.parse(providerRaw),
      model: modelRaw.trim(),
      verbosity: RuntimeAiVerbosityX.parse(verbosityRaw),
      maxOutputTokens: maxTokens,
      thinkingLevel: RuntimeAiThinkingLevelX.parse(thinkingRaw),
      openAiEndpoint: _normalizeEndpoint(openAiEndpointRaw, fallback: defaultOpenAiEndpoint),
      geminiEndpoint: _normalizeEndpoint(geminiEndpointRaw, fallback: defaultGeminiEndpoint),
      openAiApiKey: _normalizeApiKey(openAiKey),
      geminiApiKey: _normalizeApiKey(geminiKey),
      maxSteps: maxSteps,
      maxDurationMinutes: maxMinutes,
    );
  }

  bool get hasOpenAiApiKey => openAiApiKey.isNotEmpty;
  bool get hasGeminiApiKey => geminiApiKey.isNotEmpty;

  RuntimeAiProvider get effectiveProvider {
    if (provider == RuntimeAiProvider.openai) {
      if (hasOpenAiApiKey) return RuntimeAiProvider.openai;
      if (hasGeminiApiKey) return RuntimeAiProvider.gemini;
      return RuntimeAiProvider.openai;
    }
    if (provider == RuntimeAiProvider.gemini) {
      if (hasGeminiApiKey) return RuntimeAiProvider.gemini;
      if (hasOpenAiApiKey) return RuntimeAiProvider.openai;
      return RuntimeAiProvider.gemini;
    }

    if (hasGeminiApiKey) return RuntimeAiProvider.gemini;
    if (hasOpenAiApiKey) return RuntimeAiProvider.openai;
    return RuntimeAiProvider.openai;
  }

  String get effectiveModel {
    if (model.trim().isNotEmpty) return model.trim();
    switch (effectiveProvider) {
      case RuntimeAiProvider.gemini:
        return 'gemini-2.5-pro';
      case RuntimeAiProvider.openai:
      case RuntimeAiProvider.auto:
        return 'gpt-5-mini';
    }
  }

  String get openAiReasoningEffort {
    switch (thinkingLevel) {
      case RuntimeAiThinkingLevel.low:
        return 'low';
      case RuntimeAiThinkingLevel.medium:
        return 'medium';
      case RuntimeAiThinkingLevel.high:
        return 'high';
    }
  }

  String get openAiVerbosity {
    switch (verbosity) {
      case RuntimeAiVerbosity.low:
        return 'low';
      case RuntimeAiVerbosity.medium:
        return 'medium';
      case RuntimeAiVerbosity.high:
        return 'high';
    }
  }

  Map<String, dynamic> toDebugJson() {
    return {
      'sessionId': sessionId,
      'scenarioLength': scenario.length,
      'goalLength': goal.length,
      'provider': provider.name,
      'effectiveProvider': effectiveProvider.name,
      'model': effectiveModel,
      'verbosity': verbosity.name,
      'maxOutputTokens': maxOutputTokens,
      'thinkingLevel': thinkingLevel.name,
      'openAiEndpoint': openAiEndpoint,
      'geminiEndpoint': geminiEndpoint,
      'hasOpenAiApiKey': hasOpenAiApiKey,
      'hasGeminiApiKey': hasGeminiApiKey,
      'maxSteps': maxSteps,
      'maxDurationMinutes': maxDurationMinutes,
    };
  }

  static int _parseInt(String raw, {required int fallback, required int min, required int max}) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return fallback.clamp(min, max);
    return parsed.clamp(min, max);
  }

  static String _normalizeEndpoint(String raw, {required String fallback}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed;
  }

  static String _normalizeApiKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase() == 'unknown') return '';
    return trimmed;
  }

  static String _sanitizeSessionId(String raw) {
    var s = raw.trim().toLowerCase();
    if (s.isEmpty) {
      s = DateTime.now().microsecondsSinceEpoch.toString();
    }
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    s = s.replaceAll(RegExp(r'_+'), '_');
    s = s.replaceAll(RegExp(r'^_+|_+$'), '');
    if (s.isEmpty) return 'session';
    return s;
  }
}
