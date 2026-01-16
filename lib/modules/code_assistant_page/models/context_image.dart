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
}
//TODO Add `copyWith` method to `ContextImage` class.
