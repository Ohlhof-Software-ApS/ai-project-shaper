class Feature {
  final String name;
  final String description;

  Feature({required this.name, required this.description});

  factory Feature.fromJson(Map<String, dynamic> json) => Feature(
    name: json['name'] as String,
    description: json['description'] as String,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': description,
  };
}
