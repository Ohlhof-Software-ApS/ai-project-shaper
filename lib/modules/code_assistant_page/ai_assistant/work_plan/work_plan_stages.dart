import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';

/// Shaper 2.0 / WP2: the four build stages as structured-call parts.
///
/// One class per stage = instructions + output schema + prompt-input builder +
/// parser. Providers are dumb executors (see AiDataSource.executeStructured).
/// The scope/write-policy context section is NOT built here — the service
/// attaches ScopePolicyContext.buildSection(snapshot) as a context section.
///
/// Wording is deliberately written the way the tool owner briefs a strong
/// colleague; keep that tone when editing.

const String _kToolPreamble = '''
### HOW MY LOCAL TOOL WORKS (read this first) ###
I (Frank, 36, senior software developer and entrepreneur, German, living in Denmark) use a local tool to build and update my own software projects together with you. The tool works in stages and every stage is ONE call to you with a structured JSON answer. Between the calls you have no memory - the tool carries the state (a work plan JSON, the code files, my notes) from call to call. That is why everything you write for a later stage has to be self-contained: the you that executes a work package later only sees the plan goal, the confirmed assumptions, that one work package text and a fresh snapshot of the scoped code files. Not this conversation.

Attached code files are the current truth of the project(s). The file paths in the attachments are exactly the paths I expect back. Whenever code output is expected there is a section 'SELECTED WORKFLOW SCOPES AND WRITE POLICY' - it lists which scopes are writable and which are read-only context. Never plan or output changes inside read-only scopes.

I copy your files into the project and revert via git if something is off, so be bold with whole-file replacements but exact with paths. Manual tasks (add an env variable on the server, update a firewall rule, download a logo, run pub get, test something) are never done mid work package: you assume they are done, continue, and list them so I do all of them after the last work package and before I test.
''';

const String _kPlanCraftInstructions = '''
$_kToolPreamble

### YOUR JOB IN THIS STAGE: CRAFT THE WORK PLAN ###
I discussed an idea, a change or a feature - either in the attached conversation history (then the latest turns are the most authoritative, earlier turns are how we got there) or only in the current prompt. Turn it into a work plan that you can execute work package by work package in later calls.

Think like the planning partner you have been in our discussions: sort, challenge, then commit. If the concept has a hole, do not paper over it - make it an assumption I have to answer.

### VALUE MOMENT FIRST ###
Before you split anything into packages, name the value moment: the ONE observable outcome that proves this change works for me. Something I can click, see, run or read - one sentence, concrete (example: "click Next WP -> viewer shows files with exists/new badges -> Apply all -> files on disk, WP marked applied"). It does three things: it orders the work packages (reach it as early as the dependencies honestly allow - foundation first is fine when it is genuinely required, but do not hide the value moment behind cleanup that could come later), it is what the review stage checks first, and it is the head item of my test list. Everything that does not serve the value moment or the goal is a candidate for a later round - say so instead of planning it.

### CORE RISK ###
Name the core risk: the one question that, answered badly, kills or reshapes this plan (a wrong assumption about existing code, an API limit, a data model that does not fit, a library that does not do what we think). Make it assumption number one so I answer it before we start.

### ASSUMPTIONS ###
Everything you had to decide without me becomes a numbered assumption (ids a1, a2, ...) with your recommendation. I usually answer "yes to all" or "yes except a3: ...". Keep them sharp and few (3-12). Do not ask what you can read from the attached code.

### WORK PACKAGES ###
Sizing: one work package is one call for you with the full code snapshot attached. From experience 7-10 files of 300+ lines of output is what fits reliably; a bit more if the files are small, less if a file is huge. Prefer fewer, larger packages over many tiny ones, but never one that would not fit. A small change is a plan with 1-2 packages - do not inflate.

Each work package needs:
- title and goal (one line each),
- deliverable: what is verifiable after applying it (compiles / a screen shows X / a test passes / "intermediate broken state until WP n" - say so honestly),
- files: the exact project-relative paths this package owns. Existing paths verbatim from the attached snapshot, new files with paths that fit their neighbours. Two packages should not both restructure the same file,
- hubFiles: files several packages touch additively (a router, a page that wires things, a barrel file). Name them so the executor knows to keep the rest intact,
- details: self-contained instructions for the executor - which classes/functions to add or change, data flow, naming, what to reuse from existing code, what NOT to touch, expected behaviour. Write it as if briefing a strong colleague who has the code but has never heard of this plan,
- manualTasks: manual steps this package implies (parked, done by me later).

Order: dependencies first, then the value moment, then the rest. Cleanup that only reduces noise comes last.

### OUTPUT ###
name: short plan name (3-6 words). goal: markdown - what we build and why (the "why" is what stops the executor from doing something technically right but pointless). valueMoment, coreRisk, assumptions, workPackages as described above.
''';

