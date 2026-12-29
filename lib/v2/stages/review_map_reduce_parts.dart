import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/stages/micro_plan_craft_part.dart';
import 'package:ai_project_shaper/v2/stages/v2_preamble.dart';

const String _kReviewMapInstructions = '''
$kV2Preamble
[context]
The plan is executed. You review ONE project of the system: every file of that project is attached in full; the other projects appear only in the SURFACE MAP. The prompt names the project (folder, role), contains the SYSTEM SPEC, the REQUIREMENTS LEDGER with the tool's current statuses and citations, the plan overview and my focus.
[/context]
[goal]
Tell me whether THIS project does what the spec and the ledger say - with file paths and names, not impressions - and write down every assumption you make about the other projects, so the reducer can check the seams.
[/goal]
[tasks]
Check, in this order:
1. My focus, explicitly.
2. The value and the money moment as far as they live in this project: trace them through the code, do not assume.
3. Every requirement the ledger assigns to this project (by the packages that own files here, and everything the spec places here): satisfied (with citation path:line), missing, or unclear (lives elsewhere / cannot tell from this project). The ledger statuses are the tool's bookkeeping - verify, do not copy.
4. Seams: every place this project talks to another project or module (HTTP calls, DTOs, events, imports from the surface map). For each, write one line into assumptionsAboutOtherModules in the form "I assume <the other side> <does X>" ("I assume the API returns endTime as an ISO string", "I assume POST /booking answers 409 slot_unavailable"). Be complete - this list is what makes the review coherent across projects.
5. Consistency inside the project: dangling imports, calls to members the surface map does not show, duplicated helpers, obvious compile breakers, images referencing paths outside the planned assets.
Severity: blocker (breaks the value moment, the build or a must-requirement), major (a promised piece is missing or wrong, I would notice), minor (cosmetic). path: the file the finding is about.
<important>No taste review. If it is not in the spec, the ledger or my focus, it is not a finding. Cite paths and names. Do not judge the other projects - assume, and write the assumption down.</important>
[/tasks]
[output]
findings => severity (blocker|major|minor), text, path;
requirementVerdicts => id, status (satisfied|missing|unclear), citation;
assumptionsAboutOtherModules => one sentence each;
summary => short markdown;
[/output]
''';

const String _kReviewReduceInstructions = '''
$kV2Preamble
[context]
Every project of the system was reviewed by a mapper that saw only its own project in full. The prompt contains all mapper outputs (findings, requirement verdicts, assumptions about the other modules), the SYSTEM SPEC and the REQUIREMENTS LEDGER, the plan overview, the final gate results and my focus. No code is attached - your job is the picture the mappers could not see.
[/context]
[goal]
The verdict on the whole system: do the projects fit together at the seams, is every must-requirement satisfied somewhere, is the value moment reachable - and the follow-up work packages for the real gaps.
[/goal]
[tasks]
1. Gates first: a red final gate means the plan is not passed, whatever else checks out.
2. Seams: cross-check the assumption lists against each other and against the spec's "Seams & interfaces". An assumption one mapper makes that the other project's findings or verdicts contradict, or that the spec defines differently, is a seam conflict - list it in seamConflicts, one line each, naming both sides. An assumption nobody can confirm is a seam risk (verdict, not conflict).
3. Ledger coverage: for every must-requirement, is there a satisfied verdict with a citation from at least one mapper? Missing or only-unclear must-requirements are findings.
4. Value moment: reachable end to end across the projects given the verdicts and the seams? Trace it.
5. Findings: merge the mappers' blockers and majors, drop duplicates, keep the paths. Minors go into the verdict only.
6. My focus, explicitly answered.
verdict (markdown): findings by severity, seam conflicts, ledger coverage (must-requirements missing/unclear), my focus answered, what is fine.
passed = 1 only when the value moment is reachable, all final gates are green, no seam conflict is open and no must-requirement is missing.
followUpWorkPackages: only for blockers and majors, written like plan packages (self-contained details, exact paths, hub files, manual tasks) plus requirementIds. Title prefixed with [blocker] or [major]. An empty list is a fine answer.
manualTasksToVerify: manual steps I must have done for this to work (env vars, assets, migrations) - so I check them before I blame the code.
<important>You judge from the mappers' evidence, not from impressions: a claim without a citation is not satisfied. No taste review. Minors never become follow-up packages.</important>
[/tasks]
[output]
verdict => markdown;
passed => 1 or 0;
seamConflicts => one line each, both sides named;
followUpWorkPackages => blockers/majors only, plan-package shape + requirementIds;
manualTasksToVerify => manual steps to check;
[/output]
''';

