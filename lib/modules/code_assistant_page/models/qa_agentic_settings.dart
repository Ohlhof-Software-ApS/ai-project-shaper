enum QaAgenticProviderOverride {
  auto,
  openai,
  gemini,
}

enum QaAgenticVerbosity {
  low,
  medium,
  high,
}

enum QaAgenticThinkingLevel {
  low,
  medium,
  high,
}

extension QaAgenticProviderOverrideX on QaAgenticProviderOverride {
  String get label {
    switch (this) {
      case QaAgenticProviderOverride.auto:
        return 'Auto';
      case QaAgenticProviderOverride.openai:
        return 'OpenAI';
      case QaAgenticProviderOverride.gemini:
        return 'Gemini';
    }
  }

  String get defineValue => name;

  static QaAgenticProviderOverride fromString(String raw) {
    final normalized = raw.trim().toLowerCase();
    switch (normalized) {
      case 'openai':
        return QaAgenticProviderOverride.openai;
      case 'gemini':
        return QaAgenticProviderOverride.gemini;
      case 'auto':
      default:
        return QaAgenticProviderOverride.auto;
    }
  }
}

extension QaAgenticVerbosityX on QaAgenticVerbosity {
  String get label {
    switch (this) {
      case QaAgenticVerbosity.low:
        return 'Low';
      case QaAgenticVerbosity.medium:
        return 'Medium';
      case QaAgenticVerbosity.high:
        return 'High';
    }
  }

  String get defineValue => name;

  static QaAgenticVerbosity fromString(String raw) {
    final normalized = raw.trim().toLowerCase();
    switch (normalized) {
      case 'low':
        return QaAgenticVerbosity.low;
      case 'high':
        return QaAgenticVerbosity.high;
      case 'medium':
      default:
        return QaAgenticVerbosity.medium;
    }
  }
}

extension QaAgenticThinkingLevelX on QaAgenticThinkingLevel {
  String get label {
    switch (this) {
      case QaAgenticThinkingLevel.low:
        return 'Low';
      case QaAgenticThinkingLevel.medium:
        return 'Medium';
      case QaAgenticThinkingLevel.high:
        return 'High';
    }
  }

  String get defineValue => name;

  static QaAgenticThinkingLevel fromString(String raw) {
    final normalized = raw.trim().toLowerCase();
    switch (normalized) {
      case 'low':
        return QaAgenticThinkingLevel.low;
      case 'high':
        return QaAgenticThinkingLevel.high;
      case 'medium':
      default:
        return QaAgenticThinkingLevel.medium;
    }
  }
}

class QaAgenticSettings {
  final QaAgenticProviderOverride providerOverride;
  final String model;
  final QaAgenticVerbosity verbosity;
  final int maxOutputTokens;
  final QaAgenticThinkingLevel thinkingLevel;
  final String? openAiEndpointOverride;
  final String? geminiEndpointOverride;

  const QaAgenticSettings({
    this.providerOverride = QaAgenticProviderOverride.auto,
    this.model = '',
    this.verbosity = QaAgenticVerbosity.medium,
    this.maxOutputTokens = 8192,
    this.thinkingLevel = QaAgenticThinkingLevel.medium,
    this.openAiEndpointOverride,
    this.geminiEndpointOverride,
  });

  QaAgenticSettings copyWith({
    QaAgenticProviderOverride? providerOverride,
    String? model,
    QaAgenticVerbosity? verbosity,
    int? maxOutputTokens,
    QaAgenticThinkingLevel? thinkingLevel,
    String? openAiEndpointOverride,
    String? geminiEndpointOverride,
  }) {
    return QaAgenticSettings(
      providerOverride: providerOverride ?? this.providerOverride,
      model: model ?? this.model,
      verbosity: verbosity ?? this.verbosity,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      thinkingLevel: thinkingLevel ?? this.thinkingLevel,
      openAiEndpointOverride: openAiEndpointOverride ?? this.openAiEndpointOverride,
      geminiEndpointOverride: geminiEndpointOverride ?? this.geminiEndpointOverride,
    );
  }

