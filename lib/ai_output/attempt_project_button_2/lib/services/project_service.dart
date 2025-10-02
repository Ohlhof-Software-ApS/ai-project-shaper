import 'dart:io';

import '../models/project_info.dart';

/// Service to discover projects and read their summaries.
class ProjectService {
  /// Returns all project directories inside [rootPath].
  /// A project is defined as a first-level subdirectory.
  static Future<List<Directory>> getProjectDirectories(String rootPath) async {
    final root = Directory(rootPath);
    if (!await root.exists()) return <Directory>[];

    final List<Directory> result = [];
    try {
      await for (final entity in root.list(followLinks: false)) {
        if (entity is Directory) {
          result.add(entity);
        }
      }
    } catch (_) {
      // Ignore errors and return what we have.
    }

    result.sort((a, b) => _basename(a.path).toLowerCase().compareTo(_basename(b.path).toLowerCase()));
    return result;
  }

  /// Reads the summary.md content from the given project directory path.
  /// Returns empty string if the file does not exist or cannot be read.
  static Future<String> readProjectSummary(String projectDirPath) async {
    final file = File(_join(projectDirPath, 'summary.md'));
    try {
      if (await file.exists()) {
        final content = await file.readAsString();
        return content.trim();
      }
    } catch (_) {
      // Ignore read errors and return empty.
    }
    return '';
  }

  /// Loads projects with their summaries.
  static Future<List<ProjectInfo>> getProjectsWithSummaries(String rootPath) async {
    final dirs = await getProjectDirectories(rootPath);
    final List<ProjectInfo> projects = [];
    for (final dir in dirs) {
      final name = _basename(dir.path);
      final summary = await readProjectSummary(dir.path);
      projects.add(ProjectInfo(name: name, path: dir.path, summaryMarkdown: summary));
    }
    return projects;
  }
}

// Small path helpers (avoid external deps for this simple use case)
String _basename(String fullPath) {
  if (fullPath.isEmpty) return fullPath;
  final normalized = fullPath.replaceAll('\\', '/');
  final idx = normalized.lastIndexOf('/');
  return idx >= 0 ? normalized.substring(idx + 1) : normalized;
}

String _join(String a, String b) {
  if (a.endsWith('/') || a.endsWith('\\')) return a + b;
  return '$a/$b';
}
