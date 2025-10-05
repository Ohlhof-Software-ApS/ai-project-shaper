import 'dart:io';

/// Represents a project directory with its optional summary in markdown.
class ProjectInfo {
  ProjectInfo({required this.name, required this.path, this.summaryMarkdown});

  final String name;
  final String path;
  final String? summaryMarkdown;
}

class ProjectService {
  /// Returns all project directories inside [rootPath].
  /// A project is defined as a folder directly under the projects root folder.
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
      // Swallow exceptions and return what we have.
    }

    // Sort by folder name for consistent UI
    result.sort((a, b) => _basename(a.path).toLowerCase().compareTo(_basename(b.path).toLowerCase()));
    return result;
  }

  /// Reads the summary.md content from the given project directory path.
  /// Returns null if the file does not exist or cannot be read.
  static Future<String?> readProjectSummaryMarkdown(String projectDirPath) async {
    // Prefer summary.md; optionally fall back to README.md
    final filesToTry = <String>['summary.md', 'SUMMARY.md', 'readme.md', 'README.md'];
    for (final fileName in filesToTry) {
      final file = File(_join(projectDirPath, fileName));
      try {
        if (await file.exists()) {
          final content = await file.readAsString();
          return content.trim();
        }
      } catch (_) {
        // Ignore and try next candidate.
      }
    }
    return null;
  }

  /// Convenience helper combining [getProjectDirectories] and [readProjectSummaryMarkdown].
  static Future<List<ProjectInfo>> getProjectsWithSummaries(String rootPath) async {
    final dirs = await getProjectDirectories(rootPath);
    final List<ProjectInfo> projects = [];
    for (final dir in dirs) {
      final name = _basename(dir.path);
      final summary = await readProjectSummaryMarkdown(dir.path);
      projects.add(ProjectInfo(name: name, path: dir.path, summaryMarkdown: summary));
    }
    projects.insert(
      0,
      ProjectInfo(
          name: 'THIS PROJECT',
          path: '/Users/frankohlhof/Development/internal/ai_project_shaper',
          summaryMarkdown: '### AI_CODER'),
    );
    return projects;
  }
}

// --- Small path helpers to avoid depending on package:path for this simple use case ---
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
