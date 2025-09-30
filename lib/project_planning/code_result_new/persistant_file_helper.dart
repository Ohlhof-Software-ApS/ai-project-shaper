import 'dart:io';

/// Helper for all persistence-related concerns: directory resolution, timestamp
/// formatting, file name normalization, and writing files.
class PersistantFileHelper {
  // Default path preserved from the original implementation
  static const String defaultBasePath =
      '/Users/frankohlhof/Development/internal/ai_project_shaper/lib/ai_output';

  /// Resolves the base directory in the following priority:
  /// 1) [overridePath] if provided
  /// 2) Env var AI_OUTPUT_DIR if set
  /// 3) [defaultBasePath]
  static Directory resolveBaseDir({String? overridePath}) {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return Directory(overridePath);
    }

    final envPath = Platform.environment['AI_OUTPUT_DIR'];
    if (envPath != null && envPath.trim().isNotEmpty) {
      return Directory(envPath);
    }

    return Directory(defaultBasePath);
  }

  /// Creates a timestamped directory "yyyyMMddHHmm" under the resolved base dir.
  static Future<Directory> createTimestampedOutputDirectory({
    String? basePath,
    DateTime? now,
  }) async {
    final baseDir = resolveBaseDir(overridePath: basePath);
    final ts = timestampYYYYMMddHHmm(now ?? DateTime.now());
    final outDir = Directory('${baseDir.path}/$ts');
    await outDir.create(recursive: true);
    return outDir;
  }

  /// Ensures a .dart extension exists (case-insensitive check).
  static String ensureDartExtension(String fileName) {
    final lower = fileName.toLowerCase();
    return lower.endsWith('.dart') ? fileName : '$fileName.dart';
  }

  /// Simple sanitizer to avoid illegal filesystem characters.
  static String sanitizeFileName(String name) {
    var n = name.trim();
    n = n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return n;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String timestampYYYYMMddHHmm(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}'
      '${_two(dt.month)}'
      '${_two(dt.day)}'
      '${_two(dt.hour)}'
      '${_two(dt.minute)}';

  /// Writes a file with [fileName] and [contents] under [dir].
  static Future<File> writeFile(Directory dir, String fileName, String contents) async {
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(contents);
    return file;
  }
}
