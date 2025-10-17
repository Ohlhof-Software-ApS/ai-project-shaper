class Module {
  final String id;
  final String title;
  final String description;
  final String priority;
  final List<String> acceptanceCriteria;

  Module({
    required this.description,
    required this.acceptanceCriteria,
    required this.id,
    required this.priority,
    required this.title,
  });

  factory Module.fromJson(Map<String, dynamic> json) => Module(
        title: json['title'] as String,
        description: json['description'] as String,
        id: json['id'] as String,
        priority: json['priority'] as String,
        acceptanceCriteria:
            (json['acceptanceCriteria'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'name': title,
        'description': description,
        'id': id,
        'priority': priority,
        'acceptanceCriteria': acceptanceCriteria
      };
}
