import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

/// Result of normalizing an input/context pair.
class StructuredInputNormalizationResult {
  final String input;
  final ProjectSnapshotContext? projectSnapshotContext;

  const StructuredInputNormalizationResult({
    required this.input,
    required this.projectSnapshotContext,
  });
}

/// Converts legacy "single big input string" project snapshots into structured
/// [ProjectSnapshotContext] (one file entry per file) when possible.
///
/// Why:
/// - Older flows sometimes pass many files concatenated into one string using
///   markers like:
///   `//beginning of new file. file name: <path>`
/// - Newer provider payloads support attaching files as discrete entries.
///
/// This helper keeps callers backward-compatible while nudging all structured
/// methods toward the unified context format.
class StructuredInputNormalizer {
  StructuredInputNormalizer._();

  static final RegExp _fileMarkerExp = RegExp(
    r'(?m)^[ \t]*//beginning of new file\. file name:\s*(.+?)\s*$',
  );

  static final RegExp _planPromptStartExp = RegExp(r'^[ \t]*//PLAN\b');

  static const String _detachedPlanInstruction =
      'Use attached project context and PLAN REQUEST section.';

  static StructuredInputNormalizationResult normalize({
    required String input,
    ProjectSnapshotContext? projectSnapshotContext,
  }) {
    final existing = projectSnapshotContext;
    final trimmedInput = input.trim();

    // Plan-request detaching:
    // If the input is an explicit //PLAN prompt, attach it as a dedicated
    // context note entry so providers can send it as its own payload section.
    // This keeps plan prompts aligned with the newer "discrete entry" model.
    final detachedPlan = _tryDetachPlanRequest(
      rawInput: trimmedInput,
      existingContext: existing,
    );
    if (detachedPlan != null) {
      return detachedPlan;
    }

    // If caller already provided core files/core snapshot, keep as-is.
    final hasExistingCore =
        (existing?.coreFiles != null && existing!.coreFiles!.isNotEmpty) ||
            ((existing?.coreSnapshot ?? '').trim().isNotEmpty);

    if (hasExistingCore || trimmedInput.isEmpty) {
      return StructuredInputNormalizationResult(
        input: input,
        projectSnapshotContext: projectSnapshotContext,
      );
    }

    final parsed = _parseLegacyCombinedInput(input);
    if (parsed == null || parsed.files.isEmpty) {
      return StructuredInputNormalizationResult(
        input: input,
        projectSnapshotContext: projectSnapshotContext,
      );
    }

    final noteParts = <String>[];
    final existingNote = (existing?.note ?? '').trim();
    if (existingNote.isNotEmpty) {
      noteParts.add(existingNote);
    }
    noteParts.add('Core files were extracted from legacy combined input format.');

    final mergedContext = ProjectSnapshotContext(
      coreFiles: parsed.files,
      testsSnapshot: existing?.testsSnapshot,
      assetsSnapshot: existing?.assetsSnapshot,
      note: noteParts.join('\n\n'),
    );

    final normalizedInput = parsed.prefixText.isNotEmpty
        ? parsed.prefixText
        : 'Use attached project context.';

    return StructuredInputNormalizationResult(
      input: normalizedInput,
      projectSnapshotContext: mergedContext,
    );
  }

  static StructuredInputNormalizationResult? _tryDetachPlanRequest({
    required String rawInput,
    required ProjectSnapshotContext? existingContext,
  }) {
    if (rawInput.isEmpty) return null;
    if (!_planPromptStartExp.hasMatch(rawInput)) return null;

    final mergedContext = _appendPlanRequestNote(
      existingContext: existingContext,
      planRequest: rawInput,
    );

    return StructuredInputNormalizationResult(
      input: _detachedPlanInstruction,
      projectSnapshotContext: mergedContext,
    );
  }

  static ProjectSnapshotContext _appendPlanRequestNote({
    required ProjectSnapshotContext? existingContext,
    required String planRequest,
  }) {
    final notes = <String>[];

    final existingNote = (existingContext?.note ?? '').trim();
    if (existingNote.isNotEmpty) {
      notes.add(existingNote);
    }

    notes.add('## PLAN REQUEST\n${planRequest.trim()}');

    return ProjectSnapshotContext(
      coreSnapshot: existingContext?.coreSnapshot,
      coreFiles: existingContext?.coreFiles,
      testsSnapshot: existingContext?.testsSnapshot,
      assetsSnapshot: existingContext?.assetsSnapshot,
      note: notes.join('\n\n'),
    );
  }

  static _LegacyParsedInput? _parseLegacyCombinedInput(String source) {
    final matches = _fileMarkerExp.allMatches(source).toList(growable: false);
    if (matches.isEmpty) return null;

    final files = <ProjectFile>[];

    final prefixText = source.substring(0, matches.first.start).trim();

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];
      final filePath = (match.group(1) ?? '').trim();
      if (filePath.isEmpty) continue;

      final contentStart = match.end;
      final contentEnd = (i + 1 < matches.length) ? matches[i + 1].start : source.length;

      String content = source.substring(contentStart, contentEnd);
      // Remove a single leading line break after marker for cleaner code body.
      content = content.replaceFirst(RegExp(r'^\r?\n'), '');
      content = content.trimRight();

      files.add(ProjectFile(filePath: filePath, content: content));
    }

    if (files.isEmpty) return null;

    return _LegacyParsedInput(prefixText: prefixText, files: files);
  }
}

class _LegacyParsedInput {
  final String prefixText;
  final List<ProjectFile> files;

  const _LegacyParsedInput({
    required this.prefixText,
    required this.files,
  });
}
