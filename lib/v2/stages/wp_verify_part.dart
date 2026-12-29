import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/stages/v2_preamble.dart';

const String _kWpVerifyInstructions = '''
$kV2Preamble
[context]
A work package was executed and applied. The prompt contains its CONTRACT, the requirement lines it claims, the relevant SYSTEM SPEC, the list of files it delivered (attached in full, with their direct imports), the gate result if a build/analyze command ran, and the executor's summary. Everything else in the scoped projects is in the SURFACE MAP.
[/context]
[goal]
Tell the tool, criterion by criterion and requirement by requirement, what is IMPLEMENTED in the attached code - with a file:line citation for every pass - so the ledger becomes a matrix of facts and the executor's fix round knows exactly what to do.
[/goal]
[tasks]
You are a FRESH pair of eyes. You did not write this code; the executor's summary is a claim, not evidence. Read the code.
1. For each acceptance criterion of the contract, in order, output status pass | fail | unclear with a citation of the form path:line pointing at the line that satisfies it (or the line where it should have been) and a one-line note. Copy the criterion text EXACTLY as given, every criterion EXACTLY ONCE - the tool marks omitted criteria as unclear and the package cannot pass then. A criterion without a citation cannot pass - if you cannot point at the line, it is unclear at best.
2. Citations: path exactly as the file is attached, line = a physical line number inside that attached file. The tool rejects citations into files that are not attached in full or lines outside the file - such passes become unclear.
3. For each requirement id of the contract decide satisfied (implemented in the attached code) or missing. Ids are the exact ledger ids. A requirement counts as satisfied ONLY when at least one PASSING criterion names its id (e.g. "R3") in its note - that is how the tool links the id to a citation; an unlinked satisfied id is downgraded to missing, an id without any verdict counts as missing.
4. seamDeviations: every signature in the code that differs from what the contract provides or consumes (name, parameters, return type, path, field names, error code) - one line each, with path:line. These are the bugs no single executor can see.
5. passed = 1 only when every criterion passes and no must-requirement is missing. Otherwise 0.
6. fixInstructions: concrete markdown for the executor's fix round - per item: file, what to change, why (which criterion / requirement / seam). Empty when passed. Do not rewrite the code yourself.
7. summary: 2-5 lines - what is solid, what is not.
<important>"Mentioned in a comment or in the summary" is not "implemented". A button without a handler, a mapping that is never called, a type that is never used, a state that is never rendered = fail. Trust nothing you cannot cite. No taste review: I am not asking whether you would have structured it differently, only whether it does what the contract says. If the gate output shows errors, the package is not passed regardless of anything else.</important>
[/tasks]
[output]
criteria => criterion (verbatim, each exactly once), status (pass|fail|unclear), citation (path:line), note (names the requirement ids it proves);
satisfiedRequirementIds, missingRequirementIds => exact ledger ids;
seamDeviations => one line each with path:line;
passed => 1 or 0;
fixInstructions => markdown for the fix round, empty when passed;
summary => 2-5 lines;
[/output]
''';

/// Stage `wp_verify`: a fresh call checks the applied files against the
/// contract. Context mode: selected (delivered files + direct imports).
///
/// [parse] does not trust the model: with the contract given, every contract
/// criterion must be judged, a pass needs a `path:line` inside the files
/// attached to that very call, a satisfied id needs a passing criterion that
/// names it, and ids without verdict count as missing.
class WpVerifyPart implements StructuredCallPart {
  const WpVerifyPart();

  @override
  String get systemInstructions => _kWpVerifyInstructions;

