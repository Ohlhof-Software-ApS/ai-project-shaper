import 'dart:io';

/// Represents a modules directory with its optional description.
class ModuleInfo {
  ModuleInfo({required this.name, required this.path, this.description});

  final String name;
  final String path;
  final String? description;
}

class ModuleService {
  /// Returns all module directories inside [rootPath].
  /// A module is defined as a folder directly under the modules folder.
  static Future<List<Directory>> getModulesDirectories(String rootPath) async {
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

  /// Reads the description.txt content from the given modules directory path.
  /// Returns null if the file does not exist or cannot be read.
  static Future<String?> readModulesDescription(String moduleDirPath) async {
    final file = File(_join(moduleDirPath, 'description.txt'));
    try {
      if (await file.exists()) {
        final content = await file.readAsString();
        return content.trim();
      }
    } catch (_) {
      // Ignore read errors and return null.
    }
    return null;
  }

  /// Convenience helper combining [getModulesDirectories] and [readModulesDescription].
  static Future<List<ModuleInfo>> getModulesWithDescriptions(String rootPath) async {
    final dirs = await getModulesDirectories(rootPath);
    final List<ModuleInfo> modules = [];
    for (final dir in dirs) {
      final name = _basename(dir.path);
      final desc = await readModulesDescription(dir.path);
      modules.add(ModuleInfo(name: name, path: dir.path, description: desc));
    }
    return modules;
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
