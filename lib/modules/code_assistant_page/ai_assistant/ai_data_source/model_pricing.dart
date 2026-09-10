import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';

/// $ per million tokens for one text model (or model family prefix).
class TokenPrice {
  final double inPerMTok;
  final double outPerMTok;

  const TokenPrice(this.inPerMTok, this.outPerMTok);
}

/// Hardcoded price list — the shaper's equivalent of the API's manual
/// `model_prices` table. Prices change rarely; the model names change more
/// often, hence PREFIX matching (longest prefix wins): `gemini-3.8-flash-001`
/// matches `gemini-3.8-flash`, an unknown `claude-…` still hits `claude`.
///
/// <important>The numbers below are PLACEHOLDERS to be verified against the
/// current provider price lists. Cost chips say "~" for a reason. OpenAI image
/// prices additionally depend on quality/size — the per-model number here is
/// a "typical" value, not a formula.</important>
class ModelPricing {
  ModelPricing._();

  static const Map<String, TokenPrice> textPrices = {
    // Gemini
    'gemini-3.8-flash': TokenPrice(0.30, 2.50),
    'gemini-3.5-flash-lite': TokenPrice(0.10, 0.40),
    'gemini-3.5-flash': TokenPrice(0.30, 2.50),
    'gemini-3.1-pro': TokenPrice(2.00, 12.00),
    'gemini': TokenPrice(0.30, 2.50),
    // Anthropic
    'claude-fable-5-1': TokenPrice(10.00, 50.00),
    'claude': TokenPrice(3.00, 15.00),
    // OpenAI
    'gpt-6-astra': TokenPrice(10.00, 50.00),
    'gpt': TokenPrice(2.00, 8.00),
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
      if (m.startsWith(key) && (bestKey == null || key.length > bestKey.length)) bestKey = key;
    }
    return bestKey == null ? null : textPrices[bestKey];
  }

  static double imagePriceFor(String model) {
    final m = model.trim().toLowerCase();
    String? bestKey;
    for (final key in imagePrices.keys) {
      if (m.startsWith(key) && (bestKey == null || key.length > bestKey.length)) bestKey = key;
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
