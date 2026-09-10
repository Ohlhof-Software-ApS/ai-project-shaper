import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

class ScopedWritePathDecision {
  final bool isAllowed;
  final String normalizedRelativePath;
  final String reason;
  final String? matchingScopeRelPath;
  final String? matchingScopeFolderPath;

  const ScopedWritePathDecision({
    required this.isAllowed,
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  });

  const ScopedWritePathDecision.allowed({
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  }) : isAllowed = true;

  const ScopedWritePathDecision.blocked({
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  }) : isAllowed = false;
}

class _StrictRelativePathResult {
  final String relativePath;
  final String? error;

  const _StrictRelativePathResult.allowed(this.relativePath) : error = null;
  const _StrictRelativePathResult.blocked(this.error) : relativePath = '';

  bool get isBlocked => error != null;
}

/// Shaper 2.0 / WP3: path helpers for the Build flow.
///
/// Kept: the strict fail-closed scope inspector (the only path generated code
/// may take to disk), the project-relative writer, and small string helpers.
/// Gone: the permissive legacy resolvers (`ensureProjectRelative`,
/// `resolveProjectPath`, framework guessing, out_of_scope rerouting).
class PersistantFileHelper {
  PersistantFileHelper._();

  // ---------------------------------------------------------------------
  // String helpers
  // ---------------------------------------------------------------------

  static String sanitizeFileName(String name) {
    var n = name.trim();
    n = n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (n.isEmpty || n == '.' || n == '..') return '';
    return n;
  }

