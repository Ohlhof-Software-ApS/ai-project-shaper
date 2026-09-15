import 'dart:convert';

import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';

/// One work package of a pasted blueprint, reduced to what the intent text
/// and the manual-task import need (internal fields already dropped).
class _BlueprintWp {
  final int index;
  final String title;
  final String goal;
  final String deliverable;
  final String details;
  final List<String> projects;
  final List<String> manualTasks;

  const _BlueprintWp({
    required this.index,
    required this.title,
    this.goal = '',
    this.deliverable = '',
    this.details = '',
    this.projects = const <String>[],
    this.manualTasks = const <String>[],
  });
}

/// One milestone of a pasted blueprint — number, title and the client
/// outcome only (effort shares and internal notes never leave the import).
class _BlueprintMilestone {
  final int number;
  final String title;
  final String clientOutcome;

  const _BlueprintMilestone({required this.number, required this.title, this.clientOutcome = ''});
}

/// Micro Shaper v2.1: turns a pasted backoffice blueprint (`blueprint_json`,
/// or its markdown export as fallback) into workspace rows, an intent seed
/// with the "plan your own micro WPs" header, blocker tasks for the manual
/// tasks only a human can do, and warnings for everything skipped (setup,
/// dependencies, env, Docker, hosting — the bootstrap covers those).
/// Deterministic, no AI, never throws.
class BlueprintImport {
  static const String kSourceJson = 'json';
  static const String kSourceMarkdown = 'markdown';

  /// cwd of imported tasks until the wizard resolves it ([resolveCwd]).
  static const String kCwdPlaceholder = '{{workspaceRoot}}';

  /// The header every imported intent starts with.
  static const String kHeader =
      '### REFERENCE BLUEPRINT (written at offer stage for a different executor — use it as the source of REQUIREMENTS and ARCHITECTURE; do NOT reuse its work-package split, plan your own micro work packages; ignore every manual task about creating projects, dependencies, env, Docker, hosting — the workspace bootstrap and the blocker tasks cover those; anything not covered here is out of scope → stub + manual task, never invention) ###';

  /// The end marker every imported intent ends with.
  static const String kEndMarker = '### END REFERENCE BLUEPRINT ###';

  /// A manual task whose text starts with one of these is a command task.
  static const List<String> kCliPrefixes = <String>['dart ', 'flutter ', 'npm ', 'npx '];

  static final RegExp _fencedRe = RegExp(r'```[A-Za-z0-9_-]*[ \t]*\r?\n?([\s\S]*?)```');
  static final RegExp _inlineRe = RegExp(r'`([^`\n]+)`');
  static final RegExp _headingRe = RegExp(r'^#{1,6}\s+(.*)$');
  static final RegExp _projectLineRe =
      RegExp(r'^[-*]\s+\**([^*(]+?)\**\s*\(([^)]+)\)\s*(?:[:—–-]\s*(.*))?$');
  static final RegExp _checkedTaskRe = RegExp(r'^[-*]\s+\[[xX]\]');
  static final RegExp _taskLineRe = RegExp(r'^[-*]\s+(?:\[\s*\]\s*)?(.+)$');
  static final RegExp _riskLineRe =
      RegExp(r'^\**\s*core technical risk\s*\**\s*:?\s*\**\s*(.+)$', caseSensitive: false);
  static final RegExp _setupCommandRe = RegExp(
    r'^(?:dart|flutter|npm|npx|yarn|pnpm)\s+(?:create|init)\b|^npx\s+create-|^(?:dart|flutter)\s+pub\s+get\b|^npm\s+(?:install|i|ci)(?:\s+(?:-D|--save-dev))?\s*$|\bdocker\b|\bcaddy\b|\bcompose\b|\bcertbot\b|\bsystemctl\b',
    caseSensitive: false,
  );
  static final RegExp _setupTextRe = RegExp(
    r'\bcreate\b[^.\n]{0,60}\bproject\b|\bscaffold\w*|\bpub get\b|\bnpm install\b|\bnpm i\b|\benv\b|\.env\b|\benvironment variables?\b|\bdocker\w*|\bcaddy\b|\bdns\b|\bhosting\b|\bdeploy\w*',
    caseSensitive: false,
  );
  static final RegExp _firstTokenRe = RegExp(r'^[a-z][a-z0-9._-]*$');

