import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Shaper 2.0 / WP2: the only path from AI-generated files to disk.
///
/// Two steps, both driven by the UI (or auto-run):
/// 1. [inspectAll] — per file: replace | create | possiblePathMistake | blocked
///    (strict scope inspection, write eligibility, existence check, same-
///    basename lookup for the path-mistake detector).
/// 2. [apply] — writes the applicable inspections via the strict writer and
///    returns a report (skips are reported, never fatal).
enum FileApplyKind { replace, create, possiblePathMistake, blocked }

extension FileApplyKindX on FileApplyKind {
  String get label {
    switch (this) {
      case FileApplyKind.replace:
        return 'replace';
      case FileApplyKind.create:
        return 'new';
      case FileApplyKind.possiblePathMistake:
        return 'path mistake?';
      case FileApplyKind.blocked:
        return 'blocked';
    }
  }
}

class FileApplyInspection {
  final GeneratedFile file;

  /// Path as requested (AI output or user override).
  final String requestedPath;
  final FileApplyKind kind;

  /// Effective-root relative, normalized. Empty when unsafe.
  final String normalizedRelPath;
  final String? absPath;
  final String reason;

  /// Same-basename files inside the scopes (for retargeting).
  final List<String> suggestions;
  final int newLineCount;
  final int? existingLineCount;
  final String? matchingScopeRelPath;

  const FileApplyInspection({
    required this.file,
    required this.requestedPath,
    required this.kind,
    required this.normalizedRelPath,
    required this.reason,
    this.absPath,
    this.suggestions = const <String>[],
    required this.newLineCount,
    this.existingLineCount,
    this.matchingScopeRelPath,
  });

  bool get isApplicable => kind == FileApplyKind.replace || kind == FileApplyKind.create;

  String get displayPath => normalizedRelPath.isEmpty ? requestedPath : normalizedRelPath;

  String get lineCountLabel {
    if (existingLineCount == null) return '$newLineCount lines';
    return '$existingLineCount → $newLineCount lines';
  }
}

class AppliedFileEntry {
  final String relPath;
  final bool created;
  final int lineCount;

  const AppliedFileEntry({required this.relPath, required this.created, required this.lineCount});

  Map<String, dynamic> toJson() => {'relPath': relPath, 'created': created, 'lineCount': lineCount};
}

class SkippedFileEntry {
  final String requestedPath;
  final String reason;

  const SkippedFileEntry({required this.requestedPath, required this.reason});

  Map<String, dynamic> toJson() => {'requestedPath': requestedPath, 'reason': reason};
}

class WorkPlanApplyReport {
  final DateTime at;
  final String effectiveRootPath;
  final List<AppliedFileEntry> applied;
  final List<SkippedFileEntry> skipped;

  const WorkPlanApplyReport({
    required this.at,
    required this.effectiveRootPath,
    required this.applied,
    required this.skipped,
  });

  int get writtenCount => applied.length;
  int get createdCount => applied.where((a) => a.created).length;
  int get replacedCount => applied.where((a) => !a.created).length;
  bool get hasSkipped => skipped.isNotEmpty;
  bool get wroteAnything => applied.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'effectiveRootPath': effectiveRootPath,
        'applied': applied.map((a) => a.toJson()).toList(growable: false),
        'skipped': skipped.map((s) => s.toJson()).toList(growable: false),
      };

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Apply report')
      ..writeln()
      ..writeln('- Written: $writtenCount ($replacedCount replaced, $createdCount created)')
      ..writeln('- Skipped: ${skipped.length}')
      ..writeln('- Root: $effectiveRootPath');

    if (applied.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Written');
      for (final a in applied) {
        sb.writeln('- ${a.created ? '[new] ' : ''}${a.relPath} (${a.lineCount} lines)');
      }
    }

    if (skipped.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Skipped');
      for (final s in skipped) {
        sb.writeln('- `${s.requestedPath}` — ${s.reason}');
      }
    }

    return sb.toString();
  }
}

class WorkPlanFileApplier {
  final ProjectConfigSnapshot snapshot;

