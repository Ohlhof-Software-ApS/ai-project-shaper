// import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';

// /// Result of normalizing an input/context pair.
// class StructuredInputNormalizationResult {
//   final String input;
//   final ProjectSnapshotContext? projectSnapshotContext;

//   const StructuredInputNormalizationResult({
//     required this.input,
//     required this.projectSnapshotContext,
//   });
// }

// /// Converts legacy "single big input string" project snapshots into structured
// /// [ProjectSnapshotContext] (one file entry per file) when possible.
// ///
// /// Also handles plan-request detaching and idempotent PLAN REQUEST section
// /// merging so providers receive deterministic structured context.
// class StructuredInputNormalizer {
//   StructuredInputNormalizer._();

//   static final RegExp _fileMarkerExp = RegExp(
//     r'^[ \t]*//beginning of new file\. file name:\s*(.+?)\s*$',
//     multiLine: true,
//   );

//   static final RegExp _planPromptOnlyExp = RegExp(r'^\s*//PLAN\b[\s\S]*$');

//   /// PLAN REQUEST extraction must *not* be cut by arbitrary markdown headings
//   /// written by users inside their long-form request.
//   ///
//   /// We therefore only stop the section at known tool headings used by our
//   /// structured context pipeline, or at end-of-input.
//   static final RegExp _planSectionExp = RegExp(
//     r'^##\s*PLAN REQUEST\b[\s\S]*?(?=^##\s*(?:PROJECT SNAPSHOT NOTE|PROJECT SNAPSHOT|TESTS SNAPSHOT|ASSETS LIST|PLAN REQUEST)\b|\z)',
//     multiLine: true,
//   );

//   static const String _detachedPlanInstruction = 'Use attached project context and PLAN REQUEST section.';

//   /// Converts plain text to a detached plan-request section while preserving
//   /// multiline formatting.
//   static String asDetachedPlanRequestSection(String plainTextRequest) {
//     final normalized = plainTextRequest.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trimRight();
//     if (normalized.trim().isEmpty) return '## PLAN REQUEST\n';
//     return '## PLAN REQUEST\n$normalized';
//   }

//   static StructuredInputNormalizationResult normalize({
//     required String input,
//     ProjectSnapshotContext? projectSnapshotContext,
//   }) {
//     final existing = projectSnapshotContext;

//     // 1) Extract explicit PLAN REQUEST sections from input and merge idempotently.
//     final explicitExtraction = _extractPlanSectionsFromText(input);
//     var workingInput = explicitExtraction.remainingText;
//     var workingContext = existing;

//     if (explicitExtraction.sections.isNotEmpty) {
//       workingContext = _mergePlanSections(
//         existingContext: workingContext,
//         planSections: explicitExtraction.sections,
//       );

//       final normalizedRemaining = workingInput.trim();
//       workingInput = normalizedRemaining.isEmpty ? _detachedPlanInstruction : workingInput;
//     }

//     // 2) Legacy pure //PLAN prompt detaching.
//     final detachedLegacy = _tryDetachLegacyPlanRequest(
//       rawInput: workingInput.trim(),
//       existingContext: workingContext,
//     );
//     if (detachedLegacy != null) {
//       return detachedLegacy;
//     }

//     // 3) If caller already provided core files/core snapshot, keep as-is.
//     final hasExistingCore = (workingContext?.coreFiles != null && workingContext!.coreFiles!.isNotEmpty) ||
//         ((workingContext?.coreSnapshot ?? '').trim().isNotEmpty);

//     if (hasExistingCore || workingInput.trim().isEmpty) {
//       return StructuredInputNormalizationResult(
//         input: workingInput,
//         projectSnapshotContext: workingContext,
//       );
//     }

//     // 4) Parse legacy combined file blob into coreFiles.
//     final parsed = _parseLegacyCombinedInput(workingInput);
//     if (parsed == null || parsed.files.isEmpty) {
//       return StructuredInputNormalizationResult(
//         input: workingInput,
//         projectSnapshotContext: workingContext,
//       );
//     }

//     final noteParts = <String>[];
//     final existingNote = (workingContext?.note ?? '').trim();
//     if (existingNote.isNotEmpty) {
//       noteParts.add(existingNote);
//     }
//     noteParts.add('Core files were extracted from legacy combined input format.');

//     final mergedContext = ProjectSnapshotContext(
//       coreFiles: parsed.files,
//       testsSnapshot: workingContext?.testsSnapshot,
//       assetsSnapshot: workingContext?.assetsSnapshot,
//       note: noteParts.join('\n\n'),
//     );

//     final normalizedInput =
//         parsed.prefixText.isNotEmpty ? parsed.prefixText : 'Use attached project context.';

//     return StructuredInputNormalizationResult(
//       input: normalizedInput,
//       projectSnapshotContext: mergedContext,
//     );
//   }

