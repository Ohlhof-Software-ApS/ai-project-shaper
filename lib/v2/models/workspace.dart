import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Micro Shaper v2.1: the workspace — the unit above projects (assumption
/// a1). Every workspace has its own anchor folder `<kAiProjectsFolderPath>/
/// <name>` holding only `.ai_shaper.json` + `summary.md`; the real projects
/// are siblings directly under the workspace root. All meta (workspace.json,
/// blockers.json, plans) lives in `<meta>/<name>/` (see WorkspaceStore).
/// Immutable; every mutation returns a copy with a fresh `updatedAt`.

/// The project kinds the recipes know.
enum ProjectKind { flutterApp, dartShelfApi, viteReactTs, other }

extension ProjectKindX on ProjectKind {
  /// Wire key (`flutter_app`, `dart_shelf_api`, `vite_react_ts`, `other`).
  String get key {
    switch (this) {
      case ProjectKind.flutterApp:
        return 'flutter_app';
      case ProjectKind.dartShelfApi:
        return 'dart_shelf_api';
      case ProjectKind.viteReactTs:
        return 'vite_react_ts';
      case ProjectKind.other:
        return 'other';
    }
  }

  /// Human label for the wizard and chips.
  String get label {
    switch (this) {
      case ProjectKind.flutterApp:
        return 'Flutter app';
      case ProjectKind.dartShelfApi:
        return 'Dart shelf API';
      case ProjectKind.viteReactTs:
        return 'Vite React TS';
      case ProjectKind.other:
        return 'Other';
    }
  }

  /// The house gate string of assumption a8 (editable in the config dialog);
  /// '' for `other`.
  String get defaultGateCommand {
    switch (this) {
      case ProjectKind.flutterApp:
        return 'flutter pub get --offline && flutter analyze && flutter test';
      case ProjectKind.dartShelfApi:
        return 'dart pub get --offline && dart analyze && dart test';
      case ProjectKind.viteReactTs:
        return 'npm ls --depth=0 && npx tsc -p tsconfig.app.json --noEmit && npm run build';
      case ProjectKind.other:
        return '';
    }
  }

  /// Manifest file names attached read-only for this kind.
  List<String> get manifestFileNames {
    switch (this) {
      case ProjectKind.flutterApp:
      case ProjectKind.dartShelfApi:
        return const <String>['pubspec.yaml'];
      case ProjectKind.viteReactTs:
        return const <String>['package.json'];
      case ProjectKind.other:
        return const <String>[];
    }
  }
}

/// Kind by wire key or enum name, plus the backoffice blueprint kinds
/// (`api` → shelf API, `web_app` | `backoffice` | `pwa` → Vite, `flutter_app`
/// → Flutter); hyphens and spaces are treated as underscores; anything else
/// → `other`.
ProjectKind projectKindOf(dynamic raw) {
  final s = v2Str(raw).toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
  if (s.isEmpty) return ProjectKind.other;

  for (final k in ProjectKind.values) {
    if (k.key == s || k.name.toLowerCase() == s) return k;
  }

  switch (s) {
    case 'api':
    case 'shelf':
    case 'dart_api':
    case 'dart_shelf':
    case 'shelf_api':
      return ProjectKind.dartShelfApi;
    case 'web_app':
    case 'webapp':
    case 'backoffice':
    case 'pwa':
    case 'web':
    case 'vite':
    case 'vite_react':
    case 'react':
      return ProjectKind.viteReactTs;
    case 'flutter':
    case 'mobile':
    case 'mobile_app':
      return ProjectKind.flutterApp;
  }

  return ProjectKind.other;
}

List<String> _normalizeExtensions(Iterable<String> raw) {
  final out = <String>{};
  for (final r in raw) {
    var e = r.trim().toLowerCase();
    if (e.isEmpty) continue;
    if (!e.startsWith('.')) e = '.$e';
    out.add(e);
  }
  final list = out.toList()..sort();
  return list;
}

String _normPath(String path) {
  var p = path.replaceAll('\\', '/').trim();
  while (p.endsWith('/') && p.length > 1) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

String _parentOf(String path) {
  final n = _normPath(path);
  final idx = n.lastIndexOf('/');
  if (idx <= 0) return n;
  return n.substring(0, idx);
}

/// One project of a workspace: its folder (basename under the workspace
/// root), kind, role, whether it already existed (no scaffold/seed/git tasks,
/// assumption a10), its gate command and the scope policy the anchor config
/// gets for it.
class WorkspaceProject {
  final String folder;
  final ProjectKind kind;
  final String role;
  final bool isExisting;
  final String gateCommand;

  /// Project-relative writable scopes (`lib`, `bin`, `test`, `migrations`, …).
  final List<String> writableScopes;

  /// Manifest names attached read-only (`pubspec.yaml`, `package.json`).
  final List<String> readOnlyFileNames;
  final List<String> allowedExtensions;

  const WorkspaceProject({
    required this.folder,
    this.kind = ProjectKind.other,
    this.role = '',
    this.isExisting = false,
    this.gateCommand = '',
    this.writableScopes = const <String>[],
    this.readOnlyFileNames = const <String>[],
    this.allowedExtensions = const <String>[],
  });

  factory WorkspaceProject.fromJson(Map<String, dynamic> json) {
    final bool existing;
    if (json.containsKey('isExisting')) {
      existing = v2Bool(json['isExisting'], false);
    } else if (json.containsKey('isNew')) {
      existing = !v2Bool(json['isNew'], true);
    } else {
      existing = false;
    }

    return WorkspaceProject(
      folder: v2NormRel(v2Str(json['folder'] ?? json['name'] ?? json['project'])),
      kind: projectKindOf(json['kind']),
      role: v2Str(json['role'] ?? json['purpose']),
      isExisting: existing,
      gateCommand: v2Str(json['gateCommand'] ?? json['verifyCommand']),
      writableScopes: List.unmodifiable(
          v2StringList(json['writableScopes'] ?? json['scopes']).map(v2NormRel).where((s) => s.isNotEmpty)),
      readOnlyFileNames: List.unmodifiable(v2StringList(json['readOnlyFileNames'])),
      allowedExtensions: List.unmodifiable(_normalizeExtensions(v2StringList(json['allowedExtensions']))),
    );
  }

  Map<String, dynamic> toJson() => {
        'folder': folder,
        'kind': kind.key,
        'role': role,
        'isExisting': isExisting,
        'gateCommand': gateCommand,
        'writableScopes': writableScopes,
        'readOnlyFileNames': readOnlyFileNames,
        'allowedExtensions': allowedExtensions,
      };

  WorkspaceProject copyWith({
    String? folder,
    ProjectKind? kind,
    String? role,
    bool? isExisting,
    String? gateCommand,
    List<String>? writableScopes,
    List<String>? readOnlyFileNames,
    List<String>? allowedExtensions,
  }) {
    return WorkspaceProject(
      folder: folder ?? this.folder,
      kind: kind ?? this.kind,
      role: role ?? this.role,
      isExisting: isExisting ?? this.isExisting,
      gateCommand: gateCommand ?? this.gateCommand,
      writableScopes: writableScopes == null ? this.writableScopes : List.unmodifiable(writableScopes),
      readOnlyFileNames:
          readOnlyFileNames == null ? this.readOnlyFileNames : List.unmodifiable(readOnlyFileNames),
      allowedExtensions: allowedExtensions == null
          ? this.allowedExtensions
          : List.unmodifiable(_normalizeExtensions(allowedExtensions)),
    );
  }

  /// `- skadedyr_api (dart_shelf_api): REST API · gate: dart analyze`
  String toContextLine() {
    final sb = StringBuffer('- $folder (${kind.key}): ${role.trim().isEmpty ? '(no role)' : role.trim()}');
    sb.write(' · gate: ${gateCommand.trim().isEmpty ? '(none)' : gateCommand.trim()}');
    if (isExisting) sb.write(' · existing');
    return sb.toString();
  }
}

/// The workspace artifact (`<meta>/<anchor>/workspace.json`).
class Workspace {
  /// == basename of [anchorRoot].
  final String name;

  /// Absolute path of the anchor folder (`<workspaceRoot>/<name>`).
  final String anchorRoot;

  /// Absolute parent of the anchor and of every project (= kAiProjectsFolderPath).
  final String workspaceRoot;
  final List<WorkspaceProject> projects;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Imported blueprint text for the intent field, '' when none.
  final String intentSeed;
  final String coreRisk;

  /// `json` | `markdown` | ''.
  final String blueprintSource;

  const Workspace({
    required this.name,
    required this.anchorRoot,
    required this.workspaceRoot,
    this.projects = const <WorkspaceProject>[],
    required this.createdAt,
    required this.updatedAt,
    this.intentSeed = '',
    this.coreRisk = '',
    this.blueprintSource = '',
  });

  /// A new workspace under [workspaceRoot]; the anchor is `<workspaceRoot>/<name>`.
  factory Workspace.create({
    required String name,
    required String workspaceRoot,
    List<WorkspaceProject> projects = const <WorkspaceProject>[],
    String intentSeed = '',
    String coreRisk = '',
    String blueprintSource = '',
  }) {
    final now = DateTime.now();
    final root = _normPath(workspaceRoot);
    final n = v2NormRel(name);
    return Workspace(
      name: n,
      anchorRoot: '$root/$n',
      workspaceRoot: root,
      projects: List.unmodifiable(projects),
      createdAt: now,
      updatedAt: now,
      intentSeed: intentSeed,
      coreRisk: coreRisk,
      blueprintSource: blueprintSource,
    );
  }

  factory Workspace.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final anchor = _normPath(v2Str(json['anchorRoot']));
    var root = _normPath(v2Str(json['workspaceRoot']));
    if (root.isEmpty && anchor.isNotEmpty) root = _parentOf(anchor);

    var name = v2Str(json['name']);
    if (name.isEmpty && anchor.isNotEmpty) name = anchor.substring(anchor.lastIndexOf('/') + 1);

    final rawProjects = json['projects'];
    final projects = <WorkspaceProject>[];
    final seen = <String>{};
    if (rawProjects is List) {
      for (final item in rawProjects) {
        if (item is! Map) continue;
        final p = WorkspaceProject.fromJson(Map<String, dynamic>.from(item));
        if (p.folder.isEmpty || !seen.add(p.folder.toLowerCase())) continue;
        projects.add(p);
      }
    }

    return Workspace(
      name: name,
      anchorRoot: anchor,
      workspaceRoot: root,
      projects: List.unmodifiable(projects),
      createdAt: v2DateOf(json['createdAt']) ?? now,
      updatedAt: v2DateOf(json['updatedAt']) ?? now,
      intentSeed: (json['intentSeed'] ?? '').toString(),
      coreRisk: (json['coreRisk'] ?? '').toString().trim(),
      blueprintSource: v2Str(json['blueprintSource']).toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'anchorRoot': anchorRoot,
        'workspaceRoot': workspaceRoot,
        'projects': projects.map((p) => p.toJson()).toList(growable: false),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'intentSeed': intentSeed,
        'coreRisk': coreRisk,
        'blueprintSource': blueprintSource,
      };

  String toPrettyJson() => v2Pretty.convert(toJson());

  // ---------------------------------------------------------------------
  // Derived
  // ---------------------------------------------------------------------

  WorkspaceProject? projectByFolder(String folder) {
    final f = v2NormRel(folder).toLowerCase();
    for (final p in projects) {
      if (p.folder.toLowerCase() == f) return p;
    }
    return null;
  }

  /// `<workspaceRoot>/<folder>` — the absolute root of one project.
  String projectRootFor(String folder) => '$workspaceRoot/${v2NormRel(folder)}';

  List<WorkspaceProject> get newProjects => projects.where((p) => !p.isExisting).toList(growable: false);

  List<WorkspaceProject> get existingProjects => projects.where((p) => p.isExisting).toList(growable: false);

  bool get hasBlueprint => intentSeed.trim().isNotEmpty;

  // ---------------------------------------------------------------------
  // Mutations
  // ---------------------------------------------------------------------

  Workspace copyWith({
    List<WorkspaceProject>? projects,
    DateTime? updatedAt,
    String? intentSeed,
    String? coreRisk,
    String? blueprintSource,
  }) {
    return Workspace(
      name: name,
      anchorRoot: anchorRoot,
      workspaceRoot: workspaceRoot,
      projects: projects == null ? this.projects : List.unmodifiable(projects),
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      intentSeed: intentSeed ?? this.intentSeed,
      coreRisk: coreRisk ?? this.coreRisk,
      blueprintSource: blueprintSource ?? this.blueprintSource,
    );
  }

  // ---------------------------------------------------------------------
  // Prompt context
  // ---------------------------------------------------------------------

  /// One line per project (`- folder (kind): role · gate: …`) under a header.
  String toContextMarkdown() {
    final sb = StringBuffer()..writeln('## Workspace: $name');
    if (projects.isEmpty) {
      sb.writeln('(no projects)');
    } else {
      for (final p in projects) {
        sb.writeln(p.toContextLine());
      }
    }
    if (coreRisk.trim().isNotEmpty) sb.writeln('Core risk: ${coreRisk.trim()}');
    return sb.toString();
  }
}
