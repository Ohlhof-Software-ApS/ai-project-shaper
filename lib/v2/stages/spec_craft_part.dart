import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/stages/v2_preamble.dart';

const String _kSpecCraftInstructions = '''
$kV2Preamble
[context]
I described what I want to build - either in the attached conversation history (then the latest turns are the most authoritative, earlier turns are how we got there) or only in the current prompt. Attached as context is the SURFACE MAP of what exists today in the scoped projects; it may be empty or missing - then this is a greenfield build.
[/context]
[goal]
Produce the big picture BEFORE any code exists: the system spec and the requirements ledger every later call will work against. Later calls are small and see only a slice of the code - what you do not write down here nobody will know later. This is the one call in the whole flow that thinks about the whole system; do it like the planning partner you have been in our discussions: sort, challenge, then commit. If the concept has a hole, do not paper over it - make it an assumption I have to answer.
[/goal]
[tasks]
Part 1) NAME - a short plan name (3-6 words).

Part 2) VALUE MOMENT - the ONE observable outcome that proves the build works for me: something I can click, see, run or read. One concrete sentence.

Part 3) MONEY MOMENT - the one thing that makes the client pay or the visitor convert (the CTA that converts, the report the customer buys, the workflow that saves the hours). If it is not obvious from my intent, derive it and say so in an assumption. The system spec and the requirements are built around it; a build that is technically right but misses the money moment is the wrong build.

Part 4) CORE RISK - the one question that, answered badly, kills or reshapes this plan. It becomes assumption a1.

Part 5) GOAL (markdown) - what we build and why; the why is what stops an executor from doing something technically right but pointless. Include a short "Not in this round" list.

Part 6) SYSTEM SPEC (markdown) with EXACTLY these headings, in this order:
## Projects & modules - one block per project/repo: purpose, the folder layout to use (real paths the executors will create files in), the modules inside and what each owns.
## Data model - entities, fields with types, relations, where each lives (DB table, DTO, client model).
## Seams & interfaces - every API endpoint, DTO, event or shared type between projects or modules, with method, path, field names and types, and the error codes and states each side must handle (e.g. "GET /slots -> 503 calendar_unavailable -> the UI shows the callback form inline"). The seams are where micro flows break, because no single executor sees both sides - write them so that either side can be built from this text alone.
## Conventions - naming, state management, styling, i18n, error handling, logging, testing - the things an executor would otherwise decide differently in every file.
## Tech stack & commands - stack per project, package manager, the build/analyze command that must be green after every work package, how to run it locally.

Part 7) REQUIREMENTS - the ledger, ids R1..Rn (8-40). Each requirement is atomic and checkable by READING CODE: "clicking Buchen posts to /booking and shows the confirmation state", "the API returns 503 calendar_unavailable when freeBusy fails", "the hero image is public/images/hero.png with an alt text in both languages". priority must|should (must = without it the value or the money moment does not happen). source intent|conversation|derived (derived = you concluded it, e.g. from a seam). Every seam in the spec appears as at least one requirement - one per side where both sides matter.

Part 8) ASSUMPTIONS - everything you had to decide without me becomes a numbered assumption (a1, a2, ...) with your recommendation; a1 = the core risk. 3-12, sharp. I usually answer "yes to all" or "yes except a3: ...". Do not ask what you can read from the surface map - read it.

Part 9) VISUALS - decide the visual layer explicitly in visualStrategy (markdown, short): the register (editorial photo, flat illustration, candid field photo, product render, ...), which screens carry a hero image, which entities get an image each, what stays icon-only, where REAL photographs beat generated ones (me, my office, the team, real premises - say so). Then list every image in assetManifest, one entry each: path (project-relative, fits the stack: public/images/... for Vite/Astro, assets/images/... for Flutter; generated images are .png), aspectRatio (1:1, 16:9, 9:16, 4:3, 3:4, 3:2, 2:3, 4:5, 5:4 or 21:9), purpose, source (generate | photo | existing | icon), prompt (generate: a DETAILED prompt with a style block shared across the set, no text in image; photo: what the shot shows; empty for existing/icon), note (optional). Lean: default-screen coverage first, typically 3-12 entries. Never invent external image URLs. No user interface, or my note says no images? visualStrategy = 'none' and the manifest stays empty.

Part 10) PROJECTS - the projects/repos this build touches: folder (the project folder name as it appears in the scopes / surface map paths), kind (vite-react-ts, astro, flutter-app, dart-shelf-api, node-api, ...), role (what it is in the system).
<important>No work packages here - that is the next stage. Requirements must be observable ("clicking X shows Y", "endpoint returns 503 calendar_unavailable"), never vague ("good UX", "clean code"). Every seam appears as at least one requirement. Do not re-open decisions the conversation closed unless the code contradicts them.</important>
[/tasks]
[output]
name => 3-6 words;
valueMoment => one concrete sentence;
moneyMoment => one concrete sentence;
coreRisk => the one project-killing question;
goal => markdown incl. "Not in this round";
systemSpec => markdown with the five fixed headings;
requirements => R1..Rn with text, priority, source;
assumptions => a1.. with recommendation, a1 = core risk;
visualStrategy => markdown or 'none';
assetManifest => every image (path, aspectRatio, purpose, source, prompt, note);
projects => folder, kind, role per project;
[/output]
''';