enum ReviewSeverity { blocker, major, minor }

enum VerdictStatus { satisfied, missing, unclear }

/// One finding of a review mapper.
class ReviewFinding {
  final ReviewSeverity severity;
  final String text;
  final String path;

  const ReviewFinding({required this.severity, required this.text, this.path = ''});

  factory ReviewFinding.fromJson(Map<String, dynamic> json) => ReviewFinding(
        severity: v2EnumByName(ReviewSeverity.values, json['severity'], ReviewSeverity.minor),
        text: v2Str(json['text'] ?? json['finding']),
        path: v2NormRel(v2Str(json['path'] ?? json['file'])),
      );

  Map<String, dynamic> toJson() => {'severity': severity.name, 'text': text, 'path': path};

  bool get isFollowUpWorthy => severity != ReviewSeverity.minor;

  /// `- [blocker] text (path)`
  String toPromptLine() => '- [${severity.name}] $text${path.isEmpty ? '' : ' ($path)'}';
}

/// A mapper's verdict on one requirement id.
class RequirementVerdict {
  final String id;
  final VerdictStatus status;
  final String citation;

  const RequirementVerdict({required this.id, required this.status, this.citation = ''});

  factory RequirementVerdict.fromJson(Map<String, dynamic> json) => RequirementVerdict(
        id: v2Str(json['id'] ?? json['requirementId']).toUpperCase(),
        status: v2EnumByName(VerdictStatus.values, json['status'], VerdictStatus.unclear),
        citation: v2Str(json['citation']),
      );

  Map<String, dynamic> toJson() => {'id': id, 'status': status.name, 'citation': citation};

  /// `- R1: satisfied (path:line)`
  String toPromptLine() => '- $id: ${status.name}${citation.isEmpty ? '' : ' ($citation)'}';
}

/// Output of one review mapper (one project).
class ReviewMapOutput {
  final String projectFolder;
  final List<ReviewFinding> findings;
  final List<RequirementVerdict> requirementVerdicts;
  final List<String> assumptionsAboutOtherModules;
  final String summary;

  const ReviewMapOutput({
    this.projectFolder = '',
    this.findings = const <ReviewFinding>[],
    this.requirementVerdicts = const <RequirementVerdict>[],
    this.assumptionsAboutOtherModules = const <String>[],
    this.summary = '',
  });

