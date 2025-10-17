import 'module.dart';

class Summary {
  final String optimizedDescription; // concise, model-optimized string for further prompts
  final String markdownDescription; // human-readable markdown
  final List<Module> modules;

  Summary({
    required this.optimizedDescription,
    required this.markdownDescription,
    required this.modules,
  });

  factory Summary.fromJson(Map<String, dynamic> json) {
    final feats = (json['modules'] as List?)
            ?.map((e) => Module.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        const <Module>[];
    return Summary(
      optimizedDescription: json['optimizedDescription'] as String,
      markdownDescription: json['markdownDescription'] as String,
      modules: feats,
    );
  }

  Map<String, dynamic> toJson() => {
        'optimizedDescription': optimizedDescription,
        'markdownDescription': markdownDescription,
        'modules': modules.map((f) => f.toJson()).toList(),
      };
}
