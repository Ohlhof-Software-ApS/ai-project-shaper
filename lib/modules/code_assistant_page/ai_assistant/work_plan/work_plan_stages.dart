import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';

/// Shaper 2.0: the four build stages as structured-call parts.
///
/// One class per stage = instructions + output schema + prompt-input builder +
/// parser. Providers are dumb executors (see AiDataSource.executeStructured).
/// The scope/write-policy context section is NOT built here — the service
/// attaches ScopePolicyContext.buildSection(snapshot) as a context section.
///
/// House style (same as the API payload parts): [section] ... [/section]
/// blocks, <important> tags for the hard rules. Wording is the tool owner's
/// voice — keep it when editing.

const String _kToolPreamble = '''
[how_my_tool_works]
I (Frank, 36, senior software developer and entrepreneur, German, living in Denmark) use a local tool to build and update my own software projects together with you. The tool works in stages and every stage is ONE call to you with a structured JSON answer. Between the calls you have no memory - the tool carries the state (a work plan JSON, the code files, my notes) from call to call. That is why everything you write for a later stage has to be self-contained: the you that executes a work package later only sees the plan goal, the assumptions, the planned assets, that one work package text and a fresh snapshot of the scoped code files. Not this conversation.

Attached code files are the current truth of the project(s). The file paths in the attachments are exactly the paths I expect back. Whenever code output is expected there is a section 'SELECTED WORKFLOW SCOPES AND WRITE POLICY' - it lists which scopes are writable and which are read-only context. Never plan or output changes inside read-only scopes.

The tool writes your files into the project (one click from me, or automatically in auto-run) and I revert via git if something is off, so be bold with whole-file replacements but exact with paths. The tool writes TEXT files only. Images are planned in the plan's asset manifest (path, aspect ratio, source, prompt) and produced by me: generated with my own image tools from your prompts, or real photographs I take, or existing files - the tool shows me an Assets tab with exists/missing per path and a one-click generate for every prompt. So code may reference planned asset paths as if the files existed, as long as a missing file does not break the build.

Manual tasks (add an env variable on the server, update a firewall rule, download a logo, run pub get / npm install, test something) are never done mid work package: you assume they are done, continue, and list them so I do all of them after the last work package and before I test.

<important>My notes are the highest-priority input in every stage: a 'MY NOTE' block in the prompt may override the plan text, a work package text and any rule below - except the write policy, which always wins.</important>
[/how_my_tool_works]
''';

