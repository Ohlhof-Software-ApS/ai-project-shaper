import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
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
1. For each acceptance criterion of the contract, in order, output status pass | fail | unclear with a citation of the form path:line pointing at the line that satisfies it (or the line where it should have been) and a one-line note. A criterion without a citation cannot pass - if you cannot point at the line, it is unclear at best. Copy the criterion text as given.
2. For each requirement id of the contract decide satisfied (implemented in the attached code - the citation lives in the note of a passing criterion or in the summary) or missing. Ids are the exact ledger ids.
3. seamDeviations: every signature in the code that differs from what the contract provides or consumes (name, parameters, return type, path, field names, error code) - one line each, with path:line. These are the bugs no single executor can see.
4. passed = 1 only when every criterion passes and no must-requirement is missing. Otherwise 0.
5. fixInstructions: concrete markdown for the executor's fix round - per item: file, what to change, why (which criterion / requirement / seam). Empty when passed. Do not rewrite the code yourself.
6. summary: 2-5 lines - what is solid, what is not.
<important>"Mentioned in a comment or in the summary" is not "implemented". A button without a handler, a mapping that is never called, a type that is never used, a state that is never rendered = fail. Trust nothing you cannot cite. No taste review: I am not asking whether you would have structured it differently, only whether it does what the contract says. If the gate output shows errors, the package is not passed regardless of anything else.</important>
[/tasks]
[output]
criteria => criterion, status (pass|fail|unclear), citation (path:line), note;
satisfiedRequirementIds, missingRequirementIds => exact ledger ids;
seamDeviations => one line each with path:line;
passed => 1 or 0;
fixInstructions => markdown for the fix round, empty when passed;
summary => 2-5 lines;
[/output]
''';

/// Stage `wp_verify`: a fresh call checks the applied files against the
/// contract. Context mode: selected (delivered files + direct imports).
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
      ..writeln('### REQUIREMENTS THIS WP CLAIMS (from the ledger — decide satisfied or missing for each id) ###');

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

  static List<String> _ids(dynamic raw) {
    final out = <String>[];
    for (final s in v2StringList(raw)) {
      final id = s.toUpperCase();
      if (!out.contains(id)) out.add(id);
    }
    return out;
  }

  /// The verdict as a [WpVerifyResult] for [attempt]. Tolerates `passed` as
  /// 1/true/"1" and string-or-list id fields. Enforces the rules the model is
  /// told: a pass without citation is downgraded to unclear, ids in both
  /// lists count as satisfied, and `passed` is false when any criterion did
  /// not pass or a must-requirement (see [mustRequirementIds]) is missing.
  static WpVerifyResult parse(
    Map<String, dynamic> json, {
    required int attempt,
    Iterable<String> mustRequirementIds = const <String>[],
  }) {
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
        }
        criteria.add(v);
      }
    }

    final satisfied = _ids(json['satisfiedRequirementIds']);
    final missing = _ids(json['missingRequirementIds']).where((id) => !satisfied.contains(id)).toList(growable: false);

    final must = mustRequirementIds.map((s) => s.trim().toUpperCase()).toSet();
    final mustMissing = missing.any(must.contains);
    final allPass = criteria.every((c) => c.passed);
    final passed = v2Bool(json['passed'], false) && allPass && !mustMissing;

    return WpVerifyResult(
      at: DateTime.now(),
      attempt: attempt,
      passed: passed,
      criteria: List.unmodifiable(criteria),
      satisfiedRequirementIds: satisfied,
      missingRequirementIds: missing,
      seamDeviations: v2StringList(json['seamDeviations']),
      fixInstructions: (json['fixInstructions'] ?? '').toString().trim(),
      rawSummary: (json['summary'] ?? json['rawSummary'] ?? '').toString().trim(),
    );
  }
}
