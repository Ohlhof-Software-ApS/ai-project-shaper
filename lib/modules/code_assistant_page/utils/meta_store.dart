import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

/// WP2: Central workspace-level metadata store.
///
/// All tool-generated metadata lives OUTSIDE project repositories:
///   {kAiProjectsFolderPath}/_ai_planning_meta_files/<projectName>/...
///
/// This guarantees:
/// - project repos never contain tool meta again (no accidental commits),
/// - cross-project (workspace) runs have one canonical meta location,
/// - conversations/artifacts survive independent of git branch lifecycles.
///
/// Legacy locations ({projectRoot}/_ai_planning_meta_files) remain readable
/// via the legacy* helpers for one migration release. All writes go to the
/// workspace meta store only.
class MetaStore {
  MetaStore._();

  static String workspaceMetaRoot() {
    return '${_normalizePath(kAiProjectsFolderPath)}/$kPlanningMetaDir';
  }

  /// Meta-store key for a project = its root folder name.
  /// Works for workspace projects and for external projects (e.g. this tool
  /// itself), whose meta then also lives under the workspace meta folder.
  static String projectKeyFor(String projectRootPath) {
    final key = _basename(_normalizePath(projectRootPath)).trim();
    if (key.isEmpty) {
      throw StateError('Cannot derive meta-store project key from empty project root path.');
    }
    return key;
  }

  static String metaRootFor(String projectRootPath) {
    return '${workspaceMetaRoot()}/${projectKeyFor(projectRootPath)}';
  }

  /// Old in-project meta location. Read-only migration fallback.
  static String legacyMetaRootFor(String projectRootPath) {
    return '${_normalizePath(projectRootPath)}/$kPlanningMetaDir';
  }

  static String activeConfigStatePath(String projectRootPath) {
    return '${metaRootFor(projectRootPath)}/active_config.json';
  }

  static String legacyActiveConfigStatePath(String projectRootPath) {
    return '${legacyMetaRootFor(projectRootPath)}/active_config.json';
  }

  /// Converts a planning-meta relative path like
  /// `_ai_planning_meta_files/conversation_x/answer.md` into the meta-store
  /// relative path `conversation_x/answer.md`.
  /// Paths without the prefix are returned normalized as-is.
  static String stripPlanningMetaPrefix(String path) {
    final rel = _normalizeRelative(path);
    if (rel == kPlanningMetaDir) return '';
    if (rel.startsWith('$kPlanningMetaDir/')) {
      return rel.substring(kPlanningMetaDir.length + 1);
    }
    return rel;
  }

  static Future<File> writeMetaFile(
    String projectRootPath,
    String relPathInsideMeta,
    String contents,
  ) async {
    final file = _resolveSafeMetaFile(projectRootPath, relPathInsideMeta);
    await file.parent.create(recursive: true);
    await file.writeAsString(contents);
    return file;
  }

  static Future<File> writeMetaBytes(
    String projectRootPath,
    String relPathInsideMeta,
    List<int> bytes,
  ) async {
    final file = _resolveSafeMetaFile(projectRootPath, relPathInsideMeta);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
    return file;
  }

  static File _resolveSafeMetaFile(String projectRootPath, String relPathInsideMeta) {
    final rel = sanitizeMetaRelativePath(relPathInsideMeta);
    if (rel.isEmpty) {
      throw StateError('Refusing to write empty meta-store relative path.');
    }

    final baseAbs = _normalizePath(Directory(metaRootFor(projectRootPath)).absolute.path);
    final file = File('$baseAbs/$rel').absolute;
    final fileAbs = _normalizePath(file.path);

    if (fileAbs != baseAbs && !fileAbs.startsWith('$baseAbs/')) {
      throw StateError('Refusing to write outside of meta-store base directory: ${file.path}');
    }

    return file;
  }

  /// Fail-closed sanitizer for meta-store relative paths:
  /// - rejects ".." segments,
  /// - drops "." and empty segments,
  /// - replaces characters that are invalid in file names.
  static String sanitizeMetaRelativePath(String path) {
    final norm = path.replaceAll('\\\\', '/').replaceAll('\\', '/');
    final parts = norm.split('/');
    final cleaned = <String>[];

    for (final raw in parts) {
      final part = raw.trim();
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        throw StateError('Meta-store paths must not contain ".." segments: "$path"');
      }

      final safe = part.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      if (safe.isEmpty) continue;
      cleaned.add(safe);
    }

    return cleaned.join('/');
  }

  static String _basename(String fullPath) {
    final normalized = fullPath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static String _normalizeRelative(String value) {
    var v = value.replaceAll('\\', '/').trim();
    while (v.startsWith('/')) {
      v = v.substring(1);
    }
    while (v.endsWith('/') && v.length > 1) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
