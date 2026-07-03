class RemoteProject {
  final String name;
  final String path;
  final String? summary;

  RemoteProject({required this.name, required this.path, this.summary});

  factory RemoteProject.fromJson(Map<String, dynamic> json) {
    return RemoteProject(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      summary: json['summary'],
    );
  }
}

class RemoteFsNode {
  final String name;
  final String path;
  final bool isDirectory;

  RemoteFsNode({required this.name, required this.path, required this.isDirectory});

  factory RemoteFsNode.fromJson(Map<String, dynamic> json) {
    return RemoteFsNode(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      isDirectory: json['isDirectory'] ?? false,
    );
  }
}

class RemoteFile {
  final String name;
  final String path;
  final String content;

  RemoteFile({required this.name, required this.path, required this.content});

  factory RemoteFile.fromJson(Map<String, dynamic> json) {
    return RemoteFile(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      content: json['content'] ?? '',
    );
  }
}

class RemoteJob {
  final String id;
  final String type;
  final String status;
  final String prompt;

  RemoteJob({
    required this.id,
    required this.type,
    required this.status,
    required this.prompt,
  });

  factory RemoteJob.fromJson(Map<String, dynamic> json) {
    return RemoteJob(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
    );
  }
}
//TODO Add response models for remote config support if server endpoints are implemented: a remote config descriptor with name, file path, default/active flags, and optionally a list response. Ensure there are no duplicate `RemoteJob` definitions if touched; keep model parsing simple and null-safe.
