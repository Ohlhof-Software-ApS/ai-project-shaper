import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

/// Helper for all persistence-related concerns: directory resolution, timestamp
/// formatting, file/path normalization, and writing files.
class PersistantFileHelper {
  // Default path preserved from the original implementation
  static String defaultBasePath = '$currentGlobalEditorRootPath' '/ai_output';

  /// Resolves the base directory in the following priority:
  /// 1) [overridePath] if provided

  /// 3) [defaultBasePath]
  static Directory resolveBaseDir({String? overridePath}) {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return Directory(overridePath);
    }

    return Directory(defaultBasePath);
  }

  /// Creates a timestamped directory "yyyyMMddHHmm" under the resolved base dir.
  static Future<Directory> createTimestampedOutputDirectory({
    String? basePath,
    DateTime? now,
  }) async {
    final baseDir = resolveBaseDir(overridePath: basePath);
    final ts = timestampYYYYMMddHHmmsss(now ?? DateTime.now());
    final outDir = Directory('${baseDir.path}/$ts');
    await outDir.create(recursive: true);
    return outDir;
  }

  /// Ensures a .dart extension on the last path segment (case-insensitive check).
  /// Works with relative paths that may include '/'.
  static String ensureDartExtension(String filePath) {
    final idx = filePath.lastIndexOf('/');
    final dir = idx == -1 ? '' : filePath.substring(0, idx + 1);
    final name = idx == -1 ? filePath : filePath.substring(idx + 1);
    final lower = name.toLowerCase();
    final ensured = lower.endsWith('.dart') ? name : '$name.dart';
    return '$dir$ensured';
  }

  /// Simple sanitizer for a single file name (segment). Does not permit path separators.
  static String sanitizeFileName(String name) {
    var n = name.trim();
    n = n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (n.isEmpty || n == '.' || n == '..') return '_';
    return n;
  }

  /// Sanitizes a relative path by cleaning each segment, while preserving '/'.
  /// Prevents path traversal by normalizing '.' and '..' to safe segment names.
  static String sanitizeRelativePath(String path) {
    final parts = path.split('/');
    final cleaned = parts.map(sanitizeFileName).toList();
    return cleaned.join('/');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _three(int n) => n.toString().padLeft(3, '0');

  static String timestampYYYYMMddHHmmsss(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}'
      '${_two(dt.month)}'
      '${_two(dt.day)}'
      '${_two(dt.hour)}'
      '${_two(dt.minute)}'
      '${_three(dt.microsecond)}';

  /// Writes a file with [relativePath] and [contents] under [dir].
  /// Creates any missing subdirectories based on '/' in the relative path.
  static Future<File> writeFile(Directory dir, String relativePath, String contents) async {
    // Re-sanitize defensively

//TODO make sure the relative path starts with lib/. Sometimes it can happen that the input for relative path contains parts of the absolut paths. Create a function which analyzes what is input as relative path and in case it does not already start with lib/ check if lib/ is somewhere in the input and cutout everything come before lib/ and use the rest from there.

    final safeRelPath = sanitizeRelativePath(relativePath);
    final file = File('${dir.path}/$safeRelPath').absolute;

    // Best-effort safety to prevent escaping the outDir
    final baseAbs = dir.absolute.path;
    if (!file.path.startsWith(baseAbs)) {
      throw StateError('Refusing to write outside of base directory: ${file.path}');
    }

    await file.parent.create(recursive: true);
    await file.writeAsString(contents);
    return file;
  }
}