const String _kPlanCraftInstructions = '''
$_kToolPreamble
[context]
I discussed an idea, a change or a feature - either in the attached conversation history (then the latest turns are the most authoritative, earlier turns are how we got there) or only in the current prompt. The attached code is what exists today.
[/context]
[goal]
Turn it into a work plan that you can execute work package by work package in later calls: packages that fit one call each, an order that reaches the value moment as early as honestly possible, a visual layer decided up front, and every decision I have not made yet visible as an assumption before anything is built. Think like the planning partner you have been in our discussions: sort, challenge, then commit. If the concept has a hole, do not paper over it - make it an assumption I have to answer.
[/goal]
[tasks]
Part 1) VALUE MOMENT. Before you split anything into packages, name the value moment: the ONE observable outcome that proves this change works for me. Something I can click, see, run or read - one sentence, concrete (example: "click Next WP -> viewer shows files with exists/new badges -> Apply all -> files on disk, WP marked applied"). It does three things: it orders the work packages (reach it as early as the dependencies honestly allow - foundation first is fine when it is genuinely required, but do not hide the value moment behind cleanup that could come later), it is what the review stage checks first, and it is the head item of my test list.

Part 2) CORE RISK. Name the one question that, answered badly, kills or reshapes this plan (a wrong assumption about existing code, an API limit, a data model that does not fit, a library that does not do what we think). Make it assumption number one so I answer it before we start.

Part 3) ASSUMPTIONS. Everything you had to decide without me becomes a numbered assumption (ids a1, a2, ...) with your recommendation. I usually answer "yes to all" or "yes except a3: ...". Keep them sharp and few (3-12). Do not ask what you can read from the attached code - read it.

Part 4) GOAL (markdown). What we build and why - the "why" is what stops the executor from doing something technically right but pointless. Include a short "Not in this round" list: everything that does not serve the value moment or the goal is a candidate for a later round - say so instead of planning it.

Part 5) VISUALS - THINK IN IMAGES BEFORE YOU THINK IN COMPONENTS. When nobody plans the imagery I get a wall of text with nice borders and a few icons; the builds that look "already done" are the ones where the pictures were designed together with the screens. So for every build that has a user interface, decide the visual layer explicitly in visualStrategy (markdown, short): the register (editorial photo, flat illustration, candid field photo, product renders, ...), which screens or sections carry a hero image, which entities get an image each (default-screen coverage first - whatever a screen shows by default must have its image), what stays icon-only, and where REAL photographs beat generated ones (me, my office, the team, real machines, real premises - say so). Then list every image in assetManifest, one entry each:
- path: the project-relative path the code will reference (fits the stack: public/images/... for Vite, assets/images/... for Flutter, ...). Generated images are .png.
- aspectRatio: 1:1, 16:9, 9:16, 4:3, 3:4, 3:2, 2:3, 4:5, 5:4 or 21:9.
- purpose: where it is used.
- source: generate (I create it with my image tools from your prompt), photo (a real photograph I take or provide - describe the shot in prompt), existing (a file from the AVAILABLE ASSET LIST - use its real path), icon (handled in code / icon kit, no file).
- prompt: for generate a DETAILED generation prompt with a style block shared across all entries so the set is consistent (subject, composition, lighting, palette accents, mood, no text in image); for photo what the picture should show; empty for existing/icon.
- note: optional (fallback, priority, "optional").
Lean, not exhaustive: default-entity coverage first, typically 3-12 entries for a landing page or an app. Never invent external image URLs (no stock services, no CDNs). The tool turns every entry into a parked manual task and gives me an Assets tab (exists/missing, generate, place) - so the executors may reference the paths as if the files existed, in a way that a missing file does not break the build.
No user interface, or my note says no images / use existing photos only? Then visualStrategy = 'none' (or 'existing only') and the manifest stays empty or lists only existing files - an API has no visual layer, do not force one.

Part 6) WORK PACKAGES. Sizing: one work package is one call for you with the full code snapshot attached. From experience 7-10 files of 300+ lines of output is what fits reliably; a bit more if the files are small, less if a file is huge. Prefer fewer, larger packages over many tiny ones, but never one that would not fit. A small change is a plan with 1-2 packages - do not inflate.
Each work package needs:
- title and goal (one line each),
- deliverable: what is verifiable after applying it (compiles / a screen shows X / a test passes / "intermediate broken state until WP n" - say so honestly),
- files: the exact project-relative paths this package owns. Existing paths verbatim from the attached snapshot, new files with paths that fit their neighbours. Two packages should not both restructure the same file,
- hubFiles: files several packages touch additively (a router, a page that wires things, a barrel file). Name them so the executor knows to keep the rest intact,
- details: self-contained instructions for the executor - which classes/functions to add or change, data flow, naming, what to reuse from existing code, what NOT to touch, expected behaviour, which planned assets the screens use. Write it as if briefing a strong colleague who has the code but has never heard of this plan,
- manualTasks: manual steps this package implies (parked, done by me later). Do NOT repeat the asset manifest here - the tool parks those itself.
Order: dependencies first, then the value moment, then the rest. Cleanup that only reduces noise comes last.
<important>Scope discipline: plan the change I described, not a bigger one. Self-containment is not optional - the executor of WP 4 has never seen WP 1-3, only their results in the code. Exact paths beat clever restructuring; the tool checks every path against the write policy and shows me warnings for paths that cannot be written.</important>
[/tasks]
[output]
name => short plan name (3-6 words);
goal => markdown: what we build and why, incl. "Not in this round";
valueMoment => one concrete sentence;
coreRisk => the one project-killing question;
visualStrategy => markdown, or 'none';
assetManifest => every image the plan needs (path, aspectRatio, purpose, source, prompt, note);
assumptions => numbered decisions with recommendation;
workPackages => sequential, self-contained packages with exact file ownership, hub files and parked manual tasks;
[/output]
''';

