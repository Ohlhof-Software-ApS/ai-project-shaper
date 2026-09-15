import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/stages/micro_plan_craft_part.dart';
import 'package:ai_project_shaper/v2/stages/v2_preamble.dart';

const String _kMicroWpExecuteInstructions = '''
$kV2Preamble
[context]
The prompt contains the plan header (name, value moment, money moment, goal), the SYSTEM SPEC, the REQUIREMENTS LEDGER (with amendments), what is already applied and what comes later, the planned assets, the ONE work package you execute now with its CONTRACT (incl. its declared dependencies), and a CONTEXT YOU HAVE block that says which files are attached in full. Everything else in the scoped projects is in the SURFACE MAP. Manifests (pubspec.yaml, package.json) are attached READ-ONLY where the config allows. On a fix round the prompt additionally contains the gate output and the verifier's findings; your previous output is on disk and attached in full.
[/context]
[goal]
Deliver every file this package needs as a complete file, production-quality, matching the conventions of the spec and the code around it - satisfying every acceptance criterion and every requirement id of the contract, and nothing more.
[/goal]
[tasks]
- Whole files only, never snippets, never "rest unchanged". Output only files you actually change or create. A file you do not output stays as it is.
- fileName is the exact project-relative path (workspace configs: starting with the project folder) inside a writable scope. Your own files (the package's files list) and the hub files are yours; hub files you extend additively. If you must touch any other file (an import fix, a missing export), do it and say so in the summary. Never a read-only scope.
- Honour the contract: every provides item with exactly the signature written there (later packages and the verifier hold you to it); every consumes item used exactly as provided, never re-implemented; every acceptance criterion visibly implemented - a button with a handler, a mapping that is called, a type that is used. What you cannot satisfy, say so in the summary with the criterion named.
- The surface map is your view of the rest of the code: import from the paths it names, use the signatures it shows, do not re-create what it lists, do not ask for those files. If something you need is neither in consumes, nor in the surface map, nor in your files: create the smallest placeholder that compiles, matching the provides signature of the package that owns it (see "Coming later"), and say so.
- Doc comments: every public class, function, type or component you create or change gets a one-line doc comment (/// Dart, /** */ TS/JS) saying what it is for and what it returns. It becomes the surface map of the next call.
- Match the conventions of the SYSTEM SPEC and the surrounding code (naming, state, styling, i18n, error handling). No TODO/PLAN/QUESTION marker comments. Do not touch files just to reformat them.
- Images: use the PLANNED ASSETS block. Reference those paths exactly, in a way that a missing file does not break the build (public folder / plain img src / asset image with an error fallback). Never a hard import of a binary, never an invented external URL. A screen needs an image the plan does not have? Reference a sensible path in the same style and add a manual task naming path, aspect ratio and a generation prompt.
- No questions mid package: decide, note the decision in the summary. Manual tasks (env vars, server, asset registration in read-only files, testing) go into manualTasks - assume they are done and continue. Packages are NOT manual tasks - they go into newDependencies.
- newDependencies: packages you import that are neither in the attached manifests nor in the contract's dependencies - same fields (project, package, scope, reason). Assume them installed; NEVER output pubspec.yaml or package.json (read-only). An undeclared package turns the gate red on the import, so declare rather than hope.
- Fix round: fix exactly what the gate output and the verify findings name, keep everything else, output every file you change as a whole file. Do not start over, do not "improve" unrelated parts. Gate errors about packages the prompt lists as BLOCKED are not yours - skip them.
- requirementsAddressed: the ledger ids you believe you satisfied in this output - the verifier checks them, so list only what is really implemented, not what is mentioned.
- specAmendments: 0-5 short sentences for interfaces or conventions you introduced or changed that later packages must know ("Added type SlotsResponse{slots[], timezone} in src/api/types.ts", "Booking errors are surfaced via BookingState.error, not thrown"). They are appended to the spec for every later call. Empty when nothing new.
- summary: markdown, short - what you delivered per file (one line each), deviations from the package or the contract, decisions made, what should compile now. Do not repeat the code.
<important>If a 'MY NOTE FOR THIS WORK PACKAGE' block is present, it is the highest-priority instruction and may override the package text. The write policy always wins over everything.</important>
[/tasks]
[output]
files => every changed or created file with exact fileName and complete code;
manualTasks => parked manual steps;
summary => short markdown;
requirementsAddressed => ledger ids really implemented in this output;
specAmendments => 0-5 sentences later packages must know;
newDependencies => packages you import that are neither in the manifests nor in the contract (project, package, scope, reason); empty when none;
[/output]
''';

