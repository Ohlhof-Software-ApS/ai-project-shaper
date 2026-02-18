class ContextImage {
  final String id;
  final String path;
  String description;
  String? base64;
  String mimeType;

  ContextImage({
    required this.id,
    required this.path,
    this.description = '',
    this.base64,
    this.mimeType = 'image/png',
  });

  ContextImage copyWith({
    String? id,
    String? path,
    String? description,
    String? base64,
    String? mimeType,
  }) {
    return ContextImage(
      id: id ?? this.id,
      path: path ?? this.path,
      description: description ?? this.description,
      base64: base64 ?? this.base64,
      mimeType: mimeType ?? this.mimeType,
    );
  }
}