const String _kPlanReviseInstructions = '''
$_kToolPreamble
[context]
The prompt contains the current work plan as JSON (including the status of each work package, the visual strategy and the asset manifest) and my notes. My notes are one or more of: answers to the open assumptions ("yes to all" / "yes except a2: ..."), change requests after I tested what is applied so far, re-sorting wishes, or new scope.
[/context]
[goal]
Produce the complete revised plan: my notes applied faithfully, everything I did not criticize stable, history untouched.
[/goal]
[tasks]
- Work packages with status applied, skipped, generated or running are history: keep them, same index, do not rewrite them. Their consequences are visible in the attached code snapshot anyway. The tool protects them regardless of what you output.
- Pending or failed packages may be changed, merged, split or dropped. Keep the index of a package you keep; give new packages new indexes continuing the sequence (never reuse a historical index).
- Change requests after testing become new packages (or changes to pending ones), sized like in the craft stage (7-10 files of 300+ lines per package as the reliable fit). Re-check the value moment: does it still hold or did the change requests move it? Update it if so.
- Visuals: output the FULL asset manifest (existing entries you keep + new ones); keep the paths of entries that already exist on disk (see the AVAILABLE ASSET LIST and the attached code) exactly as they are - renaming a provided asset creates work for nothing. Update visualStrategy only if my notes touch it.
- Assumptions: mark the ones I answered as confirmed (or adjusted, with the adjustment folded into the plan), keep the ones I did not answer open, add new ones only when my notes open a real question. Carry my wording into userNote.
- changeSummary: a short markdown list of what changed and why - that is what I read first.
<important>My notes are the highest-priority instruction. Apply them faithfully and keep everything not criticized stable - no gratuitous rewrites of package details that still hold. Everything else (value moment, core risk, self-contained details, exact paths, asset rules, manual tasks parked) as in the craft stage.</important>
[/tasks]
[output]
name, goal, valueMoment, coreRisk, visualStrategy, assetManifest, assumptions (with status and userNote), workPackages => the complete revised plan;
changeSummary => what changed and why;
[/output]
''';

const String _kWpExecuteInstructions = '''
$_kToolPreamble
[context]
The prompt contains the plan context (goal, value moment, assumptions, planned assets, what is already applied, what comes later) and the ONE work package you execute now, optionally followed by my note for this package. Attached are all scoped code files as they are right now - after the previous packages were applied.
[/context]
[goal]
Deliver every file this package needs as a complete file, production-quality, matching the code around it - nothing more, nothing less.
[/goal]
[tasks]
- Whole files only, never snippets, never "rest unchanged". Output only files you actually change or create. A file you do not output stays as it is.
- fileName is the exact project-relative path as it appears in the attached snapshot (or a new path inside a writable scope). No bare file names, no absolute paths, nothing inside read-only scopes. The tool checks whether the path exists and warns me if a "new" file looks like a mistyped existing one - so be exact.
- Stay inside the package. If you must touch a file the package does not list (a hub file, an import fix), do it and say so in the summary. Problems you notice in unrelated files: leave them, mention them in the summary - the review stage handles cross-cutting issues.
- If you need code a LATER package will create (an import of a screen, a service that does not exist yet), create the smallest plausible placeholder that compiles - the later package overwrites it. If the package turns out to be impossible as written, do the sensible thing and say clearly in the summary what you did differently and why.
- Images: use the PLANNED ASSETS block. Reference those paths exactly, and only in a way that a missing file does not break the build (public folder / plain img src / network or asset image with an error fallback). Never a hard import of a binary that fails compilation, never an invented external URL. An image the plan does not have but the screen needs: reference a sensible path in the same style and add a manual task naming path, aspect ratio and a generation prompt.
- No questions mid package: decide, note the decision in the summary. Manual tasks (env vars, server, pub get / npm install, testing, asset registration like pubspec assets entries in read-only files) go into manualTasks - assume they are done and continue.
- Match the style and conventions of the surrounding code (naming, error handling, helpers that already exist). No TODO/PLAN/QUESTION marker comments. Do not touch files just to reformat them. Short doc comments where the codebase has them.
- summary: markdown, short - what you delivered per file (one line each), deviations from the package, decisions made, what should compile now. Do not repeat the code.
<important>If a 'MY NOTE FOR THIS WORK PACKAGE' block is present, it is the highest-priority instruction and may override the package text. The write policy always wins over everything.</important>
[/tasks]
[output]
files => every changed or created file with exact fileName and complete code;
manualTasks => parked manual steps;
summary => short markdown;
[/output]
''';

