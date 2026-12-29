import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';

/// $ per million tokens for one text model (or model family prefix).
class TokenPrice {
  final double inPerMTok;
  final double outPerMTok;

  const TokenPrice(this.inPerMTok, this.outPerMTok);
}

/// Hardcoded price list — the shaper's equivalent of the API's manual
/// `model_prices` table. Prices change rarely; the model names change more
/// often, hence PREFIX matching (longest prefix wins).
class ModelPricing {
  ModelPricing._();

  static const Map<String, TokenPrice> textPrices = {
    // Gemini
    // Gemini-4-argon price increases to 4/20 on dec 1st
    'gemini-4-argon': TokenPrice(4.0, 20.0),
    'gemini-4-carbon': TokenPrice(4.0, 20.0),
    'gemini-4-neon': TokenPrice(3.0, 15.0),
    'gemini-3.8-flash': TokenPrice(0.75, 3.75),
    'gemini-3.5-flash-lite': TokenPrice(0.30, 2.50),
    'gemini-3.1-pro': TokenPrice(2.00, 12.00),
    'gemini': TokenPrice(1.5, 7.50),
    // Anthropic
    'claude-fable-5-1': TokenPrice(10.00, 50.00),
    'claude-fable-5-2': TokenPrice(8.00, 40.00),
    'claude-opus-5-5': TokenPrice(4.0, 20.0),
    'claude': TokenPrice(3.00, 15.00),
    // OpenAI
    'gpt-6-astra': TokenPrice(10.00, 50.00),
    'gpt': TokenPrice(2.00, 8.00),
    // Lyceum / Open-weight Models
    'deepseek/deepseek-v4-pro-0813': TokenPrice(2.0, 4.0),
    'deepseek/deepseek-v4-pro': TokenPrice(2.0, 4.0),
    'deepseek/deepseek-v4-flash-0731': TokenPrice(0.25, 0.30),
    'deepseek/deepseek-v4-flash': TokenPrice(0.15, 0.30),
    'deepseek/deepseek-v4.1-flash': TokenPrice(0.5, 1.5),
    'deepseek': TokenPrice(1.75, 3.50),
    'moonshotai/kimi-k3.1-pro': TokenPrice(2.00, 10.00),
    'moonshotai/kimi-k2.7': TokenPrice(1.25, 4.50),
    'moonshotai/kimi-k2.6': TokenPrice(1.00, 4.00),
    'kimi': TokenPrice(1.00, 4.00),
    'z-ai/glm-5.3-flash': TokenPrice(0.20, 0.50),
    'z-ai/glm-5.3': TokenPrice(1.75, 4.50),
    'z-ai/glm-5.2': TokenPrice(1.50, 4.50),
    'glm': TokenPrice(1.50, 4.50),
    'qwen/qwen3.5': TokenPrice(0.40, 2.40),
    'qwen': TokenPrice(0.40, 2.40),
    'minimax': TokenPrice(0.40, 2.00),
    'lyceum': TokenPrice(1.00, 3.00),
  };

  /// $ per generated image.
  static const Map<String, double> imagePrices = {
    'gemini-3.1-flash-image': 0.04,
    'gpt-image-2.5-flare': 0.02,
    'gpt-image-2.5-sunburst': 0.06,
    'gpt-image': 0.04,
    'gemini': 0.04,
  };

  static const double defaultImagePriceUsd = 0.04;

  static TokenPrice? textPriceFor(String model) {
    final m = model.trim().toLowerCase();
    if (m.isEmpty) return null;
    String? bestKey;
    for (final key in textPrices.keys) {
      if (m.startsWith(key) && (bestKey == null || key.length > bestKey.length)) {
        bestKey = key;
      }
    }
    return bestKey == null ? null : textPrices[bestKey];
  }

  static double imagePriceFor(String model) {
    final m = model.trim().toLowerCase();
    String? bestKey;
    for (final key in imagePrices.keys) {
      if (m.startsWith(key) && (bestKey == null || key.length > bestKey.length)) {
        bestKey = key;
      }
    }
    return bestKey == null ? defaultImagePriceUsd : imagePrices[bestKey]!;
  }

  /// Null when tokens or model are unknown (the tile then shows no cost).
  static double? estimateTextCostUsd(StructuredCallUsage usage) {
    if (!usage.isKnown) return null;
    final price = textPriceFor(usage.model);
    if (price == null) return null;
    return usage.inputTokens / 1e6 * price.inPerMTok + usage.outputTokens / 1e6 * price.outPerMTok;
  }

  static double imageCostUsd(String model, int imageCount) => imagePriceFor(model) * imageCount;

  static String formatUsd(double v) {
    if (v < 0.005) return '<\$0.01';
    return '\$${v.toStringAsFixed(2)}';
  }

  static String formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }
}