/// One project/repo the build touches, as named by spec craft. [folder] is
/// the project folder name as it appears in the scopes / surface map paths.
class SpecProject {
  final String folder;
  final String kind;
  final String role;

  const SpecProject({required this.folder, this.kind = '', this.role = ''});

  factory SpecProject.fromJson(Map<String, dynamic> json) => SpecProject(
        folder: v2NormRel(v2Str(json['folder'] ?? json['name'] ?? json['project'])),
        kind: v2Str(json['kind'] ?? json['stack']),
        role: v2Str(json['role'] ?? json['purpose']),
      );

  Map<String, dynamic> toJson() => {'folder': folder, 'kind': kind, 'role': role};

  /// `- folder (kind): role`
  String toPromptLine() {
    final sb = StringBuffer('- $folder');
    if (kind.isNotEmpty) sb.write(' ($kind)');
    if (role.isNotEmpty) sb.write(': $role');
    return sb.toString();
  }
}

/// The big picture as spec craft drafts it: everything a v1 [PlanDraft] has
/// except work packages, plus system spec, money moment, requirements and
/// projects. Spec + requirements go into the MicroPlan sidecar
/// (`withSpecAndRequirements`), the rest into the v1 WorkPlan via
/// [toPlanDraft].
class SpecDraft {
  final String name;
  final String valueMoment;
  final String moneyMoment;
  final String coreRisk;
  final String goal;
  final String systemSpec;
  final List<Requirement> requirements;
  final List<PlanAssumption> assumptions;
  final String visualStrategy;
  final List<PlannedAsset> assetManifest;
  final List<SpecProject> projects;

  const SpecDraft({
    required this.name,
    required this.valueMoment,
    required this.moneyMoment,
    required this.coreRisk,
    required this.goal,
    required this.systemSpec,
    this.requirements = const <Requirement>[],
    this.assumptions = const <PlanAssumption>[],
    this.visualStrategy = '',
    this.assetManifest = const <PlannedAsset>[],
    this.projects = const <SpecProject>[],
  });

  factory SpecDraft.fromJson(Map<String, dynamic> json) => SpecDraft(
        name: v2Str(json['name']),
        valueMoment: v2Str(json['valueMoment']),
        moneyMoment: v2Str(json['moneyMoment']),
        coreRisk: v2Str(json['coreRisk']),
        goal: (json['goal'] ?? '').toString().trim(),
        systemSpec: (json['systemSpec'] ?? json['spec'] ?? '').toString().trim(),
        requirements: parseRequirements(json['requirements']),
        assumptions: parseAssumptions(json['assumptions']),
        visualStrategy: (json['visualStrategy'] ?? '').toString().trim(),
        assetManifest: PlanDraft.parseAssets(json['assetManifest']),
        projects: parseProjects(json['projects']),
      );