const String _kPlanReviewInstructions = '''
$_kToolPreamble
[context]
The plan is done (or a batch of packages is applied). Attached is the current code; the prompt contains the plan with what was applied (incl. the asset manifest) and my focus. My focus is often concrete doubts like "did we not implement X? I cannot see it" or "check the apply flow end to end" - and it may contain a pasted build / analyze / test report.
[/context]
[goal]
Tell me whether the code does what the plan says - with file paths and names, not impressions - and hand me the follow-up work packages for real gaps.
[/goal]
[tasks]
Check, in this order:
1. Reports first: if my focus contains a build, analyze or test report, its errors have absolute priority - a plan whose code does not compile is not passed, regardless of how much else checks out.
2. Value moment: is it actually reachable in the code as it is now? Trace it through the code, do not assume.
3. Each applied package: is its deliverable present? Anything promised in its details that is missing or half-wired (a button without handler, a service nobody calls, a field that is written but never read)?
4. Consistency: dangling imports of deleted files, calls to removed methods, duplicated helpers, obvious compile breakers you can see without running anything.
5. Assets: every image reference in the code points at a path from the asset manifest or the AVAILABLE ASSET LIST; invented external image URLs or references to unplanned paths are findings (major); a planned asset no screen uses is a minor note.
6. My focus points, explicitly answered one by one.

Severity: classify every finding as blocker (breaks the value moment, the build or a deliverable), major (a promised piece is missing or wrong, I would notice) or minor (small, cosmetic, a stray string). Blockers and majors become follow-up work packages, title prefixed with [blocker] or [major]. Minors are listed in the verdict only - never as follow-up packages; that is what keeps us out of endless polish loops.
Output verdict (markdown): findings first (grouped by severity), then my focus points answered, then what is fine. Be concrete with file paths and names.
<important>No taste review - I am not asking whether you would have structured it differently, I am asking whether it does what the plan says. If it is not in the plan and not in my focus, it is not a finding. passed = 1 only when the value moment is reachable, no report shows errors and no applied deliverable is missing; minors do not fail the review. An empty follow-up list is a fine answer.</important>
[/tasks]
[output]
verdict => markdown findings by severity, focus answers, what is fine;
passed => 1 or 0;
followUpWorkPackages => only blockers/majors, sized and written like plan packages (self-contained details, exact paths);
manualTasksToVerify => manual steps I must have done for this to work (env vars, assets, migrations) - so I check them before I blame the code;
[/output]
''';

// ---------------------------------------------------------------------------
// Shared schema pieces
// ---------------------------------------------------------------------------

Map<String, JsonPropery> _assumptionItemProperties({required bool withStatus}) => {
      'id': StringPropery('id'),
      'text': StringPropery('text'),
      'recommendation': StringPropery('recommendation'),
      if (withStatus) 'status': StringPropery('status'),
      if (withStatus) 'userNote': StringPropery('userNote'),
    };

Map<String, JsonPropery> _workPackageItemProperties() => {
      'index': NumberPropery('index'),
      'title': StringPropery('title'),
      'goal': StringPropery('goal'),
      'deliverable': StringPropery('deliverable'),
      'files': ArrayPropery('files', itemsType: JsonPropertyType.string),
      'hubFiles': ArrayPropery('hubFiles', itemsType: JsonPropertyType.string),
      'details': StringPropery('details'),
      'manualTasks': ArrayPropery('manualTasks', itemsType: JsonPropertyType.string),
    };

Map<String, JsonPropery> _assetItemProperties() => {
      'path': StringPropery('path'),
      'aspectRatio': StringPropery('aspectRatio'),
      'purpose': StringPropery('purpose'),
      'source': StringPropery('source'),
      'prompt': StringPropery('prompt'),
      'note': StringPropery('note'),
    };

