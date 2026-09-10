import 'dart:math' as math;

/// Shaper 2.0: one vocabulary for image generation across providers.
///
/// Gemini takes `aspectRatio` + `imageSize` (1K/2K/4K) directly. OpenAI's
/// gpt-image-2.5 takes an arbitrary `WIDTHxHEIGHT` inside four constraints
/// (see [OpenAiImageSize]) — so the OpenAI size is COMPUTED from the same
/// aspect ratio + resolution tier instead of mapping to a fixed set. The plan
/// asset manifest speaks this vocabulary too, which is what makes "4:5 card
/// shots" and "16:9 backgrounds" arrive as such on both providers.
class ImageAspectRatios {
  ImageAspectRatios._();

  static const List<String> all = ['1:1', '2:3', '3:2', '3:4', '4:3', '4:5', '5:4', '9:16', '16:9', '21:9'];

  static bool isSupported(String? ratio) => ratio != null && all.contains(ratio.trim());

  static String normalize(String? ratio) => isSupported(ratio) ? ratio!.trim() : '1:1';

  /// `16:9` → (16, 9). Unknown/garbage → (1, 1).
  static (int, int) parse(String ratio) {
    final parts = ratio.trim().split(':');
    if (parts.length != 2) return (1, 1);
    final w = int.tryParse(parts[0].trim());
    final h = int.tryParse(parts[1].trim());
    if (w == null || h == null || w <= 0 || h <= 0) return (1, 1);
    return (w, h);
  }
}

class ImageResolutions {
  ImageResolutions._();

  static const String k1 = '1K';
  static const String k2 = '2K';
  static const String k4 = '4K';
  static const List<String> all = [k1, k2, k4];

  static String normalize(String? res) => (res != null && all.contains(res.trim())) ? res.trim() : k1;
}

class OpenAiImageModels {
  OpenAiImageModels._();

  static const String flare = 'gpt-image-2.5-flare';
  static const String sunburst = 'gpt-image-2.5-sunburst';
  static const List<String> all = [sunburst, flare];

  static String label(String model) => model == flare ? 'flare (small)' : 'sunburst (base)';
}

class OpenAiImageQualities {
  OpenAiImageQualities._();

  static const List<String> all = ['auto', 'low', 'medium', 'high', 'xhigh', 'max'];
}

class OpenAiImageBackgrounds {
  OpenAiImageBackgrounds._();

  static const List<String> all = ['auto', 'opaque', 'transparent'];
}

/// The OpenAI `size` derived from aspect ratio + resolution tier under the
/// documented constraints:
/// - each edge ≤ 3840 px, both edges multiples of 16,
/// - long/short edge ratio ≤ 3:1 (our aspect vocabulary maxes at 21:9 ≈ 2.33),
/// - total pixels between 655,360 and 8,294,400; > 3,686,400 is experimental.
///
/// Tier semantics mirror Gemini by AREA: 1K ≈ 1024², 2K ≈ 2048², 4K = the
/// maximum (3840×2160-class). Rounding to 16 can push the area over/under a
/// bound, so the result is nudged back inside afterwards.
class OpenAiImageSize {
  static const int maxEdge = 3840;
  static const int step = 16;
  static const int minPixels = 655360;
  static const int maxPixels = 8294400;
  static const int experimentalPixels = 3686400;

  final int width;
  final int height;

  const OpenAiImageSize(this.width, this.height);

  int get pixels => width * height;
  bool get isExperimental => pixels > experimentalPixels;

  /// `1360x768` — the API string.
  String get sizeString => '${width}x$height';

  /// `1360×768 (1.0 MP, experimental)` — UI label.
  String get label =>
      '$width×$height (${(pixels / 1e6).toStringAsFixed(1)} MP${isExperimental ? ', experimental' : ''})';

  static OpenAiImageSize compute(String aspectRatio, String resolution) {
    final (aw, ah) = ImageAspectRatios.parse(ImageAspectRatios.normalize(aspectRatio));
    final r = aw / ah;

    final targetArea = switch (ImageResolutions.normalize(resolution)) {
      ImageResolutions.k4 => maxPixels.toDouble(),
      ImageResolutions.k2 => 2048.0 * 2048.0,
      _ => 1024.0 * 1024.0,
    };

    var h = math.sqrt(targetArea / r);
    var w = h * r;

    if (w > maxEdge) {
      w = maxEdge.toDouble();
      h = w / r;
    }
    if (h > maxEdge) {
      h = maxEdge.toDouble();
      w = h * r;
    }

    var wi = _round16(w);
    var hi = _round16(h);

    var guard = 0;
    while (wi * hi < minPixels && guard++ < 200) {
      if (wi >= hi) {
        wi += step;
        hi = _round16(wi / r);
      } else {
        hi += step;
        wi = _round16(hi * r);
      }
    }
    while ((wi * hi > maxPixels || wi > maxEdge || hi > maxEdge) && guard++ < 400) {
      if (wi >= hi) {
        wi -= step;
        hi = _round16(wi / r);
      } else {
        hi -= step;
        wi = _round16(hi * r);
      }
    }

    return OpenAiImageSize(math.max(step, wi), math.max(step, hi));
  }

  static int _round16(double v) => math.max(step, (v / step).round() * step);
}

/// Everything an image call needs, provider-agnostic. Gemini reads
/// aspectRatio + resolution; OpenAI additionally model/quality/background and
/// derives the size via [openAiSize].
class ImageGenerationOptions {
  final String aspectRatio;
  final String resolution;

  /// OpenAI only.
  final String openAiModel;
  final String quality;
  final String background;

  /// OpenAI generations endpoint only (Gemini always renders one candidate).
  final int count;

  const ImageGenerationOptions({
    this.aspectRatio = '1:1',
    this.resolution = ImageResolutions.k1,
    this.openAiModel = OpenAiImageModels.sunburst,
    this.quality = 'auto',
    this.background = 'auto',
    this.count = 1,
  });

  OpenAiImageSize get openAiSize => OpenAiImageSize.compute(aspectRatio, resolution);

  ImageGenerationOptions copyWith({
    String? aspectRatio,
    String? resolution,
    String? openAiModel,
    String? quality,
    String? background,
    int? count,
  }) {
    return ImageGenerationOptions(
      aspectRatio: ImageAspectRatios.normalize(aspectRatio ?? this.aspectRatio),
      resolution: ImageResolutions.normalize(resolution ?? this.resolution),
      openAiModel: openAiModel ?? this.openAiModel,
      quality: quality ?? this.quality,
      background: background ?? this.background,
      count: count ?? this.count,
    );
  }

  /// Short human label for logs / paired text.
  String get label => '$aspectRatio · $resolution · openai: $openAiModel/$quality/$background';
}