//   static StructuredInputNormalizationResult? _tryDetachLegacyPlanRequest({
//     required String rawInput,
//     required ProjectSnapshotContext? existingContext,
//   }) {
//     if (rawInput.isEmpty) return null;
//     if (!_planPromptOnlyExp.hasMatch(rawInput)) return null;

//     final mergedContext = _mergePlanSections(
//       existingContext: existingContext,
//       planSections: [asDetachedPlanRequestSection(rawInput)],
//     );

//     return StructuredInputNormalizationResult(
//       input: _detachedPlanInstruction,
//       projectSnapshotContext: mergedContext,
//     );
//   }

//   static _PlanSectionExtraction _extractPlanSectionsFromText(String text) {
//     if (text.trim().isEmpty) {
//       return const _PlanSectionExtraction(sections: <String>[], remainingText: '');
//     }

//     final sections = <String>[];
//     final matches = _planSectionExp.allMatches(text).toList(growable: false);

//     if (matches.isEmpty) {
//       return _PlanSectionExtraction(sections: sections, remainingText: text);
//     }

//     final sb = StringBuffer();
//     int cursor = 0;

//     for (final m in matches) {
//       if (m.start > cursor) {
//         sb.write(text.substring(cursor, m.start));
//       }
//       final section = (m.group(0) ?? '').trimRight();
//       if (section.trim().isNotEmpty) {
//         sections.add(section);
//       }
//       cursor = m.end;
//     }

//     if (cursor < text.length) {
//       sb.write(text.substring(cursor));
//     }

//     final remaining = sb.toString().trim();
//     return _PlanSectionExtraction(sections: sections, remainingText: remaining);
//   }

//   static ProjectSnapshotContext _mergePlanSections({
//     required ProjectSnapshotContext? existingContext,
//     required List<String> planSections,
//   }) {
//     final incoming =
//         planSections.map((e) => e.trimRight()).where((e) => e.trim().isNotEmpty).toList(growable: false);

//     final existingNote = (existingContext?.note ?? '').trim();
//     final existingPlanSections = _extractPlanSectionsFromText(existingNote).sections;
//     final noteWithoutPlanSections = _stripPlanSections(existingNote);

//     final merged = <String>[];
//     final seen = <String>{};

//     void addSection(String section) {
//       final key = _normalizeForDedup(section);
//       if (key.isEmpty) return;
//       if (seen.add(key)) {
//         merged.add(section.trimRight());
//       }
//     }

//     for (final s in existingPlanSections) {
//       addSection(s);
//     }
//     for (final s in incoming) {
//       addSection(s);
//     }

//     final noteParts = <String>[];
//     if (noteWithoutPlanSections.isNotEmpty) {
//       noteParts.add(noteWithoutPlanSections);
//     }
//     noteParts.addAll(merged);

//     final finalNote = noteParts.join('\n\n').trim();

//     return ProjectSnapshotContext(
//       coreSnapshot: existingContext?.coreSnapshot,
//       coreFiles: existingContext?.coreFiles,
//       testsSnapshot: existingContext?.testsSnapshot,
//       assetsSnapshot: existingContext?.assetsSnapshot,
//       note: finalNote.isEmpty ? null : finalNote,
//     );
//   }

//   static String _stripPlanSections(String note) {
//     if (note.trim().isEmpty) return '';
//     final stripped = note.replaceAll(_planSectionExp, '').trim();
//     return stripped;
//   }

//   static String _normalizeForDedup(String text) {
//     final lowered = text.toLowerCase();
//     return lowered.replaceAll(RegExp(r'\s+'), ' ').trim();
//   }

//   static _LegacyParsedInput? _parseLegacyCombinedInput(String source) {
//     final matches = _fileMarkerExp.allMatches(source).toList(growable: false);
//     if (matches.isEmpty) return null;

//     final files = <ProjectFile>[];

//     final prefixText = source.substring(0, matches.first.start).trim();

//     for (int i = 0; i < matches.length; i++) {
//       final match = matches[i];
//       final filePath = (match.group(1) ?? '').trim();
//       if (filePath.isEmpty) continue;

//       final contentStart = match.end;
//       final contentEnd = (i + 1 < matches.length) ? matches[i + 1].start : source.length;

//       String content = source.substring(contentStart, contentEnd);
//       // Remove a single leading line break after marker for cleaner code body.
//       content = content.replaceFirst(RegExp(r'^\r?\n'), '');
//       content = content.trimRight();

//       files.add(ProjectFile(filePath: filePath, content: content));
//     }

//     if (files.isEmpty) return null;

//     return _LegacyParsedInput(prefixText: prefixText, files: files);
//   }
// }

// class _LegacyParsedInput {
//   final String prefixText;
//   final List<ProjectFile> files;

//   const _LegacyParsedInput({
//     required this.prefixText,
//     required this.files,
//   });
// }

// class _PlanSectionExtraction {
//   final List<String> sections;
//   final String remainingText;

//   const _PlanSectionExtraction({required this.sections, required this.remainingText});
// }