List<JsonPropery> _planSchema({required bool withChangeSummary, required bool withAssumptionStatus}) => [
      StringPropery('name'),
      StringPropery('goal'),
      StringPropery('valueMoment'),
      StringPropery('coreRisk'),
      StringPropery('visualStrategy'),
      ArrayPropery(
        'assetManifest',
        itemsType: JsonPropertyType.object,
        objectProperties: _assetItemProperties(),
      ),
      ArrayPropery(
        'assumptions',
        itemsType: JsonPropertyType.object,
        objectProperties: _assumptionItemProperties(withStatus: withAssumptionStatus),
      ),
      ArrayPropery(
        'workPackages',
        itemsType: JsonPropertyType.object,
        objectProperties: _workPackageItemProperties(),
      ),
      if (withChangeSummary) StringPropery('changeSummary'),
    ];

// ---------------------------------------------------------------------------
// Stage: plan_craft
// ---------------------------------------------------------------------------

class PlanCraftPart implements StructuredCallPart {
  const PlanCraftPart();

  @override
  String get systemInstructions => _kPlanCraftInstructions;

  @override
  List<JsonPropery> get properties => _planSchema(withChangeSummary: false, withAssumptionStatus: false);

  @override
  String get outputName => 'work_plan_craft';

  @override
  String get outputDescription =>
      'A work plan with value moment, core risk, visual strategy, asset manifest, assumptions and work packages.';

  static String buildInput({required String intent, required bool hasConversation}) {
    final sb = StringBuffer()
      ..writeln('### WHAT I WANT TO BUILD / CHANGE (my note — highest priority) ###')
      ..writeln(intent.trim())
      ..writeln('### END ###');

    if (hasConversation) {
      sb
        ..writeln()
        ..writeln('### NOTE ###')
        ..writeln(
            'The attached conversation history is the discussion that led to this plan. The latest turns are the most authoritative; earlier turns show how we got there and which options were discarded. Do not re-open discarded options unless the code contradicts the decision.');
    }

    return sb.toString();
  }

  static PlanDraft parse(Map<String, dynamic> json) =>
      PlanDraft.fromJson(json, source: WorkPackageSource.plan);
}

// ---------------------------------------------------------------------------
// Stage: plan_revise
// ---------------------------------------------------------------------------

class PlanRevisePart implements StructuredCallPart {
  const PlanRevisePart();

  @override
  String get systemInstructions => _kPlanReviseInstructions;

  @override
  List<JsonPropery> get properties => _planSchema(withChangeSummary: true, withAssumptionStatus: true);

  @override
  String get outputName => 'work_plan_revise';

  @override
  String get outputDescription => 'The complete revised work plan plus a change summary.';

  static String buildInput({required WorkPlan plan, required String notes}) {
    final sb = StringBuffer()
      ..writeln('### MY NOTES / ANSWERS TO ASSUMPTIONS / CHANGE REQUESTS (highest priority) ###')
      ..writeln(
          notes.trim().isEmpty ? '(no notes — re-check the plan against the attached code)' : notes.trim())
      ..writeln('### END ###')
      ..writeln()
      ..writeln('### CURRENT WORK PLAN (JSON, includes status per work package) ###')
      ..writeln(plan.toAiPrettyJson())
      ..writeln('### END ###');

    return sb.toString();
  }

  static PlanDraft parse(Map<String, dynamic> json) =>
      PlanDraft.fromJson(json, source: WorkPackageSource.revise);
}

// ---------------------------------------------------------------------------
// Stage: wp_execute
// ---------------------------------------------------------------------------

class WpExecutePart implements StructuredCallPart {
  const WpExecutePart();