  @override
  List<JsonPropery> get properties => [
        ArrayPropery(
          'criteria',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'criterion': StringPropery('criterion'),
            'status': StringPropery('status'),
            'citation': StringPropery('citation'),
            'note': StringPropery('note'),
          },
        ),
        ArrayPropery('satisfiedRequirementIds', itemsType: JsonPropertyType.string),
        ArrayPropery('missingRequirementIds', itemsType: JsonPropertyType.string),
        ArrayPropery('seamDeviations', itemsType: JsonPropertyType.string),
        NumberPropery('passed', minimum: 0, maximum: 1),
        StringPropery('fixInstructions'),
        StringPropery('summary'),
      ];

  @override
  String get outputName => 'micro_work_package_verify';

  @override
  String get outputDescription =>
      'Verdict per acceptance criterion with file:line citations, satisfied/missing requirement ids, seam deviations, passed flag and fix instructions.';

  /// The verify input: contract, claimed requirement lines, system spec (+
  /// amendments), delivered files, gate results, executor summary. The
  /// surface map travels as a context section.
  static String buildInput({
    required WorkPackage wp,
    required WpContract contract,
    required MicroPlan micro,
    required List<String> deliveredFiles,
    List<GateResult> gateResults = const <GateResult>[],
    String executorSummary = '',
    int attempt = 1,
  }) {
    final sb = StringBuffer()
      ..writeln('### VERIFY WP ${wp.index} — ${wp.title} (attempt $attempt) ###')
      ..writeln('Goal: ${wp.goal}')
      ..writeln('Deliverable: ${wp.deliverable}')
      ..writeln('### END ###')
      ..writeln()
      ..write(contract.toPromptBlock())
      ..writeln()
      ..writeln(
          '### REQUIREMENTS THIS WP CLAIMS (from the ledger — decide satisfied or missing for each id; a satisfied id must be named in the note of a passing criterion) ###');

    if (contract.requirementIds.isEmpty) {
      sb.writeln('(none — judge the acceptance criteria only)');
    } else {
      for (final id in contract.requirementIds) {
        final q = micro.requirementById(id);
        if (q == null) {
          sb.writeln('- ${id.toUpperCase()} (unknown to the ledger — report it as missing)');
        } else {
          sb.writeln('- ${q.id} [${q.priority.name}] ${q.text}');
        }
      }
    }

    sb
      ..writeln('### END REQUIREMENTS ###')
      ..writeln()
      ..writeln('### SYSTEM SPEC (relevant sections are enough) ###')
      ..writeln(micro.systemSpec.trim().isEmpty ? '(no system spec)' : micro.systemSpec.trim())
      ..writeln('### END SYSTEM SPEC ###');

    if (micro.specAmendments.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### SPEC AMENDMENTS (appended by executors, newest last) ###');
      for (final a in micro.specAmendments) {
        sb.writeln('- WP ${a.wpIndex}: ${a.text.replaceAll('\n', ' ').trim()}');
      }
      sb.writeln('### END SPEC AMENDMENTS ###');
    }

    sb
      ..writeln()
      ..writeln('### FILES DELIVERED BY THIS WP (attached in full, with their direct imports) ###');
    if (deliveredFiles.isEmpty) {
      sb.writeln('(the executor returned no files — every criterion that needs code fails)');
    } else {
      for (final f in deliveredFiles) {
        sb.writeln('- $f');
      }
    }
    sb.writeln('### END FILES ###');

    if (gateResults.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### GATE RESULT (build/analyze after apply) ###');
      for (final g in gateResults) {
        sb.writeln('- ${g.label}');
        final tail = g.tail.trim();
        if (tail.isNotEmpty) sb.writeln(tail);
      }
      sb.writeln('### END GATE RESULT ###');
    }

    final summary = executorSummary.trim();
    if (summary.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### EXECUTOR SUMMARY (a claim, not evidence) ###')
        ..writeln(summary)
        ..writeln('### END EXECUTOR SUMMARY ###');
    }

    return sb.toString();
  }

  // ---------------------------------------------------------------------
  // Validation helpers
  // ---------------------------------------------------------------------

  static final RegExp _citationRe = RegExp(r'^(.+?):(\d+)(?:\s*[-–:]\s*\d+)?$');

  /// Physical line count of an attached file (what the model saw).
  static int lineCountOf(String content) => content.isEmpty ? 0 : content.split('\n').length;

  /// Null when [citation] names a physical line of a file in [lineCounts]
  /// (path → line count), otherwise the reason it is rejected.
  static String? citationProblem(String citation, Map<String, int> lineCounts) {
    final c = citation.trim();
    if (c.isEmpty) return 'no citation';
    final m = _citationRe.firstMatch(c);
    if (m == null) return 'citation "$c" is not path:line';
    final path = v2NormRel(m.group(1)!.trim());
    final line = int.tryParse(m.group(2)!) ?? 0;
    final count = lineCounts[path];
    if (count == null) return 'cited file "$path" is not attached in full';
    if (line < 1 || line > count) return 'line $line is outside "$path" ($count lines)';
    return null;
  }

  static String _norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

  static List<String> _ids(dynamic raw) {
    final out = <String>[];
    for (final s in v2StringList(raw)) {
      final id = s.toUpperCase();
      if (!out.contains(id)) out.add(id);
    }
    return out;
  }

  static bool _mentions(String id, String text) =>
      RegExp('\\b${RegExp.escape(id)}\\b', caseSensitive: false).hasMatch(text);

  /// The verdict as a [WpVerifyResult] for [attempt]. Tolerates `passed` as
  /// 1/true/"1" and string-or-list id fields, and enforces what the model was
  /// told:
  /// - a pass without citation is downgraded to unclear; with [attachedFiles]
  ///   given, a pass whose citation is not `path:line` inside an attached file
  ///   is downgraded too;
  /// - with [contractCriteria] given, every contract criterion not judged is
  ///   added as unclear (tool note), so the WP cannot pass;
  /// - with [contractRequirementIds] given, ids without verdict count as
  ///   missing and a satisfied id needs a passing criterion naming it;
  /// - ids in both lists count as satisfied (before the link check);
  /// - `passed` is false when any criterion did not pass or a must-requirement
  ///   (see [mustRequirementIds]) is missing.
  /// Tool notes are appended to the summary and (when not passed) to the fix
  /// instructions so the fix round sees them.
  static WpVerifyResult parse(
    Map<String, dynamic> json, {
    required int attempt,
    Iterable<String> mustRequirementIds = const <String>[],
    List<String> contractCriteria = const <String>[],
    List<String> contractRequirementIds = const <String>[],
    List<ProjectFile> attachedFiles = const <ProjectFile>[],
  }) {
    final toolNotes = <String>[];
    final lineCounts = <String, int>{
      for (final f in attachedFiles) v2NormRel(f.filePath): lineCountOf(f.content),
    };

    // --- criteria -------------------------------------------------------
    final rawCriteria = json['criteria'];
    final criteria = <CriterionVerdict>[];
    if (rawCriteria is List) {
      for (final c in rawCriteria) {
        if (c is! Map) continue;
        var v = CriterionVerdict.fromJson(Map<String, dynamic>.from(c));
        if (v.criterion.isEmpty) continue;

        if (v.status == CriterionStatus.pass && v.citation.isEmpty) {
          final note = [v.note, 'pass without citation — downgraded to unclear']
              .where((s) => s.trim().isNotEmpty)
              .join(' · ');
          v = CriterionVerdict(criterion: v.criterion, status: CriterionStatus.unclear, note: note);
        } else if (v.status == CriterionStatus.pass && attachedFiles.isNotEmpty) {
          final problem = citationProblem(v.citation, lineCounts);
          if (problem != null) {
            toolNotes.add('"${v.criterion}": $problem — downgraded to unclear');
            final note = [v.note, problem].where((s) => s.trim().isNotEmpty).join(' · ');
            v = CriterionVerdict(
                criterion: v.criterion, status: CriterionStatus.unclear, citation: v.citation, note: note);
          }
        }
        criteria.add(v);
      }
    }

    if (contractCriteria.isNotEmpty) {
      final judged = criteria.map((c) => _norm(c.criterion)).toSet();
      for (final c in contractCriteria) {
        final t = c.trim();
        if (t.isEmpty || judged.contains(_norm(t))) continue;
        criteria.add(CriterionVerdict(
          criterion: t,
          status: CriterionStatus.unclear,
          note: 'not judged by the verifier — added by the tool',
        ));
        toolNotes.add('criterion not judged: "$t"');
      }
    }

    // --- requirement ids ------------------------------------------------
    var satisfied = _ids(json['satisfiedRequirementIds']);
    final missing = _ids(json['missingRequirementIds']).where((id) => !satisfied.contains(id)).toList();

    if (contractRequirementIds.isNotEmpty) {
      for (final id in _ids(contractRequirementIds)) {
        if (satisfied.contains(id) || missing.contains(id)) continue;
        missing.add(id);
        toolNotes.add('$id: no verdict from the verifier — counted as missing');
      }

      final linked = <String>[];
      for (final id in satisfied) {
        final ok = criteria.any((c) => c.passed && (_mentions(id, c.note) || _mentions(id, c.criterion)));
        if (ok) {
          linked.add(id);
        } else {
          if (!missing.contains(id)) missing.add(id);
          toolNotes.add('$id: satisfied without a passing criterion naming it — downgraded to missing');
        }
      }
      satisfied = linked;
    }

    // --- verdict --------------------------------------------------------
    final must = mustRequirementIds.map((s) => s.trim().toUpperCase()).toSet();
    final mustMissing = missing.any(must.contains);
    final allPass = criteria.isNotEmpty && criteria.every((c) => c.passed);
    final passed = v2Bool(json['passed'], false) && allPass && !mustMissing;

    var summary = (json['summary'] ?? json['rawSummary'] ?? '').toString().trim();
    var fix = (json['fixInstructions'] ?? '').toString().trim();
    if (toolNotes.isNotEmpty) {
      final block = 'Tool validation:\n${toolNotes.map((n) => '- $n').join('\n')}';
      summary = summary.isEmpty ? block : '$summary\n\n$block';
      if (!passed) fix = fix.isEmpty ? block : '$fix\n\n$block';
    }

    return WpVerifyResult(
      at: DateTime.now(),
      attempt: attempt,
      passed: passed,
      criteria: List.unmodifiable(criteria),
      satisfiedRequirementIds: satisfied,
      missingRequirementIds: missing,
      seamDeviations: v2StringList(json['seamDeviations']),
      fixInstructions: fix,
      rawSummary: summary,
    );
  }
}