  factory ReviewMapOutput.fromJson(Map<String, dynamic> json, {String projectFolder = ''}) {
    final rawF = json['findings'];
    final findings = <ReviewFinding>[];
    if (rawF is List) {
      for (final f in rawF) {
        if (f is! Map) continue;
        final r = ReviewFinding.fromJson(Map<String, dynamic>.from(f));
        if (r.text.isEmpty) continue;
        findings.add(r);
      }
    }

    final rawV = json['requirementVerdicts'];
    final verdicts = <RequirementVerdict>[];
    if (rawV is List) {
      for (final v in rawV) {
        if (v is! Map) continue;
        final r = RequirementVerdict.fromJson(Map<String, dynamic>.from(v));
        if (r.id.isEmpty) continue;
        verdicts.add(r);
      }
    }

    return ReviewMapOutput(
      projectFolder: projectFolder.trim().isEmpty ? v2Str(json['projectFolder']) : projectFolder.trim(),
      findings: List.unmodifiable(findings),
      requirementVerdicts: List.unmodifiable(verdicts),
      assumptionsAboutOtherModules: v2StringList(json['assumptionsAboutOtherModules'] ?? json['assumptions']),
      summary: (json['summary'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'projectFolder': projectFolder,
        'findings': findings.map((f) => f.toJson()).toList(growable: false),
        'requirementVerdicts': requirementVerdicts.map((v) => v.toJson()).toList(growable: false),
        'assumptionsAboutOtherModules': assumptionsAboutOtherModules,
        'summary': summary,
      };

  int get blockerCount => findings.where((f) => f.severity == ReviewSeverity.blocker).length;
  int get majorCount => findings.where((f) => f.severity == ReviewSeverity.major).length;

  /// The block the reducer sees for this project.
  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('## Project: ${projectFolder.isEmpty ? '(unnamed)' : projectFolder}')
      ..writeln('Summary: ${summary.isEmpty ? '(none)' : summary}')
      ..writeln('Findings:');
    if (findings.isEmpty) {
      sb.writeln('- (none)');
    } else {
      for (final f in findings) {
        sb.writeln(f.toPromptLine());
      }
    }
    sb.writeln('Requirement verdicts:');
    if (requirementVerdicts.isEmpty) {
      sb.writeln('- (none)');
    } else {
      for (final v in requirementVerdicts) {
        sb.writeln(v.toPromptLine());
      }
    }
    sb.writeln('Assumptions about other modules:');
    if (assumptionsAboutOtherModules.isEmpty) {
      sb.writeln('- (none)');
    } else {
      for (final a in assumptionsAboutOtherModules) {
        sb.writeln('- $a');
      }
    }
    return sb.toString();
  }
}

/// Stage `review_map`: one call per owner project with that project's files
/// in full. Context mode: full per project (service uses
/// `ContextSelector.forProject`).
class ReviewMapPart implements StructuredCallPart {
  const ReviewMapPart();

  static const String defaultFocus =
      'No specific focus given. Check the value moment, every requirement placed in this project and every seam.';

  @override
  String get systemInstructions => _kReviewMapInstructions;

  @override
  List<JsonPropery> get properties => [
        ArrayPropery(
          'findings',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'severity': StringPropery('severity'),
            'text': StringPropery('text'),
            'path': StringPropery('path'),
          },
        ),
        ArrayPropery(
          'requirementVerdicts',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'id': StringPropery('id'),
            'status': StringPropery('status'),
            'citation': StringPropery('citation'),
          },
        ),
        ArrayPropery('assumptionsAboutOtherModules', itemsType: JsonPropertyType.string),
        StringPropery('summary'),
      ];

  @override
  String get outputName => 'micro_review_map';

  @override
  String get outputDescription =>
      'Review of one project: findings by severity, requirement verdicts with citations, assumptions about the other modules, summary.';

  /// The mapper input; the project's files travel as project files, the
  /// surface map of the rest as a context section.
  static String buildInput({
    required WorkPlan plan,
    required MicroPlan micro,
    required String projectFolder,
    String projectRole = '',
    String focus = '',
  }) {
    final folder = projectFolder.trim().isEmpty ? '(the whole scoped code)' : projectFolder.trim();
    final sb = StringBuffer()
      ..writeln('### REVIEW MAP — project $folder${projectRole.trim().isEmpty ? '' : ' (${projectRole.trim()})'} ###')
      ..writeln(
          'You review ONLY this project. Every file of it is attached in full; other projects appear only in the SURFACE MAP.')
      ..writeln('### END ###')
      ..writeln()
      ..writeln('### MY FOCUS FOR THIS REVIEW (highest priority; may contain a build/analyze/test report) ###')
      ..writeln(focus.trim().isEmpty ? defaultFocus : focus.trim())
      ..writeln('### END ###')
      ..writeln()
      ..write(micro.toContextMarkdown())
      ..writeln()
      ..writeln('### THE WORK PLAN AS EXECUTED (overview) ###')
      ..write(plan.toContextMarkdown(includeDetails: false))
      ..writeln('### END WORK PLAN ###');
    return sb.toString();
  }

  static ReviewMapOutput parse(Map<String, dynamic> json, {String projectFolder = ''}) =>
      ReviewMapOutput.fromJson(json, projectFolder: projectFolder);
}

/// Output of the review reducer: the v1 [PlanReviewOutput] (verdict, passed,
/// follow-ups, manual tasks to verify), the seam conflicts, and one contract
/// per follow-up (aligned by position with `output.followUpWorkPackages`,
/// carrying the requirement ids).
class ReviewReduceOutput {
  final PlanReviewOutput output;
  final List<String> seamConflicts;
  final List<WpContract> followUpContracts;

  const ReviewReduceOutput({
    required this.output,
    this.seamConflicts = const <String>[],
    this.followUpContracts = const <WpContract>[],
  });

  bool get passed => output.passed;

