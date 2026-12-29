import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/stages/spec_craft_part.dart';
import 'package:ai_project_shaper/v2/stages/v2_preamble.dart';

const String _kMicroPlanCraftInstructions = '''
$kV2Preamble
[context]
The prompt contains the plan header (name, goal), the SYSTEM SPEC with value and money moment, the REQUIREMENTS LEDGER, the assumptions (confirmed/adjusted ones are decisions, open ones: follow the recommendation), the planned assets and the projects. Attached as context is the SURFACE MAP of the code that exists today (empty = greenfield) and, where the config allows, the manifests (pubspec.yaml, package.json) READ-ONLY. The spec and the ledger were accepted by me - they are the truth, do not redesign them here.
[/context]
[goal]
Turn spec + ledger into sequential work packages sized for an executor that sees only ITS slice: its own files in full, the surface map for everything else, the spec, the ledger and its contract. The executor never saw this plan, never saw the other packages and cannot ask. Every seam it must honour has to be spelled out in its contract.
[/goal]
[tasks]
Sizing and order:
- 3-8 files per work package, whole files, one call each. Small files: up to 8; a big screen or a service with tests: 3-4.
- Exclusive ownership: a file is in the files list of exactly one package. Files several packages touch additively (a router, a barrel, a page that wires things, a strings map) go into hubFiles, and every package that touches a hub file adds, never restructures.
- Foundation and seams first: types, DTOs, API contracts, shared strings, theme tokens before their consumers. Then the packages that reach the value moment, as early as honestly possible. Cleanup last.
- When a later package will own a file an earlier package needs, the earlier package creates the smallest placeholder that compiles - and that placeholder must match the provides signature of the package that will overwrite it. Say so in both packages.
Every package carries the v1 fields (index, title, goal, deliverable, files, hubFiles, details, manualTasks) AND a CONTRACT:
- requirementIds: the ledger ids this package satisfies. Every must-requirement appears in at least one package - a must-R nobody owns is a plan defect, check the list before you answer. Should-requirements may be deferred; then say so in the details of the last package.
- provides: the interfaces, types, endpoints, components, exports it introduces, WITH signatures (e.g. "export async function fetchSlots(from: string, to: string): Promise<SlotsResponse> in src/api/booking.ts", "class SlotRepository { Future<List<Slot>> freeSlots(DateTime from, DateTime to) } in lib/data/slot_repository.dart"). This is what later packages and the verifier hold this package to.
- consumes: what it may assume exists, naming the package that provides it ("SlotsResponse from WP 2, src/api/types.ts"). Nothing else exists for the executor - if it is not in consumes and not in the surface map, the executor must not use it.
- acceptanceCriteria: 3-8, each checkable by reading code and pointing at a place ("src/api/booking.ts maps HTTP 503 to state calendar_unavailable, not to a generic error", "BookingCard renders the inline callback form when the slots request failed"). No "works correctly", no "good UX".
- contextFiles: files the executor must see in full beyond its own and the hub files (the one consumer that shows how a type is used, the strings map it must extend). Few - the surface map covers the rest.
- dependencies: every third-party package this package's code imports that is NOT listed in the attached pubspec.yaml / package.json (they are attached read-only - read them). project = the project folder (first path segment in workspace configs), package = the exact pub.dev / npm name, scope = main|dev, reason = one clause. The tool turns missing ones into commands I run before execution - never plan an edit of a manifest, never invent a package.
details: self-contained instructions for the executor - which classes/functions/components to add or change, the data flow, naming, what to reuse from the surface map, what NOT to touch, the exact planned assets the screens use, and the reminder that every public member it creates gets a one-line doc comment. Write it as if briefing a strong colleague who has ONLY this text, the spec, the ledger, the contract and a slice of the code.
manualTasks: manual steps the package implies (parked). Do NOT repeat the asset manifest - the tool parks those itself. Do NOT put package installs here - they belong into dependencies.
changeSummary: a short markdown list: how many packages, which one reaches the value moment, which must-requirements are covered where, anything you deferred.
<important>The executor sees a slice, not the codebase - self-containment is not optional. Exclusive file ownership, hub files additive, seams in the contracts with signatures. Exact project-relative paths that fit the spec's folder layout and the write policy; in workspace configs the path starts with the project folder. Manifests are read-only for everyone: packages are declared, never edited in. Plan the change I described, not a bigger one.</important>
[/tasks]
[output]
workPackages => sequential, self-contained packages with exact file ownership, hub files, parked manual tasks and the six contract arrays (requirementIds, provides, consumes, acceptanceCriteria, contextFiles, dependencies);
changeSummary => short markdown;
[/output]
''';