  /// `json` | `markdown`.
  final String source;

  /// Workspace rows proposed by the blueprint (folder = slug of the name).
  final List<WorkspaceProject> proposals;

  /// The intent seed: header + architecture/requirements + end marker.
  final String intentText;
  final String coreRisk;

  /// Blocker tasks (origin blueprint) with [kCwdPlaceholder] as cwd.
  final List<BlockerTask> manualTasks;
  final List<String> warnings;
  final String suggestedName;

  const BlueprintImport({
    required this.source,
    this.proposals = const <WorkspaceProject>[],
    this.intentText = '',
    this.coreRisk = '',
    this.manualTasks = const <BlockerTask>[],
    this.warnings = const <String>[],
    this.suggestedName = '',
  });

  bool get isJson => source == kSourceJson;

  int get commandTaskCount => manualTasks.where((t) => t.kind == BlockerKind.command).length;

  /// `JSON blueprint · 3 project(s) · 2 task(s) · 2 warning(s)`
  String get label =>
      '${isJson ? 'JSON' : 'markdown'} blueprint · ${proposals.length} project(s) · ${manualTasks.length} task(s) · ${warnings.length} warning(s)';

  // ---------------------------------------------------------------------
  // Entry
  // ---------------------------------------------------------------------

  /// JSON (a map with `workPackages` or `projects`, optionally wrapped in
  /// `blueprint_json`) → the JSON path; anything else → the markdown path
  /// with a warning when no blueprint structure is recognised.
  static BlueprintImport parse(String pasted) {
    final text = pasted.trim();
    if (text.isEmpty) {
      return const BlueprintImport(source: kSourceMarkdown, warnings: <String>['Nothing pasted.']);
    }

    final json = _decodeBlueprint(text);
    if (json != null) return _fromJson(json);

    final warnings = <String>[];
    if (text.startsWith('{') || text.startsWith('[')) {
      warnings.add(
          'The paste looks like JSON but does not decode to a blueprint object (workPackages / projects) — treated as markdown.');
    }
    return _fromMarkdown(text, warnings);
  }

