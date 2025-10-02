class Module {
  final String name;
  final String description;

  Module({required this.name, required this.description});

  factory Module.fromJson(Map<String, dynamic> json) => Module(
        name: json['name'] as String,
        description: json['description'] as String,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
      };
}