/// Output of the v2 execute stage: the v1 [WpExecutionOutput] (persisted as
/// `wp_NN_output.json` as always) plus the requirement ids the executor
/// claims, the spec amendments later calls must know and the packages it
/// imported without a declaration ([newDependencies], v2.1 — the tool turns
/// them into dependency blocker tasks).
class MicroWpOutput {
  final WpExecutionOutput output;
  final List<String> requirementsAddressed;
  final List<String> specAmendments;
  final List<WpDependency> newDependencies;

  const MicroWpOutput({
    required this.output,
    this.requirementsAddressed = const <String>[],
    this.specAmendments = const <String>[],
    this.newDependencies = const <WpDependency>[],
  });

  factory MicroWpOutput.fromJson(Map<String, dynamic> json) => MicroWpOutput(
        output: WpExecutionOutput.fromJson(json),
        requirementsAddressed: v2StringList(json['requirementsAddressed'] ?? json['requirementIds'])
            .map((s) => s.toUpperCase())
            .toList(growable: false),
        specAmendments: v2StringList(json['specAmendments']),
        newDependencies: List.unmodifiable(WpDependency.parseList(json['newDependencies'])),
      );

  Map<String, dynamic> toJson() => {
        ...output.toJson(),
        'requirementsAddressed': requirementsAddressed,
        'specAmendments': specAmendments,
        'newDependencies': newDependencies.map((d) => d.toJson()).toList(growable: false),
      };

  bool get hasFiles => output.files.isNotEmpty;

  bool get hasNewDependencies => newDependencies.isNotEmpty;
}

/// Stage `wp_execute`: one work package with its contract and a slice of the
/// code → whole files. Context mode: selected.
class MicroWpExecutePart implements StructuredCallPart {
  const MicroWpExecutePart();

  @override
  String get systemInstructions => _kMicroWpExecuteInstructions;