  /// Imported tasks with the cwd placeholder resolved: tasks whose project is
  /// one of [knownFolders] run in `<workspaceRoot>/<folder>`, all others in
  /// the workspace root.
  static List<BlockerTask> resolveCwd(
    List<BlockerTask> tasks, {
    required String workspaceRoot,
    required Set<String> knownFolders,
  }) {
    final root = _normalizePath(workspaceRoot);
    return tasks.map((t) {
      final project = knownFolders.contains(t.projectName.trim()) ? t.projectName.trim() : '';
      final cwd = project.isEmpty ? root : '$root/$project';
      return t.copyWith(
        projectName: project,
        projectRoot: project.isEmpty ? '' : '$root/$project',
        cwd: cwd,
      );
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------
  // JSON path
  // ---------------------------------------------------------------------

  static Map<String, dynamic>? _decodeBlueprint(String text) {
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      return null;
    }

    for (var i = 0; i < 3; i++) {
      if (decoded is String) {
        try {
          decoded = jsonDecode(decoded);
          continue;
        } catch (_) {
          return null;
        }
      }
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      if (map.containsKey('workPackages') || map.containsKey('work_packages') || map.containsKey('projects')) {
        return map;
      }
      final inner = map['blueprint_json'] ?? map['blueprintJson'] ?? map['blueprint'];
      if (inner == null) return null;
      decoded = inner;
    }
    return null;
  }

  static BlueprintImport _fromJson(Map<String, dynamic> json) {
    final warnings = <String>[];
    final proposals = <WorkspaceProject>[];
    final namesByFolder = <String, String>{};

    final rawProjects = json['projects'];
    if (rawProjects is List) {
      for (final item in rawProjects) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final name = v2Str(m['name'] ?? m['folder'] ?? m['title']);
        if (name.isEmpty) continue;
        final folder = slug(name);
        if (folder.isEmpty || namesByFolder.containsKey(folder)) continue;
        final kindRaw = v2Str(m['kind'] ?? m['type']);
        final bool isNew = m.containsKey('isNew') ? v2Bool(m['isNew'], true) : !v2Bool(m['isExisting'], false);
        proposals.add(WorkspaceProject(
          folder: folder,
          kind: projectKindOf(kindRaw),
          role: v2Str(m['description'] ?? m['role'] ?? m['purpose']),
          isExisting: !isNew || kindRaw.toLowerCase() == 'existing',
        ));
        namesByFolder[folder] = name;
      }
    }
    if (proposals.isEmpty) warnings.add('The blueprint lists no projects — add the project rows by hand.');

    final result = (json['result'] ?? json['architecture'] ?? '').toString().trim();
    final coreRisk = v2Str(json['coreTechnicalRisk'] ?? json['core_technical_risk'] ?? json['coreRisk']);

    final wps = <_BlueprintWp>[];
    final rawWps = json['workPackages'] ?? json['work_packages'];
    if (rawWps is List) {
      for (var i = 0; i < rawWps.length; i++) {
        final item = rawWps[i];
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final title = v2Str(m['title'] ?? m['name']);
        if (title.isEmpty) continue;
        wps.add(_BlueprintWp(
          index: v2IntOf(m['index'], i + 1),
          title: title,
          goal: (m['goal'] ?? '').toString().trim(),
          deliverable: (m['deliverable'] ?? '').toString().trim(),
          details: (m['details'] ?? '').toString().trim(),
          projects: v2StringList(m['projects']),
          manualTasks: v2StringList(m['manualTasks'] ?? m['manual_tasks']),
        ));
      }
    }
    if (wps.isEmpty) {
      warnings.add('The blueprint has no work packages — the intent carries only the architecture text.');
    }

    final milestones = <_BlueprintMilestone>[];
    final rawMs = json['milestones'];
    if (rawMs is List) {
      for (var i = 0; i < rawMs.length; i++) {
        final item = rawMs[i];
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final title = v2Str(m['title'] ?? m['name']);
        final outcome = (m['clientOutcome'] ?? m['client_outcome'] ?? m['outcome'] ?? '').toString().trim();
        if (title.isEmpty && outcome.isEmpty) continue;
        milestones.add(_BlueprintMilestone(
          number: v2IntOf(m['number'] ?? m['index'], i + 1),
          title: title,
          clientOutcome: outcome,
        ));
      }
    }

    final sb = StringBuffer()
      ..writeln(kHeader)
      ..writeln()
      ..writeln('## Architecture')
      ..writeln(result.isEmpty ? '(no architecture text in the blueprint)' : result)
      ..writeln()
      ..writeln('## Core risk (answer at the checkpoint)')
      ..writeln(coreRisk.isEmpty ? '(none named)' : coreRisk)
      ..writeln()
      ..writeln('## Projects');
    if (proposals.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final p in proposals) {
        sb.writeln(
            '- ${namesByFolder[p.folder]} → folder `${p.folder}` (${p.kind.key}${p.isExisting ? ', existing' : ''}): ${p.role.isEmpty ? '(no description)' : p.role}');
      }
    }

    sb
      ..writeln()
      ..writeln('## Requirements by area');
    if (wps.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final wp in wps) {
        sb.writeln('### ${wp.title}');
        if (wp.projects.isNotEmpty) sb.writeln('Projects: ${wp.projects.join(', ')}');
        if (wp.goal.isNotEmpty) sb.writeln('Goal: ${wp.goal}');
        if (wp.deliverable.isNotEmpty) sb.writeln('Deliverable: ${wp.deliverable}');
        if (wp.details.isNotEmpty) sb.writeln(wp.details);
        sb.writeln();
      }
    }