/// The schema of one declared dependency (`project`, `package`, `scope`,
/// `reason`) as used by the plan-craft `dependencies` and the executor's
/// `newDependencies` arrays.
Map<String, JsonPropery> v2DependencyItemProperties() => {
      'project': StringPropery('project'),
      'package': StringPropery('package'),
      'scope': StringPropery('scope'),
      'reason': StringPropery('reason'),
    };

/// The v1 work-package item schema, plus the six contract arrays when
/// [withContract] is set. Shared by plan craft and the review reducer.
Map<String, JsonPropery> microWorkPackageItemProperties({bool withContract = false}) => {
      'index': NumberPropery('index'),
      'title': StringPropery('title'),
      'goal': StringPropery('goal'),
      'deliverable': StringPropery('deliverable'),
      'files': ArrayPropery('files', itemsType: JsonPropertyType.string),
      'hubFiles': ArrayPropery('hubFiles', itemsType: JsonPropertyType.string),
      'details': StringPropery('details'),
      'manualTasks': ArrayPropery('manualTasks', itemsType: JsonPropertyType.string),
      if (withContract) ...{
        'requirementIds': ArrayPropery('requirementIds', itemsType: JsonPropertyType.string),
        'provides': ArrayPropery('provides', itemsType: JsonPropertyType.string),
        'consumes': ArrayPropery('consumes', itemsType: JsonPropertyType.string),
        'acceptanceCriteria': ArrayPropery('acceptanceCriteria', itemsType: JsonPropertyType.string),
        'contextFiles': ArrayPropery('contextFiles', itemsType: JsonPropertyType.string),
        'dependencies': ArrayPropery(
          'dependencies',
          itemsType: JsonPropertyType.object,
          objectProperties: v2DependencyItemProperties(),
        ),
      },
    };

/// The PLANNED ASSETS block for a manifest that is not (yet) on a WorkPlan;
/// same wording as `WorkPlan.plannedAssetsBlock`. Empty when no assets.
String v2PlannedAssetsBlock(String visualStrategy, List<PlannedAsset> assets) {
  if (assets.isEmpty) return '';
  final sb = StringBuffer()
    ..writeln(
        '### PLANNED ASSETS (paths are the contract — reference them exactly; files may not exist on disk yet, code must tolerate that) ###');
  if (visualStrategy.trim().isNotEmpty) sb.writeln('Visual strategy: ${visualStrategy.trim()}');
  for (final a in assets) {
    sb.writeln(a.toPromptLine());
  }
  sb.writeln('### END PLANNED ASSETS ###');
  return sb.toString();
}

/// Output of the plan-craft stage: v1 work packages (pending, source plan)
/// plus one [WpContract] per package, keyed by the package index.
class MicroPlanDraft {
  final List<WorkPackage> workPackages;
  final Map<int, WpContract> contracts;
  final String changeSummary;

  const MicroPlanDraft({
    required this.workPackages,
    required this.contracts,
    this.changeSummary = '',
  });

  bool get isEmpty => workPackages.isEmpty;

  WpContract? contractFor(int index) => contracts[index];

  /// Every declared dependency of every contract, in WP order.
  List<WpDependency> get allDependencies {
    final keys = contracts.keys.toList()..sort();
    return [for (final k in keys) ...contracts[k]!.dependencies];
  }
}

/// Stage `plan_craft`: spec + ledger → sequential work packages with
/// contracts (incl. declared dependencies). Context mode: surface.
class MicroPlanCraftPart implements StructuredCallPart {
  const MicroPlanCraftPart();

  @override
  String get systemInstructions => _kMicroPlanCraftInstructions;

  @override
  List<JsonPropery> get properties => [
        ArrayPropery(
          'workPackages',
          itemsType: JsonPropertyType.object,
          objectProperties: microWorkPackageItemProperties(withContract: true),
        ),
        StringPropery('changeSummary'),
      ];

  @override
  String get outputName => 'micro_plan_craft';

  @override
  String get outputDescription =>
      'Sequential work packages with exact file ownership and a contract (requirement ids, provides, consumes, acceptance criteria, context files, declared dependencies) each, plus a change summary.';

