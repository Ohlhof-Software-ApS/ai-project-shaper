import 'feature.dart';

class Summary {
  final String optimizedDescription; // concise, model-optimized string for further prompts
  final String markdownDescription; // human-readable markdown
  final List<Feature> features;

  Summary({
    required this.optimizedDescription,
    required this.markdownDescription,
    required this.features,
  });

  factory Summary.fromJson(Map<String, dynamic> json) {
    final feats = (json['features'] as List?)
        ?.map((e) => Feature.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList() ?? const <Feature>[];
    return Summary(
      optimizedDescription: json['optimizedDescription'] as String,
      markdownDescription: json['markdownDescription'] as String,
      features: feats,
    );
  }

  Map<String, dynamic> toJson() => {
    'optimizedDescription': optimizedDescription,
    'markdownDescription': markdownDescription,
    'features': features.map((f) => f.toJson()).toList(),
  };
}