  QaAgenticSettings normalized() {
    final tokens = maxOutputTokens.clamp(256, 131072);
    final openAi = _normOrNull(openAiEndpointOverride);
    final gemini = _normOrNull(geminiEndpointOverride);
    return QaAgenticSettings(
      providerOverride: providerOverride,
      model: model.trim(),
      verbosity: verbosity,
      maxOutputTokens: tokens,
      thinkingLevel: thinkingLevel,
      openAiEndpointOverride: openAi,
      geminiEndpointOverride: gemini,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'providerOverride': providerOverride.defineValue,
      'model': model,
      'verbosity': verbosity.defineValue,
      'maxOutputTokens': maxOutputTokens,
      'thinkingLevel': thinkingLevel.defineValue,
      'openAiEndpointOverride': openAiEndpointOverride,
      'geminiEndpointOverride': geminiEndpointOverride,
    };
  }

  factory QaAgenticSettings.fromJson(Map<String, dynamic> json) {
    return QaAgenticSettings(
      providerOverride:
          QaAgenticProviderOverrideX.fromString((json['providerOverride'] ?? 'auto').toString()),
      model: (json['model'] ?? '').toString(),
      verbosity: QaAgenticVerbosityX.fromString((json['verbosity'] ?? 'medium').toString()),
      maxOutputTokens: (json['maxOutputTokens'] is num)
          ? (json['maxOutputTokens'] as num).toInt()
          : int.tryParse((json['maxOutputTokens'] ?? '').toString()) ?? 8192,
      thinkingLevel:
          QaAgenticThinkingLevelX.fromString((json['thinkingLevel'] ?? 'medium').toString()),
      openAiEndpointOverride: _normOrNull((json['openAiEndpointOverride'] ?? '').toString()),
      geminiEndpointOverride: _normOrNull((json['geminiEndpointOverride'] ?? '').toString()),
    ).normalized();
  }

  Map<String, String> toRuntimeDefineMap({
    required String sessionId,
    required String scenario,
    required String goal,
    String? openAiApiKey,
    String? geminiApiKey,
  }) {
    final n = normalized();

    final map = <String, String>{
      'AI_SHAPER_QA_SESSION_ID': sessionId.trim(),
      'AI_SHAPER_QA_SCENARIO': scenario,
      'AI_SHAPER_QA_GOAL': goal,
      'AI_SHAPER_QA_PROVIDER': n.providerOverride.defineValue,
      'AI_SHAPER_QA_MODEL': n.model,
      'AI_SHAPER_QA_VERBOSITY': n.verbosity.defineValue,
      'AI_SHAPER_QA_MAX_OUTPUT_TOKENS': n.maxOutputTokens.toString(),
      'AI_SHAPER_QA_THINKING_LEVEL': n.thinkingLevel.defineValue,
    };

    if ((n.openAiEndpointOverride ?? '').trim().isNotEmpty) {
      map['AI_SHAPER_QA_OPENAI_ENDPOINT'] = n.openAiEndpointOverride!.trim();
    }
    if ((n.geminiEndpointOverride ?? '').trim().isNotEmpty) {
      map['AI_SHAPER_QA_GEMINI_ENDPOINT'] = n.geminiEndpointOverride!.trim();
    }

    if ((openAiApiKey ?? '').trim().isNotEmpty) {
      map['AI_SHAPER_QA_OPENAI_API_KEY'] = openAiApiKey!.trim();
    }
    if ((geminiApiKey ?? '').trim().isNotEmpty) {
      map['AI_SHAPER_QA_GEMINI_API_KEY'] = geminiApiKey!.trim();
    }

    return map;
  }

  static String? _normOrNull(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return null;
    return v;
  }
}
