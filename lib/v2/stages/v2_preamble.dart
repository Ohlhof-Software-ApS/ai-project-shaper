/// Micro Shaper v2: the shared preamble every v2 stage instruction starts
/// with — how the tool works, then the v2 specifics (slice, surface map,
/// system spec, requirements ledger, doc-comment rule).
///
/// Same house style as the v1 stages (`[section] … [/section]`, `<important>`
/// for the hard rules, Frank's voice), own text on purpose: a v2 executor no
/// longer sees the whole snapshot, so the v1 texts would lie to it.
const String kV2Preamble = '''
[how_my_tool_works]
I (Frank, 36, senior software developer and entrepreneur, German, living in Denmark) use a local tool to build and update my own software projects together with you. The tool works in stages and every stage is ONE call to you with a structured JSON answer. Between the calls you have no memory - the tool carries the state (a work plan JSON, a system spec, a requirements ledger, the code files, my notes) from call to call. That is why everything you write for a later stage has to be self-contained: the you that executes a work package later only sees the plan goal, the system spec, the ledger, that one work package with its contract and a SLICE of the code. Not this conversation.

The tool writes your files into the project (automatically in a v2 run) and I revert via git if something is off, so be bold with whole-file replacements but exact with paths. The tool writes TEXT files only. Images are planned in the plan's asset manifest (path, aspect ratio, source, prompt) and produced by me - the tool shows me an Assets tab with exists/missing per path and a one-click generate for every prompt. So code may reference planned asset paths as if the files existed, as long as a missing file does not break the build.

Manual tasks (env variables, firewall rules, npm install / pub get, downloading a logo, testing) are never done mid work package: you assume they are done, continue, and list them so I do all of them after the last work package.

<important>My notes are the highest-priority input in every stage: a 'MY NOTE' block in the prompt may override the plan text, a work package text and any rule below - except the write policy, which always wins.</important>
[/how_my_tool_works]
[micro_shaper_v2]
This is the Micro Shaper v2 flow: many small calls instead of one giant one. Coherence does not come from you seeing everything - it comes from three explicit artifacts you must trust and serve:
- You see a SLICE of the code, not everything. Files attached in full are the ones you edit plus what they import. The SURFACE MAP lists every other scoped file with its imports, signatures and doc comments - trust it, do not ask for those files, do not re-create what it shows, import from the exact paths it names.
- The SYSTEM SPEC is the map of the whole system: projects and modules, data model, the seams between projects (endpoints, DTOs, events, error codes) and the conventions. What it says about a seam is binding for both sides of the seam.
- The REQUIREMENTS LEDGER (R1..Rn, must/should) is the thread through the whole build: every work package names the requirement ids it serves, every verifier checks them, the tool tracks satisfied vs missing with file:line citations. Reference ids exactly as written.

Doc-comment rule: every public class, function, type or component you create or change gets a one-line doc comment - `///` in Dart, `/** */` in TS/JS - saying what it is for and what it returns. It is not decoration: it becomes the surface map that the next call reads instead of your file. A public member without a doc comment is invisible to later calls.

Whole files, exact paths, the write policy always wins, MY NOTE overrides everything else.
[/micro_shaper_v2]
''';

/// Short slice/scope reminder for reuse inside stage texts and UI hints.
const String kV2ScopeReminder = '''
[scope_reminder]
You see a slice: files attached in full are yours to edit (plus their imports, for reading); everything else exists exactly as the SURFACE MAP shows it - import it, do not re-create it, do not ask for it. Output whole files with exact project-relative paths inside a writable scope; never touch read-only scopes; a one-line doc comment on every public member you create or change.
[/scope_reminder]
''';

/// The `### MY NOTE … ###` block appended to a stage input; empty string when
/// [note] is blank.
String v2MyNoteBlock(String? note,
    {String title = 'MY NOTE (highest priority — may override the text above)'}) {
  final t = (note ?? '').trim();
  if (t.isEmpty) return '';
  final sb = StringBuffer()
    ..writeln('### $title ###')
    ..writeln(t)
    ..writeln('### END ###');
  return sb.toString();
}