    sb.writeln('## Milestones (client outcomes)');
    if (milestones.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final m in milestones) {
        sb.writeln('- M${m.number} ${m.title}${m.clientOutcome.isEmpty ? '' : ': ${m.clientOutcome}'}');
      }
    }
    sb
      ..writeln()
      ..write(kEndMarker);

    final tasks = <BlockerTask>[];
    for (final wp in wps) {
      for (final text in wp.manualTasks) {
        final t = _taskFor(
          text,
          wpIndex: wp.index,
          wpTitle: wp.title,
          wpProjects: wp.projects,
          proposals: proposals,
          namesByFolder: namesByFolder,
          warnings: warnings,
        );
        if (t != null) tasks.add(t);
      }
    }

    return BlueprintImport(
      source: kSourceJson,
      proposals: List.unmodifiable(proposals),
      intentText: sb.toString(),
      coreRisk: coreRisk,
      manualTasks: List.unmodifiable(tasks),
      warnings: List.unmodifiable(warnings),
      suggestedName: suggestedNameFor(proposals.map((p) => p.folder).toList(growable: false)),
    );
  }

  // ---------------------------------------------------------------------
  // Markdown path
  // ---------------------------------------------------------------------

  static BlueprintImport _fromMarkdown(String text, List<String> warnings) {
    final proposals = <WorkspaceProject>[];
    final namesByFolder = <String, String>{};
    final taskLines = <String>[];
    var coreRisk = '';
    String? section;

    for (final raw in text.split('\n')) {
      final t = raw.replaceAll('\r', '').trim();
      if (t.isEmpty) continue;

      final heading = _headingRe.firstMatch(t);
      if (heading != null) {
        final h = heading.group(1)!.trim().toLowerCase();
        if (h.startsWith('projects')) {
          section = 'projects';
        } else if (h.contains('manual task')) {
          section = 'tasks';
        } else if (h.contains('core technical risk')) {
          section = 'risk';
        } else {
          section = null;
        }
        continue;
      }

      final riskInline = _riskLineRe.firstMatch(t);
      if (riskInline != null && coreRisk.isEmpty) {
        coreRisk = riskInline.group(1)!.trim().replaceAll(RegExp(r'^\*+|\*+$'), '').trim();
        continue;
      }
      if (section == 'risk' && coreRisk.isEmpty) {
        coreRisk = t.replaceAll(RegExp(r'^\*+|\*+$'), '').trim();
        continue;
      }

      if (section == 'projects') {
        final m = _projectLineRe.firstMatch(t);
        if (m == null) continue;
        final name = m.group(1)!.trim();
        final folder = slug(name);
        if (folder.isEmpty || namesByFolder.containsKey(folder)) continue;
        final kindParts = m.group(2)!.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        final kindRaw = kindParts.isEmpty ? '' : kindParts.first;
        final existing = kindParts.any((s) => s.toLowerCase().contains('existing'));
        proposals.add(WorkspaceProject(
          folder: folder,
          kind: projectKindOf(kindRaw),
          role: (m.group(3) ?? '').trim(),
          isExisting: existing,
        ));
        namesByFolder[folder] = name;
        continue;
      }

      if (section == 'tasks') {
        if (_checkedTaskRe.hasMatch(t)) continue;
        final m = _taskLineRe.firstMatch(t);
        if (m != null) taskLines.add(m.group(1)!.trim());
      }
    }

    if (proposals.isEmpty) {
      warnings.add(
          'No "## Projects" section with "- Name (kind)" lines found — add the project rows by hand.');
    }

    final tasks = <BlockerTask>[];
    for (final line in taskLines) {
      final t = _taskFor(
        line,
        wpIndex: 0,
        wpTitle: '',
        wpProjects: const <String>[],
        proposals: proposals,
        namesByFolder: namesByFolder,
        warnings: warnings,
      );
      if (t != null) tasks.add(t);
    }

    final sb = StringBuffer()
      ..writeln(kHeader)
      ..writeln()
      ..writeln(text.trim())
      ..writeln()
      ..write(kEndMarker);

    return BlueprintImport(
      source: kSourceMarkdown,
      proposals: List.unmodifiable(proposals),
      intentText: sb.toString(),
      coreRisk: coreRisk,
      manualTasks: List.unmodifiable(tasks),
      warnings: List.unmodifiable(warnings),
      suggestedName: suggestedNameFor(proposals.map((p) => p.folder).toList(growable: false)),
    );
  }

  // ---------------------------------------------------------------------
  // Manual tasks
  // ---------------------------------------------------------------------

  static BlockerTask? _taskFor(
    String rawText, {
    required int wpIndex,
    required String wpTitle,
    required List<String> wpProjects,
    required List<WorkspaceProject> proposals,
    required Map<String, String> namesByFolder,
    required List<String> warnings,
  }) {
    final text = rawText.trim();
    if (text.isEmpty) return null;

    final String label;
    if (wpIndex > 0) {
      label = 'WP $wpIndex "$wpTitle"';
    } else {
      label = wpTitle.isEmpty ? 'the blueprint' : '"$wpTitle"';
    }

    final command = commandOf(text);
    if (command != null) {
      if (isSetupCommand(command)) {
        warnings.add('Skipped setup task of $label (covered by the workspace bootstrap): $text');
        return null;
      }
    } else if (isSetupText(text)) {
      warnings.add('Skipped setup/hosting task of $label (bootstrap covers it, or a later round): $text');
      return null;
    }

    final project = matchProject(
      text,
      command: command,
      wpProjects: wpProjects,
      proposals: proposals,
      namesByFolder: namesByFolder,
    );

    return BlockerTask.create(
      origin: BlockerOrigin.blueprint,
      kind: command != null ? BlockerKind.command : BlockerKind.manual,
      title: command ?? _shorten(text),
      projectName: project,
      cwd: kCwdPlaceholder,
      reason: 'Blueprint $label: $text',
      command: command ?? '',
    );
  }

  /// The command fragment of a manual task: a fenced block, an inline code
  /// span that looks like a command (first token + arguments), or the whole
  /// text when it starts with one of [kCliPrefixes]. Null when none.
  static String? commandOf(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;

    final fenced = _fencedRe.firstMatch(t);
    if (fenced != null) {
      final c = fenced.group(1)!.trim();
      if (c.isNotEmpty) return c;
    }

    for (final m in _inlineRe.allMatches(t)) {
      final c = m.group(1)!.trim();
      if (_looksLikeCommand(c)) return c;
    }

    final lower = t.toLowerCase();
    for (final p in kCliPrefixes) {
      if (lower.startsWith(p)) return t;
    }
    return null;
  }

  static bool _looksLikeCommand(String fragment) {
    final parts = fragment.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.length < 2) return false;
    return _firstTokenRe.hasMatch(parts.first.toLowerCase());
  }

  /// Scaffolds, `pub get`, bare `npm install`, docker/caddy — the bootstrap
  /// covers these, the import skips them.
  static bool isSetupCommand(String command) => _setupCommandRe.hasMatch(command.trim());

  /// Text about creating projects, installing, env, Docker, Caddy, DNS,
  /// hosting or deploying.
  static bool isSetupText(String text) => _setupTextRe.hasMatch(text);

  /// The proposal folder a task belongs to: a folder or project name named
  /// in the text, a distinctive token of a project name ("the API"), the
  /// WP's single project, or the only project of the command's kind; ''
  /// when nothing matches.
  static String matchProject(
    String text, {
    String? command,
    List<String> wpProjects = const <String>[],
    required List<WorkspaceProject> proposals,
    Map<String, String> namesByFolder = const <String, String>{},
  }) {
    if (proposals.isEmpty) return '';
    final lower = text.toLowerCase();

    for (final p in proposals) {
      if (p.folder.isNotEmpty && _word(p.folder).hasMatch(lower)) return p.folder;
    }
    for (final p in proposals) {
      final n = (namesByFolder[p.folder] ?? '').toLowerCase().trim();
      if (n.isNotEmpty && lower.contains(n)) return p.folder;
    }

    final tokensOf = <String, List<String>>{
      for (final p in proposals) p.folder: _tokens(namesByFolder[p.folder] ?? p.folder),
    };
    final shared = <String>{};
    if (proposals.length > 1) {
      shared.addAll(tokensOf.values.first);
      for (final list in tokensOf.values.skip(1)) {
        shared.retainAll(list);
      }
    }
    for (final p in proposals) {
      for (final tok in tokensOf[p.folder]!) {
        if (shared.contains(tok)) continue;
        if (_word(tok).hasMatch(lower)) return p.folder;
      }
    }

    final wpFolders = wpProjects.map(slug).where((f) => proposals.any((p) => p.folder == f)).toSet();
    if (wpFolders.length == 1) return wpFolders.single;

    if (command != null) {
      final c = command.trim().toLowerCase();
      ProjectKind? kind;
      if (c.startsWith('flutter ')) {
        kind = ProjectKind.flutterApp;
      } else if (c.startsWith('dart ')) {
        kind = ProjectKind.dartShelfApi;
      } else if (c.startsWith('npm ') || c.startsWith('npx ')) {
        kind = ProjectKind.viteReactTs;
      }
      if (kind != null) {
        final ofKind = proposals.where((p) => p.kind == kind).toList(growable: false);
        if (ofKind.length == 1) return ofKind.single.folder;
      }
    }

    return '';
  }

  // ---------------------------------------------------------------------
  // Names
  // ---------------------------------------------------------------------

  /// `Skadedyr API` → `skadedyr_api` (lowercase, non-alnum runs → `_`).
  static String slug(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// The common `_`-bounded prefix of [folders] (`skadedyr` for
  /// `skadedyr_api`, `skadedyr_app`), else the first folder's first token;
  /// never equal to one of the folders (`_ws` appended then).
  static String suggestedNameFor(List<String> folders) {
    final list = folders.map((f) => f.trim()).where((f) => f.isNotEmpty).toList(growable: false);
    if (list.isEmpty) return '';

    var candidate = '';
    if (list.length > 1) {
      var prefix = list.first;
      for (final f in list.skip(1)) {
        while (prefix.isNotEmpty && !f.startsWith(prefix)) {
          prefix = prefix.substring(0, prefix.length - 1);
        }
      }
      final onBoundary = list.every((f) => f.length == prefix.length || f[prefix.length] == '_');
      if (!onBoundary) {
        final idx = prefix.lastIndexOf('_');
        prefix = idx == -1 ? '' : prefix.substring(0, idx);
      }
      candidate = prefix.replaceAll(RegExp(r'^_+|_+$'), '');
    }

    if (candidate.isEmpty) {
      final tokens = list.first.split('_').where((t) => t.isNotEmpty).toList(growable: false);
      candidate = tokens.isEmpty ? list.first : tokens.first;
    }

    if (list.contains(candidate)) candidate = '${candidate}_ws';
    return candidate;
  }

  static List<String> _tokens(String name) => name
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.length >= 3)
      .toList(growable: false);

  static RegExp _word(String w) => RegExp('\\b${RegExp.escape(w)}\\b');

  static String _shorten(String text, [int max = 120]) {
    final t = text.replaceAll('\n', ' ').trim();
    return t.length <= max ? t : '${t.substring(0, max - 1)}…';
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