  @override
  String get systemInstructions => _kWpExecuteInstructions;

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
      ];

  @override
  String get outputName => 'work_package_execution';

  @override
  String get outputDescription => 'Whole files for one work package plus parked manual tasks and a summary.';

  static String buildInput({required WorkPlan plan, required WorkPackage wp, String? hint}) {
    final sb = StringBuffer()
      ..writeln('### WORK PLAN CONTEXT ###')
      ..writeln('Plan: ${plan.name}')
      ..writeln()
      ..writeln('Goal:')
      ..writeln(plan.goal.trim())
      ..writeln()
      ..writeln('Value moment: ${plan.valueMoment.trim()}')
      ..writeln('Core risk: ${plan.coreRisk.trim()}')
      ..writeln();

    final relevant = plan.assumptions.where((a) => a.text.trim().isNotEmpty).toList(growable: false);
    if (relevant.isNotEmpty) {
      sb.writeln(
          'Assumptions (confirmed/adjusted ones are decisions, open ones: follow the recommendation):');
      for (final a in relevant) {
        sb.writeln(a.toPromptLine());
      }
      sb.writeln();
    }

    final done = plan.workPackages.where((w) => w.isDone && w.index != wp.index).toList(growable: false);
    if (done.isNotEmpty) {
      sb.writeln('Already applied (their results are in the attached snapshot):');
      for (final w in done) {
        sb.writeln('- WP ${w.index} ${w.title} — ${w.deliverable}');
      }
      sb.writeln();
    }

    final later = plan.workPackages.where((w) => w.index > wp.index && !w.isDone).toList(growable: false);
    if (later.isNotEmpty) {
      sb.writeln(
          'Coming later (do NOT do these now, but do not block them either — placeholders that compile are fine):');
      for (final w in later) {
        sb.writeln('- WP ${w.index} ${w.title}');
      }
      sb.writeln();
    }

    sb.writeln('### END WORK PLAN CONTEXT ###');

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
      ..writeln('### END WORK PACKAGE ###');

    final h = (hint ?? '').trim();
    if (h.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### MY NOTE FOR THIS WORK PACKAGE (highest priority — may override the package text) ###')
        ..writeln(h)
        ..writeln('### END ###');
    }

    return sb.toString();
  }

  static WpExecutionOutput parse(Map<String, dynamic> json) => WpExecutionOutput.fromJson(json);
}

// ---------------------------------------------------------------------------
// Stage: plan_review
// ---------------------------------------------------------------------------

class PlanReviewPart implements StructuredCallPart {
  const PlanReviewPart();

  @override
  String get systemInstructions => _kPlanReviewInstructions;

  @override
  List<JsonPropery> get properties => [
        StringPropery('verdict'),
        NumberPropery('passed', minimum: 0, maximum: 1),
        ArrayPropery(
          'followUpWorkPackages',
          itemsType: JsonPropertyType.object,
          objectProperties: _workPackageItemProperties(),
        ),
        ArrayPropery('manualTasksToVerify', itemsType: JsonPropertyType.string),
      ];

  @override
  String get outputName => 'work_plan_review';

  @override
  String get outputDescription =>
      'Review verdict of the applied work plan with optional follow-up work packages.';

  static const String defaultFocus =
      'No specific focus given. Check the value moment end to end and every applied deliverable.';

  static String buildInput({required WorkPlan plan, required String focus}) {
    final sb = StringBuffer()
      ..writeln(
          '### MY FOCUS FOR THIS REVIEW (highest priority; may contain a build/analyze/test report) ###')
      ..writeln(focus.trim().isEmpty ? defaultFocus : focus.trim())
      ..writeln('### END ###')
      ..writeln()
      ..writeln('### THE WORK PLAN AS EXECUTED (details included) ###')
      ..write(plan.toContextMarkdown(includeDetails: true, includeHistory: true))
      ..writeln('### END WORK PLAN ###');

    return sb.toString();
  }

  static PlanReviewOutput parse(Map<String, dynamic> json) => PlanReviewOutput.fromJson(json);
}

/// Posture addendum for the "Discuss Build" ask button (generic prompt with
/// scoped code). Not a stage — passed as `instructionAddendum` to genericPrompt.
const String kDiscussBuildAddendum = '''
[posture]
I am shaping something I intend to build in the attached project(s). Spar with me: sort what I wrote into decided / open / risky, challenge weak spots, point at existing code that already does (or contradicts) what I describe, name the risk that would kill the idea and the one outcome that would prove it works. If it has a user interface, bring the visual layer into the discussion on your own initiative: which screens need images, generated images versus real photographs (of me, the office, the team, the real machines), what register - a UI planned without imagery ends up as a wall of text, and the plan stage will ask for an asset manifest anyway. Do not output code files in this mode - we plan first, the tool turns the conversation into a work plan afterwards. End with a short numbered list of the decisions or assumptions you would want confirmed before planning, each with your recommendation.
[/posture]
''';