  /// The plan-craft input: plan header, spec + ledger, projects, assumptions,
  /// planned assets, my note. The surface map travels as a context section.
  static String buildInput({
    required MicroPlan micro,
    required String planName,
    required String goal,
    List<PlanAssumption> assumptions = const <PlanAssumption>[],
    String visualStrategy = '',
    List<PlannedAsset> assetManifest = const <PlannedAsset>[],
    List<SpecProject> projects = const <SpecProject>[],
    String? myNote,
  }) {
    final sb = StringBuffer()
      ..writeln('### PLAN HEADER ###')
      ..writeln('Plan: ${planName.trim()}')
      ..writeln()
      ..writeln('Goal:')
      ..writeln(goal.trim().isEmpty ? '(none)' : goal.trim())
      ..writeln('### END PLAN HEADER ###')
      ..writeln()
      ..write(micro.toContextMarkdown());

    if (projects.isNotEmpty) {
      final block = SpecDraft(
        name: planName,
        valueMoment: '',
        moneyMoment: '',
        coreRisk: '',
        goal: '',
        systemSpec: '',
        projects: projects,
      ).projectsBlock();
      sb
        ..writeln()
        ..write(block);
    }

    final relevant = assumptions.where((a) => a.text.trim().isNotEmpty).toList(growable: false);
    if (relevant.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### ASSUMPTIONS (confirmed/adjusted ones are decisions, open ones: follow the recommendation) ###');
      for (final a in relevant) {
        sb.writeln(a.toPromptLine());
      }
      sb.writeln('### END ASSUMPTIONS ###');
    }

    final assets = v2PlannedAssetsBlock(visualStrategy, assetManifest);
    if (assets.isNotEmpty) {
      sb
        ..writeln()
        ..write(assets);
    }

    sb
      ..writeln()
      ..writeln('### EXISTING CODE ###')
      ..writeln(
          'The SURFACE MAP attached as context (if any) is what exists today. Existing paths verbatim, new files next to their neighbours. Empty or missing map = greenfield: the folder layout of the spec is the layout.')
      ..writeln(
          'Manifests (pubspec.yaml, package.json) are attached read-only where the config allows — dependencies not listed there must be declared per package.');

    final note = v2MyNoteBlock(myNote, title: 'MY NOTE FOR THE PLAN (highest priority — may override the text above)');
    if (note.isNotEmpty) {
      sb
        ..writeln()
        ..write(note);
    }

    return sb.toString();
  }

  /// Convenience for the service: header, assumptions, assets and projects
  /// straight from the accepted [spec].
  static String buildInputFromSpec({required MicroPlan micro, required SpecDraft spec, String? myNote}) {
    return buildInput(
      micro: micro,
      planName: spec.name,
      goal: spec.goal,
      assumptions: spec.assumptions,
      visualStrategy: spec.visualStrategy,
      assetManifest: spec.assetManifest,
      projects: spec.projects,
      myNote: myNote,
    );
  }

  /// Work packages (pending, source plan) and their contracts (incl.
  /// `dependencies`, read by `WpContract.fromJson`). Titleless items are
  /// dropped; duplicate or non-positive indexes are renumbered in list order
  /// like v1 — with the contracts following the new indexes.
  static MicroPlanDraft parse(Map<String, dynamic> json) {
    final raw = json['workPackages'];
    final pairs = <(WorkPackage, WpContract)>[];

    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final wp = WorkPackage.fromJson(map, fallbackIndex: i, source: WorkPackageSource.plan)
            .copyWith(status: WorkPackageStatus.pending);
        if (wp.title.isEmpty) continue;
        final contract = WpContract.fromJson(map, fallbackIndex: wp.index).copyWith(wpIndex: wp.index);
        pairs.add((wp, contract));
      }
    }

    final seen = <int>{};
    var broken = false;
    for (final p in pairs) {
      if (p.$1.index < 1 || !seen.add(p.$1.index)) {
        broken = true;
        break;
      }
    }

    if (broken) {
      for (var i = 0; i < pairs.length; i++) {
        final idx = i + 1;
        pairs[i] = (pairs[i].$1.copyWith(index: idx), pairs[i].$2.copyWith(wpIndex: idx));
      }
    } else {
      pairs.sort((a, b) => a.$1.index.compareTo(b.$1.index));
    }

    return MicroPlanDraft(
      workPackages: List.unmodifiable(pairs.map((p) => p.$1)),
      contracts: Map.unmodifiable(<int, WpContract>{for (final p in pairs) p.$2.wpIndex: p.$2}),
      changeSummary: (json['changeSummary'] ?? '').toString().trim(),
    );
  }
}