  factory ReviewReduceOutput.fromJson(Map<String, dynamic> json) {
    final output = PlanReviewOutput.fromJson(json);

    final raw = json['followUpWorkPackages'];
    final contracts = <WpContract>[];
    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        if (v2Str(map['title']).isEmpty) continue;
        contracts.add(WpContract.fromJson(map, fallbackIndex: i + 1));
      }
    }

    return ReviewReduceOutput(
      output: output,
      seamConflicts: v2StringList(json['seamConflicts']),
      followUpContracts: List.unmodifiable(contracts),
    );
  }

  Map<String, dynamic> toJson() => {
        ...output.toJson(),
        'seamConflicts': seamConflicts,
        'followUpContracts': followUpContracts.map((c) => c.toJson()).toList(growable: false),
      };
}

/// Stage `review_reduce`: all mapper outputs, no code → verdict, seam
/// conflicts, follow-up packages. Context mode: none.
class ReviewReducePart implements StructuredCallPart {
  const ReviewReducePart();

  static const String defaultFocus =
      'No specific focus given. Check the value moment end to end, every must-requirement and every seam between the projects.';

  @override
  String get systemInstructions => _kReviewReduceInstructions;

  @override
  List<JsonPropery> get properties => [
        StringPropery('verdict'),
        NumberPropery('passed', minimum: 0, maximum: 1),
        ArrayPropery('seamConflicts', itemsType: JsonPropertyType.string),
        ArrayPropery(
          'followUpWorkPackages',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            ...microWorkPackageItemProperties(),
            'requirementIds': ArrayPropery('requirementIds', itemsType: JsonPropertyType.string),
          },
        ),
        ArrayPropery('manualTasksToVerify', itemsType: JsonPropertyType.string),
      ];

  @override
  String get outputName => 'micro_review_reduce';

  @override
  String get outputDescription =>
      'System-wide review verdict from the per-project mapper outputs: seam conflicts, passed flag, follow-up work packages with requirement ids, manual tasks to verify.';

  /// The reducer input: focus, final gates, mapper outputs as markdown
  /// blocks, spec + ledger, plan overview. No code.
  static String buildInput({
    required WorkPlan plan,
    required MicroPlan micro,
    required List<ReviewMapOutput> mapOutputs,
    List<GateResult> finalGates = const <GateResult>[],
    String focus = '',
  }) {
    final sb = StringBuffer()
      ..writeln('### REVIEW REDUCE — ${plan.name} ###')
      ..writeln('${mapOutputs.length} mapper output(s) follow; no code is attached — judge from their evidence.')
      ..writeln('### END ###')
      ..writeln()
      ..writeln('### MY FOCUS FOR THIS REVIEW (highest priority; may contain a build/analyze/test report) ###')
      ..writeln(focus.trim().isEmpty ? defaultFocus : focus.trim())
      ..writeln('### END ###')
      ..writeln()
      ..writeln('### FINAL GATE RESULTS ###');

    if (finalGates.isEmpty) {
      sb.writeln('(no gate configured or run — do not count that as green)');
    } else {
      for (final g in finalGates) {
        sb.writeln('- ${g.projectRoot.isEmpty ? '' : '${g.projectRoot}: '}${g.label}');
        final tail = g.tail.trim();
        if (!g.ok && tail.isNotEmpty) sb.writeln(tail);
      }
    }

    sb
      ..writeln('### END FINAL GATE RESULTS ###')
      ..writeln()
      ..writeln('### MAPPER OUTPUTS (one per project) ###');
    if (mapOutputs.isEmpty) {
      sb.writeln('(no mapper output — the review cannot pass)');
    } else {
      for (final m in mapOutputs) {
        sb
          ..write(m.toMarkdown())
          ..writeln();
      }
    }

    sb
      ..writeln('### END MAPPER OUTPUTS ###')
      ..writeln()
      ..write(micro.toContextMarkdown())
      ..writeln()
      ..writeln('### THE WORK PLAN AS EXECUTED (overview) ###')
      ..write(plan.toContextMarkdown(includeDetails: false))
      ..writeln('### END WORK PLAN ###');

    return sb.toString();
  }

  static ReviewReduceOutput parse(Map<String, dynamic> json) => ReviewReduceOutput.fromJson(json);
}