  /// Requirements with a text; ids normalised, `R{n}` fallback for missing ids.
  static List<Requirement> parseRequirements(dynamic raw) {
    if (raw is! List) return const <Requirement>[];
    final out = <Requirement>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final q = Requirement.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i);
      if (q.text.isEmpty) continue;
      out.add(q);
    }
    return out;
  }

  /// Assumptions with a text; `a{n}` fallback for missing ids (v1 rule).
  static List<PlanAssumption> parseAssumptions(dynamic raw) {
    if (raw is! List) return const <PlanAssumption>[];
    final out = <PlanAssumption>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final a = PlanAssumption.fromJson(Map<String, dynamic>.from(item), fallbackIndex: i);
      if (a.text.isEmpty) continue;
      out.add(a);
    }
    return out;
  }

  /// Projects with a folder, deduped by folder.
  static List<SpecProject> parseProjects(dynamic raw) {
    if (raw is! List) return const <SpecProject>[];
    final out = <SpecProject>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final p = SpecProject.fromJson(Map<String, dynamic>.from(item));
      if (p.folder.isEmpty || !seen.add(p.folder.toLowerCase())) continue;
      out.add(p);
    }
    return out;
  }

  int get mustCount => requirements.where((q) => q.isMust).length;

  bool get hasVisualLayer {
    final v = visualStrategy.trim().toLowerCase();
    return assetManifest.isNotEmpty || (v.isNotEmpty && v != 'none' && v != '(none)');
  }

  /// The v1 plan draft: same name/goal/value moment/core risk/assumptions/
  /// visuals, work packages from the plan-craft stage.
  PlanDraft toPlanDraft({List<WorkPackage> workPackages = const <WorkPackage>[], String changeSummary = ''}) {
    return PlanDraft(
      name: name,
      goal: goal,
      valueMoment: valueMoment,
      coreRisk: coreRisk,
      assumptions: assumptions,
      workPackages: workPackages,
      changeSummary: changeSummary,
      visualStrategy: visualStrategy,
      assetManifest: assetManifest,
    );
  }

  /// The `### PROJECTS ###` block for the plan-craft and review inputs;
  /// empty when no projects were named.
  String projectsBlock() {
    if (projects.isEmpty) return '';
    final sb = StringBuffer()..writeln('### PROJECTS THE BUILD TOUCHES (folder = first path segment in workspace configs) ###');
    for (final p in projects) {
      sb.writeln(p.toPromptLine());
    }
    sb.writeln('### END PROJECTS ###');
    return sb.toString();
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'valueMoment': valueMoment,
        'moneyMoment': moneyMoment,
        'coreRisk': coreRisk,
        'goal': goal,
        'systemSpec': systemSpec,
        'requirements': requirements.map((q) => q.toJson()).toList(growable: false),
        'assumptions': assumptions.map((a) => a.toJson()).toList(growable: false),
        'visualStrategy': visualStrategy,
        'assetManifest': assetManifest.map((a) => a.toJson()).toList(growable: false),
        'projects': projects.map((p) => p.toJson()).toList(growable: false),
      };
}

/// Stage `spec_craft`: intent (+ conversation, + surface map of what exists)
/// → the big picture before any code exists. Context mode: surface.
class SpecCraftPart implements StructuredCallPart {
  const SpecCraftPart();

  @override
  String get systemInstructions => _kSpecCraftInstructions;

  @override
  List<JsonPropery> get properties => [
        StringPropery('name'),
        StringPropery('valueMoment'),
        StringPropery('moneyMoment'),
        StringPropery('coreRisk'),
        StringPropery('goal'),
        StringPropery('systemSpec'),
        ArrayPropery(
          'requirements',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'id': StringPropery('id'),
            'text': StringPropery('text'),
            'priority': StringPropery('priority'),
            'source': StringPropery('source'),
          },
        ),
        ArrayPropery(
          'assumptions',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'id': StringPropery('id'),
            'text': StringPropery('text'),
            'recommendation': StringPropery('recommendation'),
          },
        ),
        StringPropery('visualStrategy'),
        ArrayPropery(
          'assetManifest',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'path': StringPropery('path'),
            'aspectRatio': StringPropery('aspectRatio'),
            'purpose': StringPropery('purpose'),
            'source': StringPropery('source'),
            'prompt': StringPropery('prompt'),
            'note': StringPropery('note'),
          },
        ),
        ArrayPropery(
          'projects',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'folder': StringPropery('folder'),
            'kind': StringPropery('kind'),
            'role': StringPropery('role'),
          },
        ),
      ];

  @override
  String get outputName => 'micro_spec_craft';

  @override
  String get outputDescription =>
      'The big picture before any code: name, value and money moment, core risk, goal, system spec, requirements ledger, assumptions, visual strategy, asset manifest and projects.';

  /// Mirrors the v1 craft input; the surface map travels as a context section.
  static String buildInput({required String intent, required bool hasConversation, String? myNote}) {
    final sb = StringBuffer()
      ..writeln('### WHAT I WANT TO BUILD / CHANGE (my intent) ###')
      ..writeln(intent.trim())
      ..writeln('### END ###');

    if (hasConversation) {
      sb
        ..writeln()
        ..writeln('### NOTE ###')
        ..writeln(
            'The attached conversation history is the discussion that led to this build. The latest turns are the most authoritative; earlier turns show how we got there and which options were discarded. Do not re-open discarded options unless the code contradicts the decision.');
    }

    sb
      ..writeln()
      ..writeln('### EXISTING CODE ###')
      ..writeln(
          'The SURFACE MAP attached as context (if any) is what exists today in the scoped projects: paths, imports, signatures, doc comments. No surface map or an empty one = greenfield. Plan the folder layout so that new files fit next to what exists and reuse what the map shows instead of re-inventing it.');

    final note = v2MyNoteBlock(myNote, title: 'MY NOTE FOR THE SPEC (highest priority — may override the intent text)');
    if (note.isNotEmpty) {
      sb
        ..writeln()
        ..write(note);
    }

    return sb.toString();
  }

  static SpecDraft parse(Map<String, dynamic> json) => SpecDraft.fromJson(json);
}