  static String sanitizeRelativePath(String path) {
    final norm = path.replaceAll('\\\\', '/').replaceAll('\\', '/');
    final rawParts = norm.split('/');
    final cleaned = <String>[];

    for (final raw in rawParts) {
      final part = sanitizeFileName(raw);
      if (part.isEmpty) continue;
      cleaned.add(part);
    }

    return cleaned.join('/');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _three(int n) => n.toString().padLeft(3, '0');

  static String timestampYYYYMMddHHmmsss(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}'
      '${_two(dt.month)}${_two(dt.day)}${_two(dt.hour)}${_two(dt.minute)}${_three(dt.microsecond)}';

  static String toSnakeSlug(String input) {
    final s = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+'), '')
        .replaceAll(RegExp(r'_+$'), '');

    return s.isEmpty ? 'no_specific_style' : s;
  }

  static bool isPlanningMetaPath(String path) {
    final rel = _normalizeRelative(sanitizeRelativePath(path));
    return rel == kPlanningMetaDir || rel.startsWith('$kPlanningMetaDir/');
  }

  // ---------------------------------------------------------------------
  // Strict inspector
  // ---------------------------------------------------------------------

  /// Fail-closed inspection of an AI-provided output path:
  /// - suspicious raw paths are blocked before sanitization,
  /// - `.` / `..` / empty segments, URLs, `~`, repeated slashes are blocked,
  /// - absolute paths outside the project root are blocked,
  /// - the normalized path must begin with exactly one selected scope,
  /// - nested selected-scope paths are blocked,
  /// - no fallback to any scope, no rerouting.
  static ScopedWritePathDecision inspectStrictInsideScopes(
    String rawPath, {
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool allowPlanningMetaFiles = false,
  }) {
    final root = _normalizePath(projectRoot);
    final raw = rawPath.trim();

    if (raw.isEmpty) {
      return const ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: 'Empty output file path.',
      );
    }

    final strictRel = _strictNormalizeRawToProjectRelative(raw, projectRoot: root);

    if (strictRel.isBlocked) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: strictRel.error ?? 'Output file path is unsafe.',
      );
    }

    final rel = strictRel.relativePath;

    if (rel.isEmpty) {
      return const ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: 'Output file path could not be normalized to a safe project-relative path.',
      );
    }

    if (allowPlanningMetaFiles && isPlanningMetaPath(rel)) {
      return ScopedWritePathDecision.allowed(
        normalizedRelativePath: rel,
        reason: 'Allowed planning metadata file.',
      );
    }

    final scopeRelPaths = normalizeScopeRelPaths(
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
      keepProjectRootScope: false,
    );

    if (scopeRelPaths.isEmpty) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'No selected scope folders were provided. Strict generated-code writes require explicit config scopes.',
      );
    }

    final nested = nestedSelectedScopeInsideAnother(
      relPath: rel,
      selectedScopeRelPaths: scopeRelPaths,
    );

    if (nested != null) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'Suspicious nested selected-scope path. The path appears to nest selected scope "$nested" inside another selected scope.',
      );
    }

    final matchingScopeRel = matchingScopeRelPathForRelativePath(
      rel,
      selectedScopeRelPaths: scopeRelPaths,
    );

    if (matchingScopeRel == null) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'Output file path is outside the selected scope folders. Generated code must use an explicit path beginning with one selected scope.',
      );
    }

    final matchingScopeAbs = matchingScopeRel.isEmpty ? root : _normalizePath('$root/$matchingScopeRel');

    return ScopedWritePathDecision.allowed(
      normalizedRelativePath: rel,
      matchingScopeRelPath: matchingScopeRel,
      matchingScopeFolderPath: matchingScopeAbs,
      reason: 'Output file path is inside selected scope "$matchingScopeRel".',
    );
  }

  static String? tryResolveInsideScopes(
    String rawPath, {
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool allowPlanningMetaFiles = false,
  }) {
    final decision = inspectStrictInsideScopes(
      rawPath,
      projectRoot: projectRoot,
      scopeFolderPaths: scopeFolderPaths,
      allowPlanningMetaFiles: allowPlanningMetaFiles,
    );

    if (!decision.isAllowed) return null;
    return decision.normalizedRelativePath;
  }

  static String? matchingScopeRelPathForRelativePath(
    String relativePath, {
    required List<String> selectedScopeRelPaths,
  }) {
    final rel = _normalizeRelative(relativePath);

    final matches = selectedScopeRelPaths
        .map(_normalizeRelative)
        .where((s) => _isInsideScope(rel, s))
        .toList(growable: false)
      ..sort((a, b) => b.length.compareTo(a.length));

    if (matches.isEmpty) return null;
    return matches.first;
  }

  static String? nestedSelectedScopeInsideAnother({
    required String relPath,
    required List<String> selectedScopeRelPaths,
  }) {
    final rel = _normalizeRelative(relPath);
    final scopes = selectedScopeRelPaths.map(_normalizeRelative).where((s) => s.isNotEmpty).toList();

    for (final outer in scopes) {
      if (!_isInsideScope(rel, outer)) continue;

      final tail = rel == outer ? '' : rel.substring(outer.length + 1);
      if (tail.isEmpty) continue;

      for (final inner in scopes) {
        if (inner == outer) continue;

        if (tail == inner || tail.startsWith('$inner/')) {
          return inner;
        }
      }
    }

    return null;
  }

  /// Normalizes absolute/relative scope folders to project-relative scope
  /// paths, longest first. The root scope ('') is dropped unless
  /// [keepProjectRootScope].
  static List<String> normalizeScopeRelPaths({
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool keepProjectRootScope = true,
  }) {
    if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) return const <String>[];

    final root = _normalizePath(projectRoot);
    final out = <String>[];
    final seen = <String>{};

    for (final raw in scopeFolderPaths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;

      var scope = trimmed.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

      if (_isAbsolute(scope)) {
        scope = _toProjectRelativePath(scope, root);
      } else {
        while (scope.startsWith('/')) {
          scope = scope.substring(1);
        }
      }

      scope = _normalizeRelative(sanitizeRelativePath(scope));

      if (scope.isEmpty && !keepProjectRootScope) continue;

      if (seen.add(scope)) {
        out.add(scope);
      }
    }

    out.sort((a, b) => b.length.compareTo(a.length));
    return out;
  }

  // ---------------------------------------------------------------------
  // Writer
  // ---------------------------------------------------------------------

  /// Writes [contents] to `dir/projectRelativePath`, refusing anything that
  /// would resolve outside [dir].
  static Future<File> writeProjectRelativeFile(
    Directory dir,
    String projectRelativePath,
    String contents,
  ) async {
    final relPath = sanitizeRelativePath(projectRelativePath);

    if (relPath.trim().isEmpty) {
      throw StateError('Refusing to write empty relative path.');
    }

    final file = File('${dir.path}/$relPath').absolute;

    final baseAbs = _normalizePath(dir.absolute.path);
    final fileAbs = _normalizePath(file.path);

    if (fileAbs != baseAbs && !fileAbs.startsWith('$baseAbs/')) {
      throw StateError('Refusing to write outside of base directory: ${file.path}');
    }

    await file.parent.create(recursive: true);
    await file.writeAsString(contents);

    return file;
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  static _StrictRelativePathResult _strictNormalizeRawToProjectRelative(
    String rawPath, {
    required String projectRoot,
  }) {
    final root = _normalizePath(projectRoot);
    var p = rawPath.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.isEmpty) {
      return const _StrictRelativePathResult.blocked('Empty output file path.');
    }

    if (p.contains('\u0000')) {
      return const _StrictRelativePathResult.blocked('Output file path contains a NUL byte.');
    }

    if (RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://').hasMatch(p)) {
      return const _StrictRelativePathResult.blocked('Output file path must not be a URL.');
    }

    if (p.startsWith('~')) {
      return const _StrictRelativePathResult.blocked(
          'Output file path must not use home-directory shorthand.');
    }

    while (p.startsWith('./')) {
      p = p.substring(2);
    }

    if (_isAbsolute(p)) {
      if (root.isNotEmpty && p.startsWith('$root/')) {
        p = p.substring(root.length + 1);
      } else if (root.isNotEmpty && p == root) {
        return const _StrictRelativePathResult.blocked(
            'Output file path points to the project root, not a file.');
      } else {
        return _StrictRelativePathResult.blocked(
          'Absolute output file path is outside the project root: "$rawPath".',
        );
      }
    } else if (root.isNotEmpty && p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
    }

    if (p.startsWith('/')) {
      return const _StrictRelativePathResult.blocked(
        'Output file path must be project-relative or an absolute path inside the project root.',
      );
    }

    if (p.isEmpty) {
      return const _StrictRelativePathResult.blocked('Output file path resolved to an empty path.');
    }

    if (p.endsWith('/')) {
      return _StrictRelativePathResult.blocked(
        'Output file path must point to a file, not a folder: "$rawPath".',
      );
    }

    if (p.contains('//')) {
      return _StrictRelativePathResult.blocked(
        'Output file path contains repeated slash segments: "$rawPath".',
      );
    }

    final parts = p.split('/');

    for (final part in parts) {
      if (part.trim().isEmpty) {
        return _StrictRelativePathResult.blocked(
          'Output file path contains an empty path segment: "$rawPath".',
        );
      }

      if (part == '.' || part == '..') {
        return _StrictRelativePathResult.blocked(
          'Output file path must not contain "." or ".." segments: "$rawPath".',
        );
      }

      final sanitized = sanitizeFileName(part);
      if (sanitized != part) {
        return _StrictRelativePathResult.blocked(
          'Output file path contains unsupported characters in segment "$part".',
        );
      }
    }

    final rel = _normalizeRelative(p);
    if (rel.isEmpty) {
      return const _StrictRelativePathResult.blocked('Output file path resolved to an empty path.');
    }

    return _StrictRelativePathResult.allowed(rel);
  }

  static bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:/').hasMatch(p);
  }

  static String _toProjectRelativePath(String maybeAbsolutePath, String projectRoot) {
    final root = _normalizePath(projectRoot);
    final p = _normalizePath(maybeAbsolutePath);

    if (p == root) return '';
    if (p.startsWith('$root/')) {
      return p.substring(root.length + 1);
    }

    return p;
  }

  static bool _isInsideScope(String targetRelPath, String scopeRelPath) {
    final target = _normalizeRelative(targetRelPath);
    final scope = _normalizeRelative(scopeRelPath);

    if (target.isEmpty) return false;
    if (scope.isEmpty) return true;

    return target == scope || target.startsWith('$scope/');
  }

  static String _normalizeRelative(String value) {
    var v = value.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

    while (v.startsWith('/')) {
      v = v.substring(1);
    }

    while (v.endsWith('/') && v.length > 1) {
      v = v.substring(0, v.length - 1);
    }

    return v;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}