  @override
  List<JsonPropery> get properties => [
        ArrayPropery(
          'files',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'fileName': StringPropery('fileName'),
            'code': StringPropery('code'),
          },
        ),
        ArrayPropery('manualTasks', itemsType: JsonPropertyType.string),
        StringPropery('summary'),
        ArrayPropery('requirementsAddressed', itemsType: JsonPropertyType.string),
        ArrayPropery('specAmendments', itemsType: JsonPropertyType.string),
        ArrayPropery(
          'newDependencies',
          itemsType: JsonPropertyType.object,
          objectProperties: v2DependencyItemProperties(),
        ),
      ];

  @override
  String get outputName => 'micro_work_package_execution';

  @override
  String get outputDescription =>
      'Whole files for one work package plus parked manual tasks, a summary, the requirement ids addressed, spec amendments and newly needed packages.';

  /// The execute input. [attempt] > 1 adds the fix-round sections (gate
  /// output + verify findings); [blockedPackages] (fix round only) names the
  /// packages whose gate errors belong to open blocker tasks, not to the
  /// executor; [hint] becomes the MY NOTE block.
  static String buildInput({
    required WorkPlan plan,
    required MicroPlan micro,
    required WorkPackage wp,
    required WpContract contract,
    required ContextSelection selection,
    String? gateErrors,
    WpVerifyResult? verifyFindings,
    String? hint,
    int attempt = 1,
    List<String> blockedPackages = const <String>[],
  }) {
    final sb = StringBuffer()
      ..writeln('### WORK PLAN CONTEXT ###')
      ..writeln('Plan: ${plan.name}')
      ..writeln('Value moment: ${plan.valueMoment.trim()}');

    final money = micro.moneyMoment.trim();
    if (money.isNotEmpty) sb.writeln('Money moment: $money');

    sb
      ..writeln()
      ..writeln('Goal:')
      ..writeln(plan.goal.trim())
      ..writeln();

    final relevant = plan.assumptions.where((a) => a.text.trim().isNotEmpty).toList(growable: false);
    if (relevant.isNotEmpty) {
      sb.writeln('Assumptions (confirmed/adjusted ones are decisions, open ones: follow the recommendation):');
      for (final a in relevant) {
        sb.writeln(a.toPromptLine());
      }
      sb.writeln();
    }

    final done = plan.workPackages.where((w) => w.isDone && w.index != wp.index).toList(growable: false);
    if (done.isNotEmpty) {
      sb.writeln('Already applied (their results are in the attached files and in the surface map):');
      for (final w in done) {
        sb.writeln('- WP ${w.index} ${w.title} — ${w.deliverable}');
      }
      sb.writeln();
    }

    final later = plan.workPackages.where((w) => w.index > wp.index && !w.isDone).toList(growable: false);
    if (later.isNotEmpty) {
      sb.writeln(
          'Coming later (do NOT do these now; a placeholder that compiles is fine — match the provides signature of the owner):');
      for (final w in later) {
        final c = micro.contractFor(w.index);
        final provides = c == null || c.provides.isEmpty ? '' : ' — provides: ${c.provides.join('; ')}';
        sb.writeln('- WP ${w.index} ${w.title}$provides');
      }
      sb.writeln();
    }

    sb
      ..writeln('### END WORK PLAN CONTEXT ###')
      ..writeln()
      ..write(micro.toContextMarkdown());

    final assets = plan.plannedAssetsBlock();
    if (assets.isNotEmpty) {
      sb
        ..writeln()
        ..write(assets);
    }

    sb
      ..writeln()
      ..writeln('### THE WORK PACKAGE TO EXECUTE NOW ###')
      ..write(wp.toPromptBlock(includeDetails: true, includeStatus: false))
      ..write(contract.toPromptBlock())
      ..writeln('### END WORK PACKAGE ###');

    if (contract.dependencies.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### DECLARED DEPENDENCIES (assume installed — the tool ran/runs the commands) ###');
      for (final d in contract.dependencies) {
        sb.writeln(d.toPromptLine());
      }
      sb.writeln('### END DECLARED DEPENDENCIES ###');
    }

    sb
      ..writeln()
      ..writeln('### CONTEXT YOU HAVE ###')
      ..writeln(selection.explanation.trim())
      ..writeln(
          'Files attached in full are the ones you edit (your files, the hub files, the contract context files) plus what they import. Every other scoped file is in the SURFACE MAP section — use it, do not ask for it.')
      ..writeln('### END CONTEXT YOU HAVE ###');

    if (attempt > 1) {
      sb
        ..writeln()
        ..writeln('### FIX ROUND $attempt — GATE OUTPUT ###');
      final g = (gateErrors ?? '').trim();
      sb
        ..writeln(g.isEmpty
            ? '(the gate was green or did not run — the findings below are the reason for this round)'
            : g)
        ..writeln('### END GATE OUTPUT ###');

      final blocked = blockedPackages.map((p) => p.trim()).where((p) => p.isNotEmpty).toList(growable: false);
      if (blocked.isNotEmpty) {
        sb
          ..writeln()
          ..writeln('### BLOCKED PACKAGES (open blocker tasks — not yours) ###')
          ..writeln(
              'The gate error(s) about these packages are NOT yours to fix: ${blocked.join(', ')} — they are open blocker tasks for me. Fix only the other findings.')
          ..writeln('### END BLOCKED PACKAGES ###');
      }

      sb
        ..writeln()
        ..writeln('### VERIFY FINDINGS (fix these, keep everything else) ###');

      final v = verifyFindings;
      if (v == null) {
        sb.writeln('(no verify result for this round — fix the gate output above)');
      } else {
        sb.writeln('Result: ${v.label}');
        final open = v.criteria.where((c) => !c.passed).toList(growable: false);
        if (open.isNotEmpty) {
          sb.writeln('Criteria that did not pass:');
          for (final c in open) {
            final cite = c.citation.isEmpty ? '' : ' (${c.citation})';
            final note = c.note.isEmpty ? '' : ' — ${c.note}';
            sb.writeln('- [${c.status.name}] ${c.criterion}$cite$note');
          }
        }
        if (v.missingRequirementIds.isNotEmpty) {
          sb.writeln('Missing requirement ids: ${v.missingRequirementIds.join(', ')}');
        }
        if (v.seamDeviations.isNotEmpty) {
          sb.writeln('Seam deviations:');
          for (final s in v.seamDeviations) {
            sb.writeln('- $s');
          }
        }
        if (v.fixInstructions.trim().isNotEmpty) {
          sb
            ..writeln('Fix instructions:')
            ..writeln(v.fixInstructions.trim());
        }
      }

      sb
        ..writeln(
            'Your previous output is on disk and attached in full — fix in place and output every file you change as a whole file.')
        ..writeln('### END VERIFY FINDINGS ###');
    }

    final note = v2MyNoteBlock(
      hint,
      title: 'MY NOTE FOR THIS WORK PACKAGE (highest priority — may override the package text)',
    );
    if (note.isNotEmpty) {
      sb
        ..writeln()
        ..write(note);
    }

    return sb.toString();
  }

  static MicroWpOutput parse(Map<String, dynamic> json) => MicroWpOutput.fromJson(json);
}
