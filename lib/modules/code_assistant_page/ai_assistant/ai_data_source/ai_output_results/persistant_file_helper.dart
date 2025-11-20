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
    final norm = path.replaceAll('\\\\', '/').replaceAll('\\', '/');
    final parts = norm.split('/');
    final cleaned = parts.map(sanitizeFileName).toList();
    // Remove potential leading empty segment created by absolute paths
    while (cleaned.isNotEmpty && cleaned.first.isEmpty) {
      cleaned.removeAt(0);
    }
    return cleaned.join('/');
  }

  //PLAN the current logic is too simple. We need to advance it to handle all sorts of files related to certain Frameworks correctly. For example this logic right not places files such as pubspec.yaml in the src folder as it does not end with .dart, but the desired outcome for pubspec.yaml is just the root folder (so neither lib nor src). Similar for a file with path assets/folder_name/some.png/json/jpg will currently go into src, but needs to into root/assets. This is just a flutter example, this tool should also be able to handle web projects with react, tailwind and other commonly used frameworks and needs to make sure it understands what kind of file this is and which starting folder is correct. Statistically most inputs are correct and just fall into the if (p.startsWith('$startingFolder/')) return p; at least for .dart files right now. So the input file path usually contains a lot of correct information already and can be used to understand if we need to add the starting file. The general goal of this function is to prevent wrong relative file paths. The input going in here is usually AI generated and meant to replace corresponding files 1:1 so if the filepath of the 'new' file coming from the AI API and the actual file structure in the project folder do not match the result will be two files in different folders. If that goal can be achieve otherwise please do so.

  /// Ensure a path points into the lib/ tree.
  ///
  /// - If it already starts with 'lib/', it is returned as-is (normalized to '/').
  /// - If it contains '/lib/' (or 'lib/' anywhere), everything before 'lib/' is removed.
  /// - Otherwise, it is prefixed with 'lib/'.
  static String ensureCorrectRelative(String path) {
    final startingFolder = path.endsWith('.dart') ? 'lib' : 'src';
    if (path.trim().isEmpty) return 'lib/unknown.dart';
    String p = path.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.startsWith('$startingFolder/')) return p;

    final idx = p.indexOf('/$startingFolder/');
    if (idx >= 0) {
      return p.substring(idx + 1); // keep starting at '$startingFolder/'
    }
    // also handle case where it ends with '$startingFolder' then '/'
    final idx2 = p.indexOf('$startingFolder/');
    if (idx2 >= 0) {
      return p.substring(idx2);
    }

    // As a fallback, force it into $startingFolder/
    if (p.startsWith('/')) p = p.substring(1);
    return '$startingFolder/$p';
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

    // Ensure the relative path starts in lib/ when input accidentally contains absolute prefixes
    // or directories before the project's lib/ folder.
    final libScoped = ensureCorrectRelative(relativePath);
    final safeRelPath = sanitizeRelativePath(libScoped);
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

  /// Returns a snake_case style folder name from input: lower-case letters/numbers and underscores only.
  /// Multiple separators are collapsed, leading/trailing underscores removed. Ensures not empty.
  static String toSnakeSlug(String input) {
    var s = input.trim().toLowerCase();
    // Replace any non-alphanumeric with underscore
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    // Collapse multiple underscores
    s = s.replaceAll(RegExp(r'_+'), '_');
    // Trim leading/trailing underscores
    s = s.replaceAll(RegExp(r'^_+'), '').replaceAll(RegExp(r'_+$'), '');
    if (s.isEmpty) return 'no_specific_style';
    return s;
  }
}