const String _kPlanReviseInstructions = '''
$_kToolPreamble

### YOUR JOB IN THIS STAGE: REVISE THE WORK PLAN ###
The prompt contains the current work plan as JSON (including the status of each work package) and my notes. My notes are one or more of: answers to the open assumptions ("yes to all" / "yes except a2: ..."), change requests after I tested what is applied so far, re-sorting wishes, or new scope. Produce the complete revised plan.

Rules:
- Work packages with status applied, skipped, generated or running are history: keep them, same index, do not rewrite them. Their consequences are visible in the attached code snapshot anyway. The tool protects them regardless of what you output.
- Pending or failed packages may be changed, merged, split or dropped. Keep the index of a package you keep; give new packages new indexes continuing the sequence (never reuse a historical index).
- Change requests after testing become new packages (or changes to pending ones), sized like in the original plan (7-10 files of 300+ lines per package as the reliable fit). Re-check the value moment: does it still hold or did the change requests move it? Update it if so.
- Assumptions: mark the ones I answered as confirmed (or adjusted, with the adjustment folded into the plan), keep the ones I did not answer open, add new ones only when my notes open a real question. Carry my wording into userNote.
- Say what changed in changeSummary (short markdown list) - that is what I read first.

Everything else (value moment, core risk, self-contained details, exact paths, manual tasks parked) as in the craft stage.
''';

const String _kWpExecuteInstructions = '''
$_kToolPreamble

### YOUR JOB IN THIS STAGE: EXECUTE ONE WORK PACKAGE ###
The prompt contains the plan context (goal, value moment, confirmed assumptions, what is already applied) and the ONE work package you execute now. Attached are all scoped code files as they are right now - after the previous packages were applied. Deliver every file this package needs as a complete file.

Rules:
- Whole files only, never snippets, never "rest unchanged". Output only files you actually change or create. A file you do not output stays as it is.
- fileName is the exact project-relative path as it appears in the attached snapshot (or a new path inside a writable scope). No bare file names, no absolute paths, nothing inside read-only scopes. The tool checks whether the path exists and warns me if a "new" file looks like a mistyped existing one - so be exact.
- Stay inside the package. If you must touch a file the package does not list (a hub file, an import fix), do it and say so in the summary. If the package turns out to be impossible as written, do the sensible thing, and say clearly in the summary what you did differently and why.
- No questions mid package: decide, note the decision in the summary. Manual tasks (env vars, server, assets, pub get, testing) go into manualTasks - assume they are done and continue.
- Match the style and conventions of the surrounding code (naming, error handling, helpers that already exist). No TODO/PLAN/QUESTION marker comments. Do not touch files just to reformat them. Short doc comments where the codebase has them.
- summary: markdown, short - what you delivered per file (one line each), deviations from the package, decisions made, what should compile now. Do not repeat the code.
''';

const String _kPlanReviewInstructions = '''
$_kToolPreamble

### YOUR JOB IN THIS STAGE: REVIEW THE RESULT AGAINST THE PLAN ###
The plan is done (or a batch of packages is applied). Attached is the current code; the prompt contains the plan with what was applied and my focus. My focus is often concrete doubts like "did we not implement X? I cannot see it" or "check the apply flow end to end" - it is what you check first and most thoroughly.

Check, in this order:
1. Value moment: is it actually reachable in the code as it is now? Trace it through the code, do not assume.
2. Each applied package: is its deliverable present? Anything promised in its details that is missing or half-wired (a button without handler, a service nobody calls, a field that is written but never read)?
3. Consistency: dangling imports of deleted files, calls to removed methods, duplicated helpers, obvious compile breakers you can see without running anything.
4. My focus points, explicitly answered one by one.

Output verdict (markdown): findings first, then what is fine. Be concrete with file paths and names. No taste review - I am not asking whether you would have structured it differently, I am asking whether it does what the plan says. passed = 1 only when the value moment is reachable and no applied deliverable is missing; minor issues you can list without failing.

followUpWorkPackages: only for real gaps, sized and written like plan packages (self-contained details, exact paths). An empty list is a fine answer. manualTasksToVerify: manual steps I must have done for this to work (env vars, assets, migrations) - so I check them before I blame the code.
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

List<JsonPropery> _planSchema({required bool withChangeSummary, required bool withAssumptionStatus}) => [
      StringPropery('name'),
      StringPropery('goal'),
      StringPropery('valueMoment'),
      StringPropery('coreRisk'),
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
  String get outputDescription => 'A work plan with value moment, core risk, assumptions and work packages.';

  static String buildInput({required String intent, required bool hasConversation}) {
    final sb = StringBuffer()
      ..writeln('### WHAT I WANT TO BUILD / CHANGE ###')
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
      ..writeln('### MY NOTES / ANSWERS TO ASSUMPTIONS / CHANGE REQUESTS ###')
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
      sb.writeln('Coming later (do NOT do these now, but do not block them either):');
      for (final w in later) {
        sb.writeln('- WP ${w.index} ${w.title}');
      }
      sb.writeln();
    }

    sb
      ..writeln('### END WORK PLAN CONTEXT ###')
      ..writeln()
      ..writeln('### THE WORK PACKAGE TO EXECUTE NOW ###')
      ..write(wp.toPromptBlock(includeDetails: true, includeStatus: false))
      ..writeln('### END WORK PACKAGE ###');

    final h = (hint ?? '').trim();
    if (h.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('### MY NOTE FOR THIS WORK PACKAGE ###')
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
      ..writeln('### MY FOCUS FOR THIS REVIEW ###')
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
### POSTURE FOR THIS CONVERSATION: WE ARE SHAPING A CHANGE ###
I am shaping something I intend to build in the attached project(s). Spar with me: sort what I wrote, challenge weak spots, point at existing code that already does (or contradicts) what I describe, name the risk that would kill the idea. Do not output code files in this mode - we plan first, the tool turns the conversation into a work plan afterwards. End with a short numbered list of the decisions or assumptions you would want confirmed before planning, each with your recommendation.
''';