  WorkPlanFileApplier(this.snapshot) {
    if (snapshot.folderPolicies.isEmpty) {
      throw ProjectConfigException('Config snapshot "${snapshot.configName}" has no folder policies.');
    }
    if (snapshot.writeFolderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Config snapshot "${snapshot.configName}" has only READ-ONLY scopes; nothing can be applied.',
      );
    }
  }

  String get effectiveRoot => _normalizePath(snapshot.effectiveRootPath);

  List<String> get _writeScopes => snapshot.activeWriteFolderAbsPaths;

  // ---------------------------------------------------------------------
  // Inspection
  // ---------------------------------------------------------------------

  /// Inspects all files. [pathOverrides] maps the original AI fileName to a
  /// user-retargeted path; [acceptAsNew] lists original fileNames the user
  /// confirmed as genuinely new despite a same-basename hit.
  Future<List<FileApplyInspection>> inspectAll(
    List<GeneratedFile> files, {
    Map<String, String>? pathOverrides,
    Set<String>? acceptAsNew,
  }) async {
    final index = await buildBasenameIndex();
    final out = <FileApplyInspection>[];

    for (final f in files) {
      out.add(await inspect(
        f,
        overridePath: pathOverrides?[f.fileName],
        acceptAsNew: acceptAsNew?.contains(f.fileName) ?? false,
        basenameIndex: index,
      ));
    }

    return out;
  }

  Future<FileApplyInspection> inspect(
    GeneratedFile file, {
    String? overridePath,
    bool acceptAsNew = false,
    Map<String, List<String>>? basenameIndex,
  }) async {
    final requested = (overridePath ?? file.fileName).trim();
    final newLines = file.lineCount;
    final index = basenameIndex ?? await buildBasenameIndex();

    if (requested.isEmpty) {
      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.blocked,
        normalizedRelPath: '',
        reason: 'Empty file path in AI output.',
        newLineCount: newLines,
      );
    }

    final decision = PersistantFileHelper.inspectStrictInsideScopes(
      requested,
      projectRoot: effectiveRoot,
      scopeFolderPaths: _writeScopes,
      allowPlanningMetaFiles: false,
    );

    final baseName = _basename(requested);

    if (!decision.isAllowed) {
      var reason = decision.reason;
      final rel = decision.normalizedRelativePath;

      if (rel.isNotEmpty) {
        final policy = snapshot.matchingFolderPolicyForRelativePath(rel);
        if (policy != null && policy.isReadOnly) {
          reason =
              'Inside READ-ONLY scope "${policy.folderRelPath}" — read-only scopes never accept writes. $reason';
        }
      }

      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.blocked,
        normalizedRelPath: rel,
        reason: reason,
        suggestions: _suggestionsFor(baseName, index, exclude: rel),
        newLineCount: newLines,
      );
    }

    final rel = decision.normalizedRelativePath;

    if (!snapshot.isWriteEligibleRelativePath(rel)) {
      final policy = snapshot.matchingFolderPolicyForRelativePath(rel);
      final allowed =
          policy == null ? '(none)' : (policy.effectiveAllowedFileExtensions.toList()..sort()).join(', ');
      final dot = _basename(rel).startsWith('.');

      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.blocked,
        normalizedRelPath: rel,
        reason: dot
            ? 'Dot-named files are always read-only context and never written.'
            : 'File extension/name is not allowed in scope "${policy?.folderRelPath ?? '?'}" (allowed: $allowed).',
        newLineCount: newLines,
        matchingScopeRelPath: decision.matchingScopeRelPath,
      );
    }

    final abs = '$effectiveRoot/$rel';

    FileSystemEntityType type;
    try {
      type = await FileSystemEntity.type(abs, followLinks: false);
    } catch (e) {
      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.blocked,
        normalizedRelPath: rel,
        absPath: abs,
        reason: 'Failed to inspect target path: $e',
        newLineCount: newLines,
        matchingScopeRelPath: decision.matchingScopeRelPath,
      );
    }

    if (type == FileSystemEntityType.directory) {
      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.blocked,
        normalizedRelPath: rel,
        absPath: abs,
        reason: 'Target path is a directory.',
        newLineCount: newLines,
        matchingScopeRelPath: decision.matchingScopeRelPath,
      );
    }

    if (type == FileSystemEntityType.file) {
      int? existingLines;
      try {
        final content = await File(abs).readAsString();
        existingLines = content.isEmpty ? 0 : content.split('\n').length;
      } catch (_) {
        existingLines = null;
      }

      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.replace,
        normalizedRelPath: rel,
        absPath: abs,
        reason: 'Existing file will be replaced.',
        newLineCount: newLines,
        existingLineCount: existingLines,
        matchingScopeRelPath: decision.matchingScopeRelPath,
      );
    }

    final suggestions = _suggestionsFor(baseName, index, exclude: rel);

    if (suggestions.isNotEmpty && !acceptAsNew) {
      return FileApplyInspection(
        file: file,
        requestedPath: requested,
        kind: FileApplyKind.possiblePathMistake,
        normalizedRelPath: rel,
        absPath: abs,
        reason: 'Path does not exist, but a file with the same name exists at: ${suggestions.join(', ')}. '
            'Retarget or confirm as new file.',
        suggestions: suggestions,
        newLineCount: newLines,
        matchingScopeRelPath: decision.matchingScopeRelPath,
      );
    }

    return FileApplyInspection(
      file: file,
      requestedPath: requested,
      kind: FileApplyKind.create,
      normalizedRelPath: rel,
      absPath: abs,
      reason: 'New file will be created.',
      suggestions: suggestions,
      newLineCount: newLines,
      matchingScopeRelPath: decision.matchingScopeRelPath,
    );
  }

  /// Lowercase basename -> effective-root relative paths, over ALL scopes
  /// (read-only included: a same-name file in a RO scope is a useful hint).
  Future<Map<String, List<String>>> buildBasenameIndex() async {
    final out = <String, List<String>>{};
    final visited = <String>{};
    final queue = <Directory>[];

    for (final abs in snapshot.activeFolderAbsPaths) {
      final d = Directory(abs);
      if (await d.exists()) queue.add(d);
    }

    while (queue.isNotEmpty) {
      final dir = queue.removeLast();
      final dirPath = _normalizePath(dir.path);
      if (!visited.add(dirPath)) continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = _normalizePath(entity.path);
          final type = await FileSystemEntity.type(path, followLinks: false);

          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) queue.add(Directory(path));
            continue;
          }

          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          final rel = _toRelative(path, effectiveRoot);
          if (!snapshot.isReadEligibleRelativePath(rel)) continue;

          out.putIfAbsent(_basename(rel).toLowerCase(), () => <String>[]).add(rel);
        }
      } catch (_) {
        // Unreadable directories are skipped; the index is a hint, not a gate.
      }
    }

    for (final list in out.values) {
      list.sort();
    }

    return out;
  }

  // ---------------------------------------------------------------------
  // Apply
  // ---------------------------------------------------------------------

  Future<WorkPlanApplyReport> apply(Iterable<FileApplyInspection> inspections) async {
    final applied = <AppliedFileEntry>[];
    final skipped = <SkippedFileEntry>[];
    final rootDir = Directory(effectiveRoot);

    for (final ins in inspections) {
      if (!ins.isApplicable) {
        skipped.add(SkippedFileEntry(
          requestedPath: ins.displayPath,
          reason: '${ins.kind.label}: ${ins.reason}',
        ));
        continue;
      }

      try {
        await PersistantFileHelper.writeProjectRelativeFile(rootDir, ins.normalizedRelPath, ins.file.code);
        applied.add(AppliedFileEntry(
          relPath: ins.normalizedRelPath,
          created: ins.kind == FileApplyKind.create,
          lineCount: ins.newLineCount,
        ));
      } catch (e) {
        skipped.add(SkippedFileEntry(requestedPath: ins.displayPath, reason: 'Write failed: $e'));
      }
    }

    return WorkPlanApplyReport(
      at: DateTime.now(),
      effectiveRootPath: effectiveRoot,
      applied: applied,
      skipped: skipped,
    );
  }

  /// Convenience: inspect + apply everything applicable (auto-run mode).
  /// Path-mistake candidates are NOT auto-created; they land in `skipped`.
  Future<WorkPlanApplyReport> inspectAndApplyAll(List<GeneratedFile> files) async {
    final inspections = await inspectAll(files);
    return apply(inspections);
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  List<String> _suggestionsFor(String baseName, Map<String, List<String>> index, {String exclude = ''}) {
    final hits = index[baseName.toLowerCase()];
    if (hits == null || hits.isEmpty) return const <String>[];
    final ex = _normalizeRelative(exclude);
    return hits.where((h) => h != ex).toList(growable: false);
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static String _toRelative(String path, String root) {
    final p = _normalizePath(path);
    final r = _normalizePath(root);
    if (p == r) return '';
    if (p.startsWith('$r/')) return p.substring(r.length + 1);
    return p;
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
