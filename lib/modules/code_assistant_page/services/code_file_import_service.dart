import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/missing_imports_dialog.dart';
import 'package:flutter/material.dart';

/// Result model for building prompts from selected code files.
///
/// - [prompt] preserves legacy behavior (single concatenated text blob).
/// - [structuredFiles] provides the same file set as discrete path+content objects,
///   enabling callers to attach files to provider payloads without reparsing.
class BuildPromptResult {
  BuildPromptResult({
    required this.prompt,
    required this.includedFiles,
    this.structuredFiles = const [],
  });

  final String prompt;
  final List<String> includedFiles;
  final List<ProjectFile> structuredFiles;
}

class _PromptAssembly {
  final String prompt;
  final List<ProjectFile> structuredFiles;

  const _PromptAssembly({required this.prompt, required this.structuredFiles});
}

/// Service: Resolves internal Dart imports and exports for selected files and builds a consolidated prompt.
class CodeFileImportService {
  /// Builds the prompt by reading all selected files and auto-discovering internal imports (.dart only)
  /// and exports. If internal references are found that were not initially selected, a dialog will be
  /// shown to let the user add them. The resulting prompt includes the initial selection plus all
  /// confirmed extra files.
  ///
  /// Important for structured payload mode:
  /// - [includedFiles] and [structuredFiles] are deduplicated in stable order so each file is attached
  ///   exactly once as a discrete payload entry.
  static Future<BuildPromptResult> buildPromptFromPickedFiles({
    required BuildContext context,
    required List<String> initialFilePaths,
  }) async {
    final root = currentGlobalEditorRootPath;
    final packageName = await _readPackageName(root);

    // Discover the full closure of internal imports/exports from the initial selection.
    final closure = await _discoverInternalImportsClosure(
      seedFiles: initialFilePaths,
      projectRoot: root,
      packageName: packageName,
    );

    // Extra files are closure minus the initial selection.
    final initialSet = initialFilePaths.map(_normalizePath).toSet();
    final extraCandidates = closure.difference(initialSet).toList()..sort();

    List<String> selectedExtras = const [];
    if (extraCandidates.isNotEmpty) {
      selectedExtras =
          await MissingImportsDialog.askUserToConfirm(context: context, foundFiles: extraCandidates) ??
              const [];
    }

    final merged = <String>[
      ...initialFilePaths.map(_normalizePath),
      ...selectedExtras.map(_normalizePath),
    ];

    final finalFiles = _dedupePreservingOrder(merged);

    final assembled = await _assemblePromptAndFiles(finalFiles);
    return BuildPromptResult(
      prompt: assembled.prompt,
      includedFiles: finalFiles,
      structuredFiles: assembled.structuredFiles,
    );
  }

  // --- Internal helpers ---

  static Future<_PromptAssembly> _assemblePromptAndFiles(List<String> filePaths) async {
    final buffer = StringBuffer();
    final structured = <ProjectFile>[];

    for (final filePath in filePaths) {
      try {
        final file = File(filePath);
        if (!await file.exists()) continue;
        final rawContent = await file.readAsString();
        final content = FilePathCommentLineCleaner.removeLinesWithFilePathComments(
          rawContent,
          filePath,
        );

        structured.add(ProjectFile(filePath: filePath, content: content));

        // Legacy combined prompt format
        buffer.writeln('//beginning of new file. file name: $filePath\n');
        buffer.writeln(content);
        buffer.writeln();
      } catch (_) {
        // If reading fails for any file, skip it but continue assembling.
      }
    }

    return _PromptAssembly(prompt: buffer.toString(), structuredFiles: structured);
  }

  static Future<Set<String>> _discoverInternalImportsClosure({
    required List<String> seedFiles,
    required String projectRoot,
    required String? packageName,
  }) async {
    final normalizedRoot = _normalizePath(projectRoot);
    final visited = <String>{};
    final closure = <String>{}..addAll(seedFiles.map(_normalizePath));

    final queue = <String>[];
    // Only .dart files participate in import/export scan.
    for (final f in seedFiles) {
      if (f.toLowerCase().endsWith('.dart')) queue.add(_normalizePath(f));
    }

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      if (visited.contains(current)) continue;
      visited.add(current);

      final currentFile = File(current);
      if (!await currentFile.exists()) continue;
      String src;
      try {
        src = await currentFile.readAsString();
      } catch (_) {
        continue;
      }

      final referencedUris = _extractImportAndExportUris(src);
      for (final uri in referencedUris) {
        final resolved = _resolveImportUriToPath(
          importUri: uri,
          currentFilePath: current,
          projectRoot: normalizedRoot,
          packageName: packageName,
        );
        if (resolved == null) continue;
        final normalizedResolved = _normalizePath(resolved);
        if (!normalizedResolved.startsWith(normalizedRoot)) continue; // ensure in project
        if (!await File(normalizedResolved).exists()) continue;

        final alreadyKnown = closure.contains(normalizedResolved);
        closure.add(normalizedResolved);
        if (!alreadyKnown && normalizedResolved.toLowerCase().endsWith('.dart')) {
          // Also scan this newly found file for its imports/exports.
          queue.add(normalizedResolved);
        }
      }
    }

    return closure;
  }

  /// Extracts URIs from both import and export directives.
  /// Matches patterns like:
  ///   import 'x.dart';
  ///   export "y.dart" show Foo;
  static Iterable<String> _extractImportAndExportUris(String source) {
    final regex = RegExp(
      '^\\s*(?:import|export)\\s+([\'\"])([^\'\"]+)\\1',
      multiLine: true,
    );
    return regex.allMatches(source).map((m) => m.group(2)!).where((s) => s.isNotEmpty);
  }

  static String? _resolveImportUriToPath({
    required String importUri,
    required String currentFilePath,
    required String projectRoot,
    required String? packageName,
  }) {
    if (importUri.startsWith('dart:')) return null; // SDK reference

    // External package dependency (not this project)
    if (importUri.startsWith('package:')) {
      final without = importUri.substring('package:'.length);
      final slash = without.indexOf('/');
      if (slash <= 0) return null; // malformed
      final pkg = without.substring(0, slash);
      final rest = without.substring(slash + 1);
      if (packageName == null || pkg != packageName) return null; // external dependency
      // Internal package reference -> map to <root>/lib/<rest>
      return _joinPaths(projectRoot, 'lib/$rest');
    }

    // Relative or absolute file reference
    try {
      final baseUri = File(currentFilePath).parent.uri;
      final resolvedUri = baseUri.resolve(importUri);
      return File.fromUri(resolvedUri).path;
    } catch (_) {
      return null;
    }
  }

  static String _normalizePath(String path) => File(path).absolute.path;

  static String _joinPaths(String a, String b) {
    final aUri = Directory(a).uri;
    final resolved = aUri.resolve(b);
    return File.fromUri(resolved).path;
  }

  static List<String> _dedupePreservingOrder(List<String> items) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      if (seen.add(item)) {
        out.add(item);
      }
    }
    return out;
  }

  static Future<String?> _readPackageName(String projectRoot) async {
    try {
      final pubspec = File(_joinPaths(projectRoot, 'pubspec.yaml'));
      if (!await pubspec.exists()) return null;
      final lines = await pubspec.readAsLines();
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.startsWith('name:')) {
          final name = trimmed.substring('name:'.length).trim();
          if (name.isNotEmpty) return name;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
